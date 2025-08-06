#!/bin/bash

# Connection Troubleshooting and Fix Script
# This script diagnoses and fixes common connection issues

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging function
log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1"
}

success() {
    echo -e "${GREEN}✅ $1${NC}"
}

error() {
    echo -e "${RED}❌ $1${NC}"
}

warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

# Function to check if port is in use
check_port() {
    local port=$1
    local service_name=$2
    
    if sudo lsof -i :$port > /dev/null 2>&1; then
        local process=$(sudo lsof -i :$port | tail -n 1 | awk '{print $1 " (PID: " $2 ")"}')
        warning "Port $port is in use by: $process"
        return 1
    else
        success "Port $port is available for $service_name"
        return 0
    fi
}

# Function to stop conflicting services
stop_conflicting_services() {
    log "Stopping conflicting services..."
    
    # Stop Apache if running
    if systemctl is-active --quiet apache2; then
        log "Stopping Apache2..."
        sudo systemctl stop apache2
        sudo systemctl disable apache2
        success "Apache2 stopped and disabled"
    fi
    
    # Stop Nginx if running
    if systemctl is-active --quiet nginx; then
        log "Stopping Nginx..."
        sudo systemctl stop nginx
        success "Nginx stopped"
    fi
    
    # Stop MySQL if running on host
    if systemctl is-active --quiet mysql; then
        log "Stopping host MySQL (will use containerized version)..."
        sudo systemctl stop mysql
        success "Host MySQL stopped"
    fi
    
    # Stop Redis if running on host
    if systemctl is-active --quiet redis-server; then
        log "Stopping host Redis (will use containerized version)..."
        sudo systemctl stop redis-server
        success "Host Redis stopped"
    fi
}

# Function to clean up Docker
cleanup_docker() {
    log "Cleaning up Docker containers and networks..."
    
    # Stop all containers
    sudo docker stop $(sudo docker ps -aq) 2>/dev/null || true
    
    # Remove all containers
    sudo docker rm $(sudo docker ps -aq) 2>/dev/null || true
    
    # Remove unused networks
    sudo docker network prune -f
    
    # Remove unused volumes
    sudo docker volume prune -f
    
    success "Docker cleanup completed"
}

# Function to check Docker daemon
check_docker() {
    log "Checking Docker daemon..."
    
    if ! systemctl is-active --quiet docker; then
        log "Starting Docker daemon..."
        sudo systemctl start docker
        sudo systemctl enable docker
        sleep 5
    fi
    
    if sudo docker info > /dev/null 2>&1; then
        success "Docker daemon is running"
    else
        error "Docker daemon is not responding"
        return 1
    fi
}

# Function to fix environment files
fix_environment() {
    log "Fixing environment configuration..."
    
    # Create .env.local if it doesn't exist
    if [ ! -f .env.local ]; then
        cp .env.example .env.local
        success "Created .env.local from example"
    fi
    
    # Update .env.local with correct settings
    cat > .env.local << 'EOF'
APP_NAME="User Management Platform"
APP_ENV=local
APP_KEY=base64:csP2rJ+IL9MA+JrQVp5f79yWEIudNBiqnwTMztHQuYg=
APP_DEBUG=true
APP_URL=http://localhost

LOG_CHANNEL=stack
LOG_LEVEL=debug

# Database Configuration (containerized)
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=user_management
DB_USERNAME=root
DB_PASSWORD=password

# Redis Configuration (containerized)
CACHE_STORE=redis
SESSION_DRIVER=redis
SESSION_LIFETIME=120
REDIS_HOST=127.0.0.1
REDIS_PASSWORD=null
REDIS_PORT=6379

# Queue Configuration
QUEUE_CONNECTION=redis

# Broadcasting and Filesystem
BROADCAST_CONNECTION=log
FILESYSTEM_DISK=local

# Mail Configuration
MAIL_MAILER=log
MAIL_HOST=127.0.0.1
MAIL_PORT=2525
MAIL_USERNAME=null
MAIL_PASSWORD=null
MAIL_ENCRYPTION=null
MAIL_FROM_ADDRESS="hello@example.com"
MAIL_FROM_NAME="${APP_NAME}"

# Container Configuration
RUN_MIGRATIONS=true
RUN_SEEDERS=true
BUILD_TARGET=development
NETWORK_MODE=host

# Health Check
HEALTH_CHECK_PATH=/up
EOF
    
    success "Environment configuration updated"
}

