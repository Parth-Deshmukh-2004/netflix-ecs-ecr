# Netflix (Nginx) through ECS + ECR

Nginx-Verse **Lab 3**: build the Netflix landing page into a Docker image,
push the image to **Amazon ECR**, and run it as a container on
**Amazon ECS (Fargate)**.

Same Nginx, different world: Lab 1 hosted this page on GitHub Pages and
Lab 2 ran it in Docker on EC2. Here AWS runs the container for you —
no EC2 instance to manage for the app itself.

```text
index.html + css + js
        |
        v
   Dockerfile  --docker build-->  Docker image (netflix-nginx:latest)
                                        |
                                   docker push
                                        v
                              Amazon ECR (image store)
                                        |
                                   ECS pulls image
                                        v
                    ECS Fargate task (Nginx, container port 80)
                                        |
                                        v
                         Browser: http://<task-public-ip>
```

## Repository structure

```text
.
├── index.html                  # Netflix landing page
├── css/style.css
├── js/app.js
├── Dockerfile                  # FROM nginx:alpine, copies the site in
├── docker-compose.yaml         # run locally: localhost:8080 -> container 80
├── Jenkinsfile                 # CI/CD: build -> test -> push ECR -> deploy ECS
├── .dockerignore
├── ecs/
│   └── task-definition.json    # Fargate task definition (template)
├── terraform/
│   ├── main.tf                 # ECR + ECS Fargate (+ optional ALB) as code
│   ├── variables.tf            # region, image tag, task count, enable_alb
│   └── outputs.tf              # ECR URL, cluster/service names, ALB DNS
└── scripts/
    └── push-to-ecr.sh          # create ECR repo, build, tag, push
```

## Names used in this lab

| Thing | Name |
|---|---|
| ECR repository | `netflix-nginx` |
| Image tag | `latest` |
| ECS cluster | `netflix-cluster` |
| Task definition family | `netflix-nginx` |
| Container name | `netflix-nginx` |
| Container port | `80` |
| ECS service | `netflix-service` |
| Region | `ap-south-1` (Mumbai) |
| Fargate size | 0.25 vCPU, 0.5 GB memory (smallest, cheapest) |

## Cost warning

ECS Fargate bills per second while a task is running, and an Application
Load Balancer bills per hour while it exists. This README's main route is
the **cheap learning version**: one Fargate task with a public IP, no ALB.
Take your screenshot, then do the cleanup steps at the end so nothing
keeps billing. The ALB version from the Nginx-Verse poster is noted as an
optional extra.

## Prerequisites

- Docker installed and running (`docker --version`, `docker ps`)
- AWS CLI configured for your account (`aws sts get-caller-identity`)
  - Never commit access keys to this repo. `.gitignore` blocks `.aws/`,
    `*.pem` and `.env`, but the real rule is: keys never go in Git.
- Your user can run Docker without `sudo`
  (`sudo usermod -aG docker $USER`, then log out and back in)

## Step 1 — Test the image locally first

```bash
docker build -t netflix-nginx:latest .
docker run -d --name netflix-nginx -p 8080:80 netflix-nginx:latest
docker ps
curl http://localhost:8080
```

On EC2, open `http://<ec2-public-ip>:8080` in your browser instead
(security group must allow inbound TCP 8080).

Clean up the local test container when done:

```bash
docker rm -f netflix-nginx
```

Or use Docker Compose, which does the same build + run from
[`docker-compose.yaml`](docker-compose.yaml):

```bash
docker compose up -d --build
docker compose ps
curl http://localhost:8080
docker compose down
```

## Step 2 — Push the image to ECR

One script does the whole ECR part — create the repository if needed,
log Docker in to ECR, build, tag and push:

```bash
chmod +x scripts/push-to-ecr.sh
./scripts/push-to-ecr.sh
```

It prints the final image URI, which looks like:

```text
<ACCOUNT_ID>.dkr.ecr.ap-south-1.amazonaws.com/netflix-nginx:latest
```

The same steps by hand (what the script is doing):

