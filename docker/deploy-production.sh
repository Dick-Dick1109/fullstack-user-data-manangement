#!/bin/bash
set -e

# Production Deployment Script for User Management Application
# This script handles deployment to AWS ECS Fargate with comprehensive error handling

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    local color=$1
    local message=$2
    echo -e "${color}[$(date '+%Y-%m-%d %H:%M:%S')] ${message}${NC}"
}

# Function to check if required tools are installed
check_prerequisites() {
    print_status $BLUE "🔍 Checking prerequisites..."
    
    local missing_tools=()
    
    if ! command -v aws &> /dev/null; then
        missing_tools+=("aws-cli")
    fi
    
    if ! command -v docker &> /dev/null; then
        missing_tools+=("docker")
    fi
    
    if ! command -v jq &> /dev/null; then
        missing_tools+=("jq")
    fi
    
    if [ ${#missing_tools[@]} -gt 0 ]; then
        print_status $RED "❌ Missing required tools: ${missing_tools[*]}"
        print_status $YELLOW "Please install the missing tools and try again."
        exit 1
    fi
    
    print_status $GREEN "✅ All prerequisites satisfied"
}

# Function to validate environment variables
validate_environment() {
    print_status $BLUE "🔍 Validating environment variables..."
    
    local required_vars=(
        "AWS_ACCOUNT_ID"
        "AWS_REGION"
        "ECR_REPOSITORY_NAME"
        "ECS_CLUSTER_NAME"
        "ECS_SERVICE_NAME"
    )
    
    local missing_vars=()
    
    for var in "${required_vars[@]}"; do
        if [ -z "${!var}" ]; then
            missing_vars+=("$var")
        fi
    done
    
    if [ ${#missing_vars[@]} -gt 0 ]; then
        print_status $RED "❌ Missing required environment variables: ${missing_vars[*]}"
        print_status $YELLOW "Please set the missing variables and try again."
        exit 1
    fi
    
    print_status $GREEN "✅ Environment validation passed"
}

# Function to authenticate with AWS
authenticate_aws() {
    print_status $BLUE "🔐 Authenticating with AWS..."
    
    if ! aws sts get-caller-identity > /dev/null 2>&1; then
        print_status $RED "❌ AWS authentication failed"
        print_status $YELLOW "Please configure AWS credentials and try again."
        exit 1
    fi
    
    local caller_identity=$(aws sts get-caller-identity)
    local account_id=$(echo "$caller_identity" | jq -r '.Account')
    local user_arn=$(echo "$caller_identity" | jq -r '.Arn')
    
    print_status $GREEN "✅ AWS authentication successful"
    print_status $BLUE "Account ID: $account_id"
    print_status $BLUE "User/Role: $user_arn"
    
    # Verify account ID matches
    if [ "$account_id" != "$AWS_ACCOUNT_ID" ]; then
        print_status $YELLOW "⚠️ Warning: Current AWS account ($account_id) doesn't match configured account ($AWS_ACCOUNT_ID)"
        read -p "Continue anyway? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    fi
}

# Function to build and tag Docker image
build_image() {
    print_status $BLUE "🏗️ Building Docker image..."
    
    local image_tag="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPOSITORY_NAME}:latest"
    local build_tag="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPOSITORY_NAME}:build-$(date +%Y%m%d-%H%M%S)"
    
    # Build the production image
    if ! docker build -t "$image_tag" -t "$build_tag" --target production .; then
        print_status $RED "❌ Docker build failed"
        exit 1
    fi
    
    print_status $GREEN "✅ Docker image built successfully"
    print_status $BLUE "Image tags: $image_tag, $build_tag"
    
    # Export for use in other functions
    export DOCKER_IMAGE_TAG="$image_tag"
    export DOCKER_BUILD_TAG="$build_tag"
}

# Function to run security scan on the image
security_scan() {
    print_status $BLUE "🔒 Running security scan on Docker image..."
    
    # Basic security checks
    print_status $YELLOW "Checking image for security best practices..."
    
    # Check if image runs as non-root user
    local user_check=$(docker run --rm "$DOCKER_IMAGE_TAG" whoami 2>/dev/null || echo "root")
    
    if [ "$user_check" != "root" ]; then
        print_status $GREEN "✅ Container runs as non-root user: $user_check"
    else
        print_status $YELLOW "⚠️ Container runs as root user - consider security implications"
    fi
    
    # Check image size
    local image_size=$(docker images --format "table {{.Size}}" "$DOCKER_IMAGE_TAG" | tail -n 1)
    print_status $BLUE "📦 Image size: $image_size"
    
    print_status $GREEN "✅ Security scan completed"
}

# Function to authenticate with ECR and push image
push_to_ecr() {
    print_status $BLUE "📤 Pushing image to ECR..."
    
    # Authenticate Docker with ECR
    print_status $YELLOW "Authenticating with ECR..."
    if ! aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"; then
        print_status $RED "❌ ECR authentication failed"
        exit 1
    fi
    
    # Create repository if it doesn't exist
    print_status $YELLOW "Ensuring ECR repository exists..."
    if ! aws ecr describe-repositories --repository-names "$ECR_REPOSITORY_NAME" --region "$AWS_REGION" > /dev/null 2>&1; then
        print_status $YELLOW "Creating ECR repository: $ECR_REPOSITORY_NAME"
        aws ecr create-repository --repository-name "$ECR_REPOSITORY_NAME" --region "$AWS_REGION"
        
        # Set lifecycle policy to manage image retention
        aws ecr put-lifecycle-policy --repository-name "$ECR_REPOSITORY_NAME" --region "$AWS_REGION" --lifecycle-policy-text '{
            "rules": [
                {
                    "rulePriority": 1,
                    "description": "Keep last 10 images",
                    "selection": {
                        "tagStatus": "any",
                        "countType": "imageCountMoreThan",
                        "countNumber": 10
                    },
                    "action": {
                        "type": "expire"
                    }
                }
            ]
        }'
    fi
    
    # Push both tags
    print_status $YELLOW "Pushing images to ECR..."
    docker push "$DOCKER_IMAGE_TAG"
    docker push "$DOCKER_BUILD_TAG"
    
    print_status $GREEN "✅ Images pushed to ECR successfully"
}

# Function to update ECS task definition
update_task_definition() {
    print_status $BLUE "📋 Updating ECS task definition..."
    
    # Read the task definition template
    local task_def_file="docker/ecs-task-definition.json"
    
    if [ ! -f "$task_def_file" ]; then
        print_status $RED "❌ Task definition file not found: $task_def_file"
        exit 1
    fi
    
    # Replace placeholders in task definition
    local updated_task_def=$(cat "$task_def_file" | \
        sed "s/ACCOUNT_ID/$AWS_ACCOUNT_ID/g" | \
        sed "s/REGION/$AWS_REGION/g" | \
        sed "s|ACCOUNT_ID.dkr.ecr.REGION.amazonaws.com/user-management:latest|$DOCKER_IMAGE_TAG|g")
    
    # Register the new task definition
    print_status $YELLOW "Registering new task definition..."
    local task_def_arn=$(echo "$updated_task_def" | aws ecs register-task-definition --cli-input-json file:///dev/stdin --region "$AWS_REGION" --query 'taskDefinition.taskDefinitionArn' --output text)
    
    if [ -z "$task_def_arn" ]; then
        print_status $RED "❌ Failed to register task definition"
        exit 1
    fi
    
    print_status $GREEN "✅ Task definition registered: $task_def_arn"
    export TASK_DEFINITION_ARN="$task_def_arn"
}

# Function to deploy to ECS
deploy_to_ecs() {
    print_status $BLUE "🚀 Deploying to ECS..."
    
    # Check if cluster exists
    if ! aws ecs describe-clusters --clusters "$ECS_CLUSTER_NAME" --region "$AWS_REGION" > /dev/null 2>&1; then
        print_status $RED "❌ ECS cluster not found: $ECS_CLUSTER_NAME"
        exit 1
    fi
    
    # Update the service
    print_status $YELLOW "Updating ECS service..."
    local update_result=$(aws ecs update-service \
        --cluster "$ECS_CLUSTER_NAME" \
        --service "$ECS_SERVICE_NAME" \
        --task-definition "$TASK_DEFINITION_ARN" \
        --region "$AWS_REGION" \
        --query 'service.deployments[0].status' \
        --output text)
    
    if [ "$update_result" != "PRIMARY" ]; then
        print_status $RED "❌ Service update failed"
        exit 1
    fi
    
    print_status $GREEN "✅ Service update initiated"
    
    # Wait for deployment to complete
    print_status $YELLOW "Waiting for deployment to complete..."
    if ! aws ecs wait services-stable --cluster "$ECS_CLUSTER_NAME" --services "$ECS_SERVICE_NAME" --region "$AWS_REGION"; then
        print_status $RED "❌ Deployment failed or timed out"
        
        # Show recent service events for debugging
        print_status $YELLOW "Recent service events:"
        aws ecs describe-services --cluster "$ECS_CLUSTER_NAME" --services "$ECS_SERVICE_NAME" --region "$AWS_REGION" --query 'services[0].events[:5]' --output table
        exit 1
    fi
    
    print_status $GREEN "✅ Deployment completed successfully"
}

# Function to verify deployment
verify_deployment() {
    print_status $BLUE "🔍 Verifying deployment..."
    
    # Get service details
    local service_info=$(aws ecs describe-services --cluster "$ECS_CLUSTER_NAME" --services "$ECS_SERVICE_NAME" --region "$AWS_REGION")
    local running_count=$(echo "$service_info" | jq -r '.services[0].runningCount')
    local desired_count=$(echo "$service_info" | jq -r '.services[0].desiredCount')
    local deployment_status=$(echo "$service_info" | jq -r '.services[0].deployments[0].status')
    
    print_status $BLUE "Service status:"
    print_status $BLUE "  Running tasks: $running_count"
    print_status $BLUE "  Desired tasks: $desired_count"
    print_status $BLUE "  Deployment status: $deployment_status"
    
    if [ "$running_count" -eq "$desired_count" ] && [ "$deployment_status" = "PRIMARY" ]; then
        print_status $GREEN "✅ Deployment verification passed"
    else
        print_status $RED "❌ Deployment verification failed"
        exit 1
    fi
    
    # Get task ARNs and check health
    local task_arns=$(aws ecs list-tasks --cluster "$ECS_CLUSTER_NAME" --service-name "$ECS_SERVICE_NAME" --region "$AWS_REGION" --query 'taskArns' --output text)
    
    if [ -n "$task_arns" ]; then
        print_status $YELLOW "Checking task health..."
        for task_arn in $task_arns; do
            local task_status=$(aws ecs describe-tasks --cluster "$ECS_CLUSTER_NAME" --tasks "$task_arn" --region "$AWS_REGION" --query 'tasks[0].lastStatus' --output text)
            print_status $BLUE "  Task $(basename "$task_arn"): $task_status"
        done
    fi
}

# Function to cleanup old images
cleanup_old_images() {
    print_status $BLUE "🧹 Cleaning up old Docker images..."
    
    # Remove old local images (keep last 3)
    local old_images=$(docker images "${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPOSITORY_NAME}" --format "{{.ID}}" | tail -n +4)
    
    if [ -n "$old_images" ]; then
        print_status $YELLOW "Removing old local images..."
        echo "$old_images" | xargs -r docker rmi -f
        print_status $GREEN "✅ Old local images cleaned up"
    else
        print_status $BLUE "No old local images to clean up"
    fi
}

# Function to show deployment summary
show_summary() {
    print_status $GREEN "🎉 Deployment Summary"
    print_status $GREEN "===================="
    print_status $GREEN "✅ Image built and pushed: $DOCKER_IMAGE_TAG"
    print_status $GREEN "✅ Task definition updated: $TASK_DEFINITION_ARN"
    print_status $GREEN "✅ Service deployed to cluster: $ECS_CLUSTER_NAME"
    print_status $GREEN "✅ Service name: $ECS_SERVICE_NAME"
    print_status $GREEN "✅ Region: $AWS_REGION"
    print_status $GREEN ""
    print_status $BLUE "You can monitor your service at:"
    print_status $BLUE "https://${AWS_REGION}.console.aws.amazon.com/ecs/home?region=${AWS_REGION}#/clusters/${ECS_CLUSTER_NAME}/services/${ECS_SERVICE_NAME}/details"
}

# Main deployment function
main() {
    print_status $BLUE "🚀 Starting production deployment..."
    print_status $BLUE "======================================"
    
    # Set default values if not provided
    export AWS_REGION=${AWS_REGION:-us-east-1}
    export ECR_REPOSITORY_NAME=${ECR_REPOSITORY_NAME:-user-management}
    export ECS_CLUSTER_NAME=${ECS_CLUSTER_NAME:-user-management-cluster}
    export ECS_SERVICE_NAME=${ECS_SERVICE_NAME:-user-management-service}
    
    # Run deployment steps
    check_prerequisites
    validate_environment
    authenticate_aws
    build_image
    security_scan
    push_to_ecr
    update_task_definition
    deploy_to_ecs
    verify_deployment
    cleanup_old_images
    show_summary
    
    print_status $GREEN "🎉 Production deployment completed successfully!"
}

# Handle script interruption
trap 'print_status $RED "❌ Deployment interrupted"; exit 1' INT TERM

# Run main function
main "$@"