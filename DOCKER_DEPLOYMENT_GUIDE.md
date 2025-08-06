# Docker Deployment Guide

This guide covers the complete Docker containerization setup for the Laravel User Management application, including local development, testing, and production deployment to AWS ECS Fargate.

## Table of Contents

1. [Overview](#overview)
2. [Prerequisites](#prerequisites)
3. [Container Configuration](#container-configuration)
4. [Environment Management](#environment-management)
5. [Local Development](#local-development)
6. [Testing](#testing)
7. [Production Deployment](#production-deployment)
8. [AWS Integration](#aws-integration)
9. [Troubleshooting](#troubleshooting)

## Overview

The application uses a multi-stage Docker build with the following stages:
- **base**: Common dependencies and configuration
- **development**: Development tools and hot-reload capabilities
- **testing**: Testing tools and browser automation
- **production**: Optimized production build with security hardening

### Key Features

- ✅ Host networking for local development
- ✅ EC2 IAM role integration for AWS services
- ✅ ECS Fargate optimization
- ✅ Seamless environment variable management
- ✅ Same container image for local and production
- ✅ Automated testing (unit, integration, end-to-end)
- ✅ Container health checks
- ✅ Security hardening

## Prerequisites

### Local Development
```bash
# Required tools
- Docker (>= 20.10)
- Docker Compose (>= 2.0)
- Git

# Optional but recommended
- AWS CLI (for AWS services integration)
- jq (for JSON processing)
```

### Production Deployment
```bash
# Required tools
- Docker (>= 20.10)
- AWS CLI (>= 2.0)
- jq (for JSON processing)

# Required AWS permissions
- ECR: Full access to push/pull images
- ECS: Full access to manage services and tasks
- IAM: Access to assume roles
- Secrets Manager: Access to retrieve secrets
```

## Container Configuration

### Dockerfile Structure

The Dockerfile uses multi-stage builds for optimization:

```dockerfile
# Base stage - Common dependencies
FROM php:8.2-fpm-alpine AS base
# ... base configuration

# Development stage - Development tools
FROM base AS development
# ... development-specific tools

# Testing stage - Testing tools and browser automation
FROM development AS testing
# ... testing tools and Chromium

# Production stage - Optimized for production
FROM base AS production
# ... production optimizations
```

### Key Optimizations

1. **Performance**:
   - PHP OPcache enabled with production settings
   - Multi-layer caching for dependencies
   - Optimized PHP-FPM configuration

2. **Security**:
   - Non-root user in production
   - Minimal attack surface
   - Security headers configuration

3. **AWS Integration**:
   - IAM role support for both EC2 and ECS Fargate
   - Automatic AWS credentials detection
   - Optimized for container orchestration

## Environment Management

### Environment Files

The application supports multiple environment configurations:

- `.env.local` - Local development with containerized services
- `.env.production` - Production with AWS services (RDS, ElastiCache, S3)
- `.env.ecs` - ECS-specific configuration

### Environment Variables

#### Common Variables
```bash
APP_NAME="User Management Platform"
APP_ENV=local|production|testing
APP_DEBUG=true|false
APP_KEY=base64:...
```

#### Database Configuration
```bash
# Local (containerized MySQL)
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=user_management
DB_USERNAME=root
DB_PASSWORD=password

# Production (RDS)
DB_HOST=${RDS_HOSTNAME}
DB_DATABASE=${RDS_DB_NAME}
DB_USERNAME=${RDS_USERNAME}
DB_PASSWORD=${RDS_PASSWORD}
```

#### AWS Configuration
```bash
AWS_DEFAULT_REGION=us-east-1
AWS_BUCKET=${S3_BUCKET_NAME}
MAIL_FROM_ADDRESS=${SES_FROM_EMAIL}
```

## Local Development

### Quick Start

1. **Clone and setup**:
```bash
git clone <repository>
cd fullstack-user-data-management
cp .env.local .env
```

2. **Start development environment**:
```bash
# Start all services
docker-compose up -d

# View logs
docker-compose logs -f app

# Access application
curl http://localhost/up
```

3. **Development workflow**:
```bash
# Run migrations
docker-compose exec app php artisan migrate

# Run seeders
docker-compose exec app php artisan db:seed

# Clear caches
docker-compose exec app php artisan cache:clear

# Access container shell
docker-compose exec app bash
```

### Available Services

- **app**: Main Laravel application (port 80)
- **db**: MySQL database (port 3306)
- **redis**: Redis cache/sessions (port 6379)
- **queue**: Background job processing
- **scheduler**: Task scheduling

### Development Features

- **Hot reload**: Code changes reflected immediately
- **Volume mounts**: Real-time file synchronization
- **Debug mode**: Detailed error reporting
- **Local services**: Containerized database and Redis

## Testing

### Test Types

The application supports comprehensive testing:

1. **Unit Tests**: Fast, isolated component tests
2. **Feature Tests**: HTTP endpoint and integration tests
3. **Browser Tests**: End-to-end testing with Chromium
4. **Health Checks**: Service availability tests
5. **Performance Tests**: Basic load testing
6. **Security Tests**: Security header validation

### Running Tests

```bash
# Run all tests
./docker/run-tests.sh all

# Run specific test types
./docker/run-tests.sh unit
./docker/run-tests.sh feature
./docker/run-tests.sh e2e

# Run comprehensive test suite
./docker/run-tests.sh full

# Health check tests
./docker/run-tests.sh health

# Performance tests
./docker/run-tests.sh performance

# Security tests
./docker/run-tests.sh security
```

### Test Environment

The testing stage includes:
- **Chromium**: Headless browser for E2E tests
- **ChromeDriver**: WebDriver for browser automation
- **Xvfb**: Virtual display for headless testing
- **SQLite**: Fast in-memory database for tests

## Production Deployment

### AWS ECS Fargate Deployment

#### Prerequisites

1. **AWS Infrastructure**:
   - ECS Cluster
   - ECR Repository
   - RDS Database
   - ElastiCache Redis
   - S3 Bucket
   - Secrets Manager secrets

2. **Environment Variables**:
```bash
export AWS_ACCOUNT_ID=123456789012
export AWS_REGION=us-east-1
export ECR_REPOSITORY_NAME=user-management
export ECS_CLUSTER_NAME=user-management-cluster
export ECS_SERVICE_NAME=user-management-service
```

#### Deployment Process

1. **Automated deployment**:
```bash
./docker/deploy-production.sh
```

2. **Manual deployment steps**:
```bash
# Build production image
docker build --target production -t user-management:latest .

# Tag for ECR
docker tag user-management:latest $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/user-management:latest

# Push to ECR
aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com
docker push $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/user-management:latest

# Update ECS service
aws ecs update-service --cluster $ECS_CLUSTER_NAME --service $ECS_SERVICE_NAME --force-new-deployment
```

### Production Features

- **Auto-scaling**: ECS service auto-scaling based on CPU/memory
- **Health checks**: Container and application health monitoring
- **Logging**: CloudWatch logs integration
- **Security**: IAM roles, non-root user, security hardening
- **Performance**: OPcache, optimized PHP-FPM, minimal image size

## AWS Integration

### IAM Roles

#### ECS Task Execution Role
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ecr:GetAuthorizationToken",
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage",
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "secretsmanager:GetSecretValue"
      ],
      "Resource": "*"
    }
  ]
}
```

#### ECS Task Role
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
        "ses:SendEmail",
        "ses:SendRawEmail"
      ],
      "Resource": "*"
    }
  ]
}
```

### Secrets Management

Store sensitive configuration in AWS Secrets Manager:

```bash
# Application key
aws secretsmanager create-secret --name "user-management/app-key" --secret-string "base64:..."

# Database credentials
aws secretsmanager create-secret --name "user-management/database" --secret-string '{
  "host": "rds-endpoint.region.rds.amazonaws.com",
  "database": "user_management",
  "username": "admin",
  "password": "secure-password"
}'

# Redis configuration
aws secretsmanager create-secret --name "user-management/redis" --secret-string '{
  "host": "elasticache-endpoint.region.cache.amazonaws.com",
  "password": "redis-auth-token"
}'
```

### Service Discovery

The application automatically detects its environment:
- **Local**: Uses provided credentials or defaults
- **EC2**: Uses instance metadata service
- **ECS Fargate**: Uses task metadata service

## Troubleshooting

### Common Issues

#### 1. Container Won't Start
```bash
# Check logs
docker-compose logs app

# Check health status
docker-compose ps

# Inspect container
docker-compose exec app bash
```

#### 2. Database Connection Issues
```bash
# Test database connectivity
docker-compose exec app php artisan migrate:status

# Check database logs
docker-compose logs db

# Verify environment variables
docker-compose exec app env | grep DB_
```

#### 3. AWS Authentication Issues
```bash
# Verify AWS credentials
aws sts get-caller-identity

# Check IAM permissions
aws iam get-role --role-name ecsTaskExecutionRole

# Test AWS services
docker-compose exec app aws s3 ls
```

#### 4. Performance Issues
```bash
# Check resource usage
docker stats

# Monitor application logs
docker-compose logs -f app

# Check OPcache status
docker-compose exec app php -i | grep opcache
```

### Debug Commands

```bash
# Container shell access
docker-compose exec app bash

# Check PHP configuration
docker-compose exec app php -i

# Test application endpoints
curl -v http://localhost/up

# Check Laravel configuration
docker-compose exec app php artisan config:show

# View application logs
docker-compose exec app tail -f storage/logs/laravel.log
```

### Health Check Endpoints

- **Application Health**: `GET /up`
- **Database Health**: `GET /health/database`
- **Cache Health**: `GET /health/cache`

### Monitoring

#### CloudWatch Metrics
- Container CPU/Memory usage
- Application response times
- Error rates
- Database connections

#### CloudWatch Logs
- Application logs: `/ecs/user-management-app`
- Web server logs: Included in application logs
- System logs: ECS agent logs

## Best Practices

### Development
1. Use volume mounts for real-time development
2. Keep development and production environments similar
3. Use environment-specific configuration files
4. Run tests before committing code

### Production
1. Use multi-stage builds for smaller images
2. Implement proper health checks
3. Use IAM roles instead of access keys
4. Monitor application performance and logs
5. Implement proper backup strategies

### Security
1. Run containers as non-root users
2. Use secrets management for sensitive data
3. Implement security headers
4. Regularly update base images
5. Scan images for vulnerabilities

This guide provides comprehensive coverage of the Docker containerization setup. For specific issues or advanced configurations, refer to the individual configuration files in the `docker/` directory.