```bash
REGION=ap-south-1
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

aws ecr create-repository --repository-name netflix-nginx --region $REGION

aws ecr get-login-password --region $REGION \
  | docker login --username AWS --password-stdin \
    $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com

docker build -t netflix-nginx:latest .
docker tag netflix-nginx:latest \
  $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/netflix-nginx:latest
docker push \
  $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/netflix-nginx:latest
```

Verify in the AWS Console: **ECR → Repositories → netflix-nginx** should
show the `latest` image with its size and push time. Screenshot this.

## Step 3 — Create the ECS cluster

AWS Console → **ECS → Clusters → Create cluster**:

- Cluster name: `netflix-cluster`
- Infrastructure: **AWS Fargate (serverless)**
- Create

A cluster is just a logical group for your tasks/services. Creating it
alone does not run (or bill) anything.

## Step 4 — Register the task definition

A task definition is the recipe ECS follows: which image, how much
CPU/memory, which port. This repo keeps it as code in
[`ecs/task-definition.json`](ecs/task-definition.json).

First create the CloudWatch log group the task writes to:

```bash
aws logs create-log-group --log-group-name /ecs/netflix-nginx --region ap-south-1
```

Then fill in your account ID and region, and register it:

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

sed -e "s/<ACCOUNT_ID>/$ACCOUNT_ID/g" -e "s/<REGION>/ap-south-1/g" \
  ecs/task-definition.json > task-definition-final.json

aws ecs register-task-definition \
  --cli-input-json file://task-definition-final.json \
  --region ap-south-1
```

`task-definition-final.json` contains your account ID, so it is listed in
`.gitignore` — do not commit it.

Notes on the template:

- `requiresCompatibilities: ["FARGATE"]` + `networkMode: "awsvpc"` is the
  standard Fargate combination; each task gets its own network interface.
- `cpu: "256"`, `memory: "512"` is the smallest Fargate size.
- `executionRoleArn` points to `ecsTaskExecutionRole`, the role ECS uses
  to pull the image from ECR and write logs. If the role does not exist
  yet, creating your first service/task in the console offers to create
  it — accept that, then re-run the register command.
- `containerPort: 80` matches Nginx inside the image. There is no
  `8080` here; that mapping was only for the local/EC2 Docker test.

Console alternative: **ECS → Task definitions → Create new task
definition**, choose Fargate, 0.25 vCPU / 0.5 GB, add container
`netflix-nginx` with the ECR image URI and port mapping `80`.

## Step 5 — Run it as a service (cheap version, no ALB)

AWS Console → **ECS → Clusters → netflix-cluster → Services → Create**:

- Launch type: **Fargate**
- Task definition: `netflix-nginx` (latest revision)
- Service name: `netflix-service`
- Desired tasks: `1`
- Networking:
  - VPC: default VPC
  - Subnets: select public subnets (one is enough)
  - Security group: create new, allow inbound **HTTP (TCP 80)** from
    `0.0.0.0/0` for this lab
  - Public IP: **Turned on** (this is how you reach the task without
    an ALB or NAT gateway)
- Load balancing: **None** for the cheap version
- Create

Wait until the task status is **RUNNING** and health is not failing.
Then open the task → **Networking** tab → copy the **Public IP** and
visit:

```text
http://<task-public-ip>
```

You should see the Netflix landing page. Screenshot it with the URL
visible — that is the Lab 3 output.

> The task public IP changes every time the task restarts. That is the
> trade-off of skipping the ALB, and it is fine for this lab.

### Optional: poster version with an ALB

To match the Nginx-Verse poster (stable URL, 2 tasks): in the service
creation step choose **Application Load Balancer**, create a new ALB with
a listener on HTTP 80 and a target group pointing to container port 80,
set desired tasks to `2`, and open the ALB DNS name instead of a task IP.
Remember the ALB bills hourly — delete it in cleanup.

## Step 6 — Verify like a DevOps engineer

```bash
# Service and task status
aws ecs describe-services --cluster netflix-cluster \
  --services netflix-service --region ap-south-1

