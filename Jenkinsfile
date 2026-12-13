// Nginx-Verse — Jenkins CI/CD for Netflix (Nginx) on ECS + ECR.
//
// Pipeline: Checkout -> Build image -> Test container -> Push to ECR
//           -> Deploy to ECS (optional, off by default)
//
// Prerequisites on the Jenkins agent:
//   - Docker installed, and the jenkins user can run it (docker group)
//   - AWS CLI v2 installed
//   - AWS credentials available to Jenkins WITHOUT putting keys in this
//     file: an IAM role on the Jenkins EC2 instance is best; otherwise
//     use Jenkins Credentials. Never commit access keys to Git.
//   - For the deploy stage: the ECS cluster/service already exist
//     (created by the README console steps or by Terraform).
//
// This is also the base for Nginx-Verse Lab 4 (Jenkins).

pipeline {
    agent any

    parameters {
        booleanParam(
            name: 'DEPLOY_TO_ECS',
            defaultValue: false,
            description: 'Also force a new ECS deployment after pushing to ECR'
        )
    }

    environment {
        AWS_REGION  = 'ap-south-1'
        ECR_REPO    = 'netflix-nginx'
        ECS_CLUSTER = 'netflix-cluster'
        ECS_SERVICE = 'netflix-service'
        IMAGE_TAG   = "${env.BUILD_NUMBER}"
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Build Docker Image') {
            steps {
                sh 'docker build -t ${ECR_REPO}:${IMAGE_TAG} .'
                sh 'docker tag ${ECR_REPO}:${IMAGE_TAG} ${ECR_REPO}:latest'
            }
        }

        stage('Test Container') {
            steps {
                sh '''
                    docker rm -f netflix-test || true
                    docker run -d --name netflix-test -p 8081:80 ${ECR_REPO}:${IMAGE_TAG}
                    sleep 3
                    curl -f http://localhost:8081
                '''
            }
        }

        stage('Push to ECR') {
            steps {
                sh '''
                    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
                    ECR_URI=${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPO}

                    aws ecr describe-repositories --repository-names ${ECR_REPO} \
                        --region ${AWS_REGION} >/dev/null 2>&1 || \
                    aws ecr create-repository --repository-name ${ECR_REPO} \
                        --region ${AWS_REGION} \
                        --image-scanning-configuration scanOnPush=true >/dev/null

                    aws ecr get-login-password --region ${AWS_REGION} | \
                        docker login --username AWS --password-stdin \
                        ${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com

                    docker tag ${ECR_REPO}:${IMAGE_TAG} ${ECR_URI}:${IMAGE_TAG}
                    docker tag ${ECR_REPO}:latest ${ECR_URI}:latest
                    docker push ${ECR_URI}:${IMAGE_TAG}
                    docker push ${ECR_URI}:latest
                    echo "Pushed ${ECR_URI}:${IMAGE_TAG} and :latest"
                '''
            }
        }

        stage('Deploy to ECS') {
            when {
                expression { return params.DEPLOY_TO_ECS }
            }
            steps {
                sh '''
                    aws ecs update-service \
                        --cluster ${ECS_CLUSTER} \
                        --service ${ECS_SERVICE} \
                        --force-new-deployment \
                        --region ${AWS_REGION}
                    aws ecs wait services-stable \
                        --cluster ${ECS_CLUSTER} \
                        --services ${ECS_SERVICE} \
                        --region ${AWS_REGION}
                    echo "ECS service ${ECS_SERVICE} is stable with the new image."
                '''
            }
        }
    }

    post {
        always {
            sh 'docker rm -f netflix-test || true'
        }
        success {
            echo 'Pipeline successful: image built, tested and pushed to ECR.'
        }
        failure {
            echo 'Pipeline failed. Check the stage logs above — first failing stage tells the story.'
        }
    }
}