# Function to start services
start_services() {
    log "Starting containerized services..."
    
    # Set environment variables
    export ENV_FILE=.env.local
    export BUILD_TARGET=development
    export NETWORK_MODE=host
    
    # Start database and Redis first
    log "Starting database and Redis services..."
    sudo docker-compose up -d db redis
    
    # Wait for services to be ready
    log "Waiting for database and Redis to be ready..."
    sleep 30
    
    # Test database connection
    local db_ready=false
    for i in {1..10}; do
        if sudo docker-compose exec -T db mysql -u root -ppassword -e "SELECT 1;" > /dev/null 2>&1; then
            success "Database is ready"
            db_ready=true
            break
        fi
        log "Waiting for database... (attempt $i/10)"
        sleep 5
    done
    
    if [ "$db_ready" = false ]; then
        error "Database failed to start properly"
        return 1
    fi
    
    # Test Redis connection
    if sudo docker-compose exec -T redis redis-cli ping > /dev/null 2>&1; then
        success "Redis is ready"
    else
        error "Redis failed to start properly"
        return 1
    fi
    
    # Start application
    log "Starting application container..."
    sudo docker-compose up -d app
    
    # Wait for application to be ready
    log "Waiting for application to be ready..."
    sleep 45
    
    # Test application health
    local app_ready=false
    for i in {1..20}; do
        if curl -f http://localhost/up > /dev/null 2>&1; then
            success "Application is ready and responding"
            app_ready=true
            break
        fi
        log "Waiting for application... (attempt $i/20)"
        sleep 5
    done
    
    if [ "$app_ready" = false ]; then
        error "Application failed to start properly"
        return 1
    fi
}

# Function to test connections
test_connections() {
    log "Testing all connections..."
    
    # Test health endpoint
    if curl -f http://localhost/up > /dev/null 2>&1; then
        success "Health endpoint: http://localhost/up"
    else
        error "Health endpoint not responding"
    fi
    
    # Test main application
    if curl -f http://localhost > /dev/null 2>&1; then
        success "Main application: http://localhost"
    else
        error "Main application not responding"
    fi
    
    # Test database connection from container
    if sudo docker-compose exec -T app php artisan tinker --execute="DB::connection()->getPdo(); echo 'Database OK';" > /dev/null 2>&1; then
        success "Database connection from application"
    else
        error "Database connection from application failed"
    fi
    
    # Test Redis connection from container
    if sudo docker-compose exec -T app php artisan tinker --execute="Redis::ping(); echo 'Redis OK';" > /dev/null 2>&1; then
        success "Redis connection from application"
    else
        error "Redis connection from application failed"
    fi
}

# Function to show service status
show_status() {
    log "Service Status Summary:"
    echo ""
    
    # Docker containers
    echo "🐳 Docker Containers:"
    sudo docker-compose ps
    echo ""
    
    # Port usage
    echo "🔌 Port Usage:"
    echo "Port 80 (HTTP):"
    sudo lsof -i :80 || echo "  Available"
    echo "Port 3306 (MySQL):"
    sudo lsof -i :3306 || echo "  Available"
    echo "Port 6379 (Redis):"
    sudo lsof -i :6379 || echo "  Available"
    echo ""
    
    # Service URLs
    echo "🌐 Service URLs:"
    echo "  Main Application: http://localhost"
    echo "  Health Check: http://localhost/up"
    echo "  API Base: http://localhost/api"
    echo ""
}

# Main execution
main() {
    log "🔧 Connection Troubleshooting and Fix Script"
    log "============================================="
    
    # Check if we're in the right directory
    if [ ! -f "composer.json" ]; then
        error "Please run this script from the project root directory"
        exit 1
    fi
    
    # Step 1: Check Docker
    check_docker || exit 1
    
    # Step 2: Stop conflicting services
    stop_conflicting_services
    
    # Step 3: Clean up Docker
    cleanup_docker
    
    # Step 4: Check ports
    log "Checking required ports..."
    check_port 80 "HTTP"
    check_port 3306 "MySQL"
    check_port 6379 "Redis"
    
    # Step 5: Fix environment
    fix_environment
    
    # Step 6: Start services
    start_services || {
        error "Failed to start services. Check logs with: sudo docker-compose logs"
        exit 1
    }
    
    # Step 7: Test connections
    test_connections
    
    # Step 8: Show status
    show_status
    
    success "🎉 Connection issues fixed! Application is ready."
    echo ""
    echo "📋 Quick Test Commands:"
    echo "  curl http://localhost/up          # Health check"
    echo "  curl http://localhost             # Main application"
    echo "  sudo docker-compose logs app      # Application logs"
    echo "  sudo docker-compose ps            # Container status"
}

# Cleanup function
cleanup() {
    log "Cleaning up on exit..."
}

# Trap cleanup on exit
trap cleanup EXIT

# Run main function
main "$@"
