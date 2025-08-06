#!/bin/bash
set -e

# Function to log messages with timestamps
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

# Function to check if running in AWS environment
detect_aws_environment() {
    # Check for ECS Fargate
    if [ -n "$ECS_CONTAINER_METADATA_URI_V4" ] || [ "$AWS_EXECUTION_ENV" = "AWS_ECS_FARGATE" ]; then
        echo "fargate"
        return
    fi
    
    # Check for EC2 instance
    if curl -s --max-time 3 http://169.254.169.254/latest/meta-data/instance-id > /dev/null 2>&1; then
        echo "ec2"
        return
    fi
    
    echo "local"
}

# Function to configure AWS credentials based on environment
configure_aws() {
    local aws_env=$(detect_aws_environment)
    
    case $aws_env in
        "fargate")
            log "Detected ECS Fargate environment - using task IAM role"
            # Clear any existing credentials to use task role
            unset AWS_ACCESS_KEY_ID
            unset AWS_SECRET_ACCESS_KEY
            export AWS_METADATA_SERVICE_TIMEOUT=10
            export AWS_METADATA_SERVICE_NUM_ATTEMPTS=3
            
            # Configure AWS CLI for ECS task role
            mkdir -p /root/.aws /home/www-data/.aws
            cat > /root/.aws/config << EOF
[default]
region = ${AWS_DEFAULT_REGION:-us-east-1}
credential_source = EcsContainer
EOF
            cp /root/.aws/config /home/www-data/.aws/config
            chown -R www-data:www-data /home/www-data/.aws
            ;;
            
        "ec2")
            log "Detected EC2 environment - using instance IAM role"
            # Clear any existing credentials to use instance role
            unset AWS_ACCESS_KEY_ID
            unset AWS_SECRET_ACCESS_KEY
            export AWS_METADATA_SERVICE_TIMEOUT=10
            export AWS_METADATA_SERVICE_NUM_ATTEMPTS=3
            
            # Configure AWS CLI for EC2 instance role
            mkdir -p /root/.aws /home/www-data/.aws
            cat > /root/.aws/config << EOF
[default]
region = ${AWS_DEFAULT_REGION:-us-east-1}
credential_source = Ec2InstanceMetadata
EOF
            cp /root/.aws/config /home/www-data/.aws/config
            chown -R www-data:www-data /home/www-data/.aws
            ;;
            
        "local")
            log "Detected local development environment"
            # Use provided credentials or default to local development
            if [ -n "$AWS_ACCESS_KEY_ID" ] && [ -n "$AWS_SECRET_ACCESS_KEY" ]; then
                log "Using provided AWS credentials for local development"
            else
                log "No AWS credentials provided - AWS services will not be available"
            fi
            ;;
    esac
    
    # Set AWS region from environment or default
    export AWS_DEFAULT_REGION=${AWS_DEFAULT_REGION:-us-east-1}
    
    # Validate AWS configuration if needed for production
    if [ "$APP_ENV" = "production" ] && [ -n "$AWS_BUCKET" ]; then
        log "Validating AWS configuration..."
        if timeout 10 aws sts get-caller-identity > /dev/null 2>&1; then
            log "AWS credentials validated successfully"
        else
            log "Warning: AWS credentials validation failed - some features may not work"
        fi
    fi
}

# Function to wait for database connection
wait_for_database() {
    if [ "$DB_CONNECTION" = "mysql" ] && [ "$APP_ENV" != "testing" ]; then
        log "Waiting for database connection..."
        local max_attempts=30
        local attempt=1
        
        while [ $attempt -le $max_attempts ]; do
            if php artisan migrate:status > /dev/null 2>&1; then
                log "Database connection established"
                return 0
            fi
            
            log "Database not ready (attempt $attempt/$max_attempts), waiting 5 seconds..."
            sleep 5
            attempt=$((attempt + 1))
        done
        
        log "Error: Could not establish database connection after $max_attempts attempts"
        exit 1
    fi
}

# Function to handle Laravel application setup
setup_laravel() {
    # Generate application key if not set
    if [ -z "$APP_KEY" ] || [ "$APP_KEY" = "" ]; then
        log "Generating application key..."
        php artisan key:generate --no-interaction --force
    fi
    
    # Run database migrations
    if [ "$RUN_MIGRATIONS" = "true" ]; then
        log "Running database migrations..."
        php artisan migrate --force --no-interaction
    fi
    
    # Run database seeders in development
    if [ "$APP_ENV" = "local" ] && [ "$RUN_SEEDERS" = "true" ]; then
        log "Running database seeders..."
        php artisan db:seed --no-interaction --force
    fi
    
    # Create storage link if it doesn't exist
    if [ ! -L "/var/www/html/public/storage" ]; then
        log "Creating storage link..."
        php artisan storage:link --no-interaction
    fi
    
    # Environment-specific optimizations
    case "$APP_ENV" in
        "production")
            log "Optimizing for production..."
            php artisan config:cache --no-interaction
            php artisan route:cache --no-interaction
            php artisan view:cache --no-interaction
            php artisan event:cache --no-interaction
            ;;
            
        "local"|"development")
            log "Clearing caches for development..."
            php artisan config:clear --no-interaction || true
            php artisan route:clear --no-interaction || true
            php artisan view:clear --no-interaction || true
            php artisan cache:clear --no-interaction || true
            ;;
            
        "testing")
            log "Setting up testing environment..."
            php artisan config:clear --no-interaction || true
            # Ensure test database exists
            if [ "$DB_CONNECTION" = "sqlite" ] && [ ! -f "$DB_DATABASE" ]; then
                touch "$DB_DATABASE"
                chmod 664 "$DB_DATABASE"
            fi
            ;;
    esac
}

# Function to set proper permissions
set_permissions() {
    log "Setting proper file permissions..."
    
    # Ensure directories exist
    mkdir -p storage/logs storage/framework/{cache,sessions,views} bootstrap/cache
    
    # Set ownership and permissions
    if [ "$APP_ENV" = "production" ]; then
        # Production: more restrictive permissions
        chown -R www-data:www-data storage bootstrap/cache
        chmod -R 755 storage bootstrap/cache
        find storage -type f -exec chmod 644 {} \;
    else
        # Development: more permissive for easier development
        chown -R www-data:www-data storage bootstrap/cache
        chmod -R 775 storage bootstrap/cache
    fi
}

# Function to perform health check
health_check() {
    local health_endpoint="http://localhost${HEALTH_CHECK_PATH:-/up}"
    log "Performing initial health check on $health_endpoint"
    
    # Wait a moment for services to start
    sleep 2
    
    local max_attempts=10
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if curl -f -s "$health_endpoint" > /dev/null 2>&1; then
            log "Health check passed"
            return 0
        fi
        
        log "Health check failed (attempt $attempt/$max_attempts), retrying in 3 seconds..."
        sleep 3
        attempt=$((attempt + 1))
    done
    
    log "Warning: Health check failed after $max_attempts attempts"
    return 1
}

# Main initialization
log "Starting Laravel application initialization..."
log "Environment: $APP_ENV"
log "PHP Version: $(php -v | head -n 1)"

# Configure AWS environment
configure_aws

# Wait for database if needed
wait_for_database

# Setup Laravel application
setup_laravel

# Set proper permissions
set_permissions

log "Application initialization completed successfully"

# Start background health check for production
if [ "$APP_ENV" = "production" ]; then
    (sleep 30 && health_check) &
fi

# Execute the main command
log "Starting main application process: $*"
exec "$@"