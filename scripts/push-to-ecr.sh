#!/usr/bin/env bash
# Nginx-Verse Lab 3 — build the Netflix image and push it to Amazon ECR.
#
# Run this from the repository root on a machine where Docker is running
# and AWS CLI is configured for YOUR account, for example:
#   ./scripts/push-to-ecr.sh
#
# Optional overrides:
#   AWS_REGION=ap-south-1 IMAGE_TAG=latest ./scripts/push-to-ecr.sh
#
# No credentials are stored in this script. AWS CLI reads them from your
# local AWS configuration / instance role, and the ECR login password is
# piped straight into `docker login` without being printed.

set -euo pipefail

REGION="${AWS_REGION:-ap-south-1}"
ECR_REPO="netflix-nginx"
IMAGE_TAG="${IMAGE_TAG:-latest}"

echo "==> Checking Docker is running..."
if ! docker info >/dev/null 2>&1; then
  echo "Docker is not reachable for this user."
  echo "Start Docker, or add your user to the docker group and log in again:"
  echo "  sudo usermod -aG docker \$USER"
  exit 1
fi

echo "==> Checking AWS identity (account ID is read, not hard-coded)..."
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
ECR_REGISTRY="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
ECR_URI="${ECR_REGISTRY}/${ECR_REPO}"

echo "==> Creating ECR repository '${ECR_REPO}' if it does not exist..."
if ! aws ecr describe-repositories --repository-names "${ECR_REPO}" --region "${REGION}" >/dev/null 2>&1; then
  aws ecr create-repository \
    --repository-name "${ECR_REPO}" \
    --region "${REGION}" \
    --image-scanning-configuration scanOnPush=true \
    >/dev/null
  echo "    Created."
else
  echo "    Already exists."
fi

echo "==> Logging Docker in to ECR..."
aws ecr get-login-password --region "${REGION}" \
  | docker login --username AWS --password-stdin "${ECR_REGISTRY}"

echo "==> Building image ${ECR_REPO}:${IMAGE_TAG} ..."
docker build -t "${ECR_REPO}:${IMAGE_TAG}" .

echo "==> Tagging image for ECR..."
docker tag "${ECR_REPO}:${IMAGE_TAG}" "${ECR_URI}:${IMAGE_TAG}"

echo "==> Pushing image to ECR..."
docker push "${ECR_URI}:${IMAGE_TAG}"

echo ""
echo "Done. Image URI for the ECS task definition:"
echo "  ${ECR_URI}:${IMAGE_TAG}"