# Container logs (Nginx access logs)
aws logs tail /ecs/netflix-nginx --region ap-south-1
```

## Alternative route A — Terraform (infrastructure as code)

Instead of creating ECR/ECS by hand in Steps 2–5, the
[`terraform/`](terraform/) folder creates the same resources as code:
ECR repository, log group, task execution role, cluster, task
definition, security groups, service, and optionally an ALB.

> Pick **one** route for the AWS resources. If you already created
> `netflix-nginx` ECR / `netflix-cluster` by hand, Terraform will hit
> "already exists" errors unless you `terraform import` them.

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

Defaults are the cheap version: region `ap-south-1`, 1 task, no ALB.
Poster version with ALB and 2 tasks:

```bash
terraform apply -var="enable_alb=true" -var="desired_count=2"
```

Terraform creates an **empty** ECR repository, so the task cannot start
until an image exists. After `apply`, push the image and force a fresh
deployment:

```bash
cd ..
./scripts/push-to-ecr.sh
aws ecs update-service --cluster netflix-cluster \
  --service netflix-service --force-new-deployment --region ap-south-1
```

Then open the task public IP (no ALB) or the `alb_dns_name` output
(with ALB). Terraform state files stay on your machine — they are in
`.gitignore` and must not be committed.

Cleanup for this route: `cd terraform && terraform destroy`.

## Alternative route B — Jenkins CI/CD

[`Jenkinsfile`](Jenkinsfile) automates the delivery pipeline:

```text
Checkout -> Build Docker Image -> Test Container (curl) -> Push to ECR
         -> Deploy to ECS (only if DEPLOY_TO_ECS is ticked)
```

Setup: create a Jenkins Pipeline job pointing at this repo
("Pipeline script from SCM"). The Jenkins agent needs Docker, AWS CLI
v2, and AWS permissions through an IAM role on the Jenkins instance
(best) or Jenkins Credentials — never keys written in the Jenkinsfile.
Each build pushes two tags to ECR: the Jenkins build number and
`latest`. Tick **DEPLOY_TO_ECS** only after the ECS service exists;
the stage then forces a new deployment and waits until it is stable.

This Jenkinsfile is also the base for Nginx-Verse Lab 4 (Jenkins).

## Cleanup (do this after your screenshot)

Console route: **ECS → netflix-cluster → netflix-service → Update
service → Desired tasks: 0**, wait for the task to stop, then **Delete
service**. Delete the ALB and target group too if you created them.
Optionally delete the cluster and the ECR repository/images.

CLI route:

```bash
aws ecs update-service --cluster netflix-cluster \
  --service netflix-service --desired-count 0 --region ap-south-1

aws ecs delete-service --cluster netflix-cluster \
  --service netflix-service --force --region ap-south-1
```

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `CannotPullContainerError` | Execution role missing ECR permissions, or image URI wrong | Check `ecsTaskExecutionRole` has `AmazonECSTaskExecutionRolePolicy`; confirm the image exists in ECR with tag `latest` |
| Task starts then stops, exit code 1 | Nginx config/content problem in the image | Test the same image locally first (Step 1); read `/ecs/netflix-nginx` logs |
| Page does not open, task is RUNNING | Security group does not allow TCP 80, or public IP off | Allow inbound HTTP 80; recreate service with Public IP on |
| `exec format error` in logs | Image built for a different CPU architecture | Build on x86_64, or `docker build --platform linux/amd64 ...` |
| Docker login to ECR fails | Wrong region or expired login (valid 12 hours) | Re-run the `get-login-password` pipe for `ap-south-1` |

## What this lab teaches

- ECR as a private Docker registry (login, tag, push)
- ECS concepts: cluster, task definition, task, service
- Fargate serverless containers and `awsvpc` networking
- Security groups and public IPs for reaching a task
- Why an ALB exists: stable DNS + spreading traffic across tasks
- Cleaning up cloud resources so they stop billing

---

Part of the Nginx-Verse series — 6 ways to deploy the same Netflix
landing page: GitHub Pages, Docker, **ECS + ECR**, Jenkins, EC2 + Nginx,
and S3 + Terraform.

Author: Parth Deshmukh — https://github.com/Parth-Deshmukh-2004
