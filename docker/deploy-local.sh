#!/bin/bash
set -e

# Local Development Deployment Script
# This script helps manage the local development environment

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

# Function to check if Docker is running
check_docker() {
    if ! docker info > /dev/null 2>&1; then
        print_status $RED "❌ Docker is not running. Please start Docker and try again."
        exit 1
    fi
    print_status $GREEN "✅ Docker is running"
}

# Function to check if required files exist
check_files() {
    local required_files=(
        "docker-compose.yml"
        "Dockerfile"
        ".env.local"
    )
    
    for file in "${required_files[@]}"; do
        if [ ! -f "$file" ]; then
            print_status $RED "❌ Required file not found: $file"
            exit 1
        fi
    done
    
    print_status $GREEN "✅ All required files found"
}

# Function to setup environment
setup_environment() {
    print_status $BLUE "🔧 Setting up local environment..."
    
    # Copy local environment file if .env doesn't exist
    if [ ! -f ".env" ]; then
        print_status $YELLOW "Copying .env.local to .env"
        cp .env.local .env
    fi
    
    # Set environment variables for local development
    export ENV_FILE=.env.local
    export BUILD_TARGET=development
    export NETWORK_MODE=host
    export RUN_MIGRATIONS=true
    export RUN_SEEDERS=true
    
    print_status $GREEN "✅ Environment setup completed"
}

# Function to start services
start_services() {
    print_status $BLUE "🚀 Starting local development services..."
    
    # Pull latest images if needed
    print_status $YELLOW "Pulling latest base images..."
    docker-compose pull db redis
    
    # Build the application image
    print_status $YELLOW "Building application image..."
    docker-compose build app
    
    # Start all services
    print_status $YELLOW "Starting services..."
    docker-compose up -d
    
    # Wait for services to be healthy
    print_status $YELLOW "Waiting for services to be ready..."
    local max_attempts=30
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if docker-compose ps | grep -q "healthy\|Up"; then
            print_status $GREEN "✅ Services are ready"
            break
        fi
        
        if [ $attempt -eq $max_attempts ]; then
            print_status $RED "❌ Services failed to start within timeout"
            docker-compose logs
            exit 1
        fi
        
        sleep 2
        attempt=$((attempt + 1))
    done
}

# Function to run initial setup
initial_setup() {
    print_status $BLUE "⚙️ Running initial application setup..."
    
    # Wait a bit more for the application to be fully ready
    sleep 5
    
    # Generate application key if needed
    print_status $YELLOW "Ensuring application key is set..."
    docker-compose exec -T app php artisan key:generate --no-interaction --force
    
    # Run migrations
    print_status $YELLOW "Running database migrations..."
    docker-compose exec -T app php artisan migrate --no-interaction --force
    
    # Run seeders
    print_status $YELLOW "Running database seeders..."
    docker-compose exec -T app php artisan db:seed --no-interaction --force
    
    # Create storage link
    print_status $YELLOW "Creating storage link..."
    docker-compose exec -T app php artisan storage:link --no-interaction
    
    # Clear caches
    print_status $YELLOW "Clearing application caches..."
    docker-compose exec -T app php artisan config:clear --no-interaction
    docker-compose exec -T app php artisan cache:clear --no-interaction
    
    print_status $GREEN "✅ Initial setup completed"
}

# Function to test the application
test_application() {
    print_status $BLUE "🧪 Testing application..."
    
    # Test health endpoint
    local max_attempts=10
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if curl -f -s http://localhost/up > /dev/null 2>&1; then
            print_status $GREEN "✅ Application health check passed"
            break
        fi
        
        if [ $attempt -eq $max_attempts ]; then
            print_status $RED "❌ Application health check failed"
            print_status $YELLOW "Application logs:"
            docker-compose logs app | tail -20
            exit 1
        fi
        
        sleep 3
        attempt=$((attempt + 1))
    done
    
    # Test database connectivity
    if docker-compose exec -T app php artisan migrate:status > /dev/null 2>&1; then
        print_status $GREEN "✅ Database connectivity test passed"
    else
        print_status $RED "❌ Database connectivity test failed"
        exit 1
    fi
    
    # Test Redis connectivity
    if docker-compose exec -T app php artisan tinker --execute="Redis::ping()" 2>/dev/null | grep -q "PONG"; then
        print_status $GREEN "✅ Redis connectivity test passed"
    else
        print_status $YELLOW "⚠️ Redis connectivity test failed (non-critical)"
    fi
}

# Function to show status
show_status() {
    print_status $BLUE "📊 Service Status"
    print_status $BLUE "================"
    
    # Show running containers
    docker-compose ps
    
    echo ""
    print_status $GREEN "🌐 Application URLs:"
    print_status $GREEN "  Main application: http://localhost"
    print_status $GREEN "  Health check: http://localhost/up"
    
    echo ""
    print_status $BLUE "🔧 Useful commands:"
    print_status $BLUE "  View logs: docker-compose logs -f app"
    print_status $BLUE "  Access shell: docker-compose exec app bash"
    print_status $BLUE "  Run tests: ./docker/run-tests.sh all"
    print_status $BLUE "  Stop services: docker-compose down"
    print_status $BLUE "  Restart services: docker-compose restart"
}

# Function to stop services
stop_services() {
    print_status $BLUE "🛑 Stopping local development services..."
    docker-compose down
    print_status $GREEN "✅ Services stopped"
}

# Function to clean up
cleanup() {
    print_status $BLUE "🧹 Cleaning up local environment..."
    docker-compose down --volumes --remove-orphans
    docker system prune -f
    print_status $GREEN "✅ Cleanup completed"
}

# Function to show help
show_help() {
    echo "Local Development Deployment Script"
    echo "=================================="
    echo ""
    echo "Usage: $0 [COMMAND]"
    echo ""
    echo "Commands:"
    echo "  start     Start the local development environment (default)"
    echo "  stop      Stop all services"
    echo "  restart   Restart all services"
    echo "  status    Show service status"
    echo "  logs      Show application logs"
    echo "  shell     Access application shell"
    echo "  test      Run application tests"
    echo "  cleanup   Stop services and clean up volumes"
    echo "  help      Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0                    # Start development environment"
    echo "  $0 start              # Start development environment"
    echo "  $0 stop               # Stop all services"
    echo "  $0 logs               # Show logs"
    echo "  $0 shell              # Access application shell"
}

# Main function
main() {
    local command=${1:-start}
    
    case $command in
        "start")
            check_docker
            check_files
            setup_environment
            start_services
            initial_setup
            test_application
            show_status
            ;;
        "stop")
            stop_services
            ;;
        "restart")
            print_status $BLUE "🔄 Restarting services..."
            docker-compose restart
            test_application
            show_status
            ;;
        "status")
            show_status
            ;;
        "logs")
            docker-compose logs -f app
            ;;
        "shell")
            docker-compose exec app bash
            ;;
        "test")
            ./docker/run-tests.sh all
            ;;
        "cleanup")
            cleanup
            ;;
        "help"|"-h"|"--help")
            show_help
            ;;
        *)
            print_status $RED "❌ Unknown command: $command"
            show_help
            exit 1
            ;;
    esac
}

# Handle script interruption
trap 'print_status $RED "❌ Operation interrupted"; exit 1' INT TERM

# Run main function
main "$@"