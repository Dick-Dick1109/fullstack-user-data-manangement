#!/bin/bash

# Environment Configuration Script
# This script handles seamless environment variable management across different deployment environments

set -e

# Function to log configuration messages
config_log() {
    echo "[ENV-CONFIG] $1"
}

# Function to detect current environment
detect_environment() {
    # Check for explicit environment setting
    if [ -n "$DEPLOYMENT_ENV" ]; then
        echo "$DEPLOYMENT_ENV"
        return
    fi
    
    # Check for ECS Fargate
    if [ -n "$ECS_CONTAINER_METADATA_URI_V4" ] || [ "$AWS_EXECUTION_ENV" = "AWS_ECS_FARGATE" ]; then
        echo "production"
        return
    fi
    
    # Check for EC2 instance
    if curl -s --max-time 3 http://169.254.169.254/latest/meta-data/instance-id > /dev/null 2>&1; then
        echo "production"
        return
    fi
    
    # Default to local development
    echo "local"
}

# Function to load environment-specific variables
load_environment_config() {
    local env_type=$(detect_environment)
    config_log "Detected environment: $env_type"
    
    case $env_type in
        "local"|"development")
            config_log "Loading local development configuration"
            
            # Database configuration for local containerized database
            export DB_CONNECTION=${DB_CONNECTION:-mysql}
            export DB_HOST=${DB_HOST:-127.0.0.1}
            export DB_PORT=${DB_PORT:-3306}
            export DB_DATABASE=${DB_DATABASE:-user_management}
            export DB_USERNAME=${DB_USERNAME:-root}
            export DB_PASSWORD=${DB_PASSWORD:-password}
            
            # Redis configuration for local Redis
            export REDIS_HOST=${REDIS_HOST:-127.0.0.1}
            export REDIS_PORT=${REDIS_PORT:-6379}
            export REDIS_PASSWORD=${REDIS_PASSWORD:-}
            
            # Cache and session configuration
            export CACHE_STORE=${CACHE_STORE:-redis}
            export SESSION_DRIVER=${SESSION_DRIVER:-redis}
            export QUEUE_CONNECTION=${QUEUE_CONNECTION:-redis}
            
            # File storage (local for development)
            export FILESYSTEM_DISK=${FILESYSTEM_DISK:-local}
            
            # Mail configuration (log driver for development)
            export MAIL_MAILER=${MAIL_MAILER:-log}
            
            # Development flags
            export APP_DEBUG=${APP_DEBUG:-true}
            export APP_ENV=${APP_ENV:-local}
            export LOG_LEVEL=${LOG_LEVEL:-debug}
            ;;
            
        "production")
            config_log "Loading production configuration"
            
            # Database configuration for RDS
            export DB_CONNECTION=${DB_CONNECTION:-mysql}
            export DB_HOST=${DB_HOST:-${RDS_HOSTNAME}}
            export DB_PORT=${DB_PORT:-${RDS_PORT:-3306}}
            export DB_DATABASE=${DB_DATABASE:-${RDS_DB_NAME}}
            export DB_USERNAME=${DB_USERNAME:-${RDS_USERNAME}}
            export DB_PASSWORD=${DB_PASSWORD:-${RDS_PASSWORD}}
            
            # Redis configuration for ElastiCache
            export REDIS_HOST=${REDIS_HOST:-${ELASTICACHE_ENDPOINT}}
            export REDIS_PORT=${REDIS_PORT:-6379}
            export REDIS_PASSWORD=${REDIS_PASSWORD:-${ELASTICACHE_AUTH_TOKEN}}
            
            # Cache and session configuration
            export CACHE_STORE=${CACHE_STORE:-redis}
            export SESSION_DRIVER=${SESSION_DRIVER:-redis}
            export QUEUE_CONNECTION=${QUEUE_CONNECTION:-redis}
            
            # File storage (S3 for production)
            export FILESYSTEM_DISK=${FILESYSTEM_DISK:-s3}
            export AWS_BUCKET=${AWS_BUCKET:-${S3_BUCKET_NAME}}
            export AWS_DEFAULT_REGION=${AWS_DEFAULT_REGION:-${AWS_REGION:-us-east-1}}
            
            # Mail configuration (SES for production)
            export MAIL_MAILER=${MAIL_MAILER:-ses}
            export MAIL_FROM_ADDRESS=${MAIL_FROM_ADDRESS:-${SES_FROM_EMAIL}}
            
            # Production flags
            export APP_DEBUG=${APP_DEBUG:-false}
            export APP_ENV=${APP_ENV:-production}
            export LOG_LEVEL=${LOG_LEVEL:-error}
            ;;
            
        "testing")
            config_log "Loading testing configuration"
            
            # Database configuration for testing (SQLite)
            export DB_CONNECTION=${DB_CONNECTION:-sqlite}
            export DB_DATABASE=${DB_DATABASE:-/var/www/html/database/database.sqlite}
            
            # Cache and session configuration (array drivers for testing)
            export CACHE_STORE=${CACHE_STORE:-array}
            export SESSION_DRIVER=${SESSION_DRIVER:-array}
            export QUEUE_CONNECTION=${QUEUE_CONNECTION:-sync}
            
            # Mail configuration (array driver for testing)
            export MAIL_MAILER=${MAIL_MAILER:-array}
            
            # Testing flags
            export APP_DEBUG=${APP_DEBUG:-true}
            export APP_ENV=${APP_ENV:-testing}
            export LOG_LEVEL=${LOG_LEVEL:-debug}
            ;;
    esac
}

# Function to validate required environment variables
validate_environment() {
    local env_type=$(detect_environment)
    local missing_vars=()
    
    # Common required variables
    if [ -z "$APP_KEY" ]; then
        missing_vars+=("APP_KEY")
    fi
    
    case $env_type in
        "production")
            # Production-specific required variables
            if [ -z "$DB_HOST" ] && [ -z "$RDS_HOSTNAME" ]; then
                missing_vars+=("DB_HOST or RDS_HOSTNAME")
            fi
            
            if [ -z "$DB_DATABASE" ] && [ -z "$RDS_DB_NAME" ]; then
                missing_vars+=("DB_DATABASE or RDS_DB_NAME")
            fi
            
            if [ -z "$DB_USERNAME" ] && [ -z "$RDS_USERNAME" ]; then
                missing_vars+=("DB_USERNAME or RDS_USERNAME")
            fi
            
            if [ -z "$DB_PASSWORD" ] && [ -z "$RDS_PASSWORD" ]; then
                missing_vars+=("DB_PASSWORD or RDS_PASSWORD")
            fi
            ;;
    esac
    
    if [ ${#missing_vars[@]} -gt 0 ]; then
        config_log "ERROR: Missing required environment variables:"
        for var in "${missing_vars[@]}"; do
            config_log "  - $var"
        done
        return 1
    fi
    
    config_log "Environment validation passed"
    return 0
}

# Function to setup AWS configuration based on environment
setup_aws_config() {
    local env_type=$(detect_environment)
    
    case $env_type in
        "production")
            # Production AWS configuration
            export AWS_DEFAULT_REGION=${AWS_DEFAULT_REGION:-${AWS_REGION:-us-east-1}}
            
            # Configure for IAM roles (no explicit credentials)
            unset AWS_ACCESS_KEY_ID
            unset AWS_SECRET_ACCESS_KEY
            
            config_log "AWS configured for production with IAM roles"
            ;;
            
        "local"|"development")
            # Local development AWS configuration
            export AWS_DEFAULT_REGION=${AWS_DEFAULT_REGION:-us-east-1}
            
            if [ -n "$AWS_ACCESS_KEY_ID" ] && [ -n "$AWS_SECRET_ACCESS_KEY" ]; then
                config_log "AWS configured with provided credentials for local development"
            else
                config_log "AWS credentials not provided - AWS services will be disabled"
            fi
            ;;
    esac
}

# Function to export all configuration
export_configuration() {
    config_log "Exporting environment configuration..."
    
    # Load environment-specific configuration
    load_environment_config
    
    # Setup AWS configuration
    setup_aws_config
    
    # Validate configuration
    if ! validate_environment; then
        config_log "ERROR: Environment validation failed"
        exit 1
    fi
    
    # Export additional computed variables
    export DEPLOYMENT_ENVIRONMENT=$(detect_environment)
    export CONFIG_LOADED=true
    
    config_log "Environment configuration loaded successfully"
}

# Main execution
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
    # Script is being executed directly
    export_configuration
else
    # Script is being sourced
    export_configuration
fi