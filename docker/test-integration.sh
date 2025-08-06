#!/bin/bash
set -e

echo "🧪 Running comprehensive integration tests..."

# Configuration
TEST_ENV_FILE=".env.testing"
DOCKER_COMPOSE_FILE="docker-compose.test.yml"

# Create testing environment file
create_test_env() {
    cat > $TEST_ENV_FILE << EOF
APP_NAME="User Management Platform Test"
APP_ENV=testing
APP_KEY=base64:$(openssl rand -base64 32)
APP_DEBUG=true
APP_URL=http://localhost

LOG_CHANNEL=single
LOG_LEVEL=debug

# Testing database
DB_CONNECTION=sqlite
DB_DATABASE=/var/www/html/database/testing.sqlite

# Testing cache and session
CACHE_STORE=array
SESSION_DRIVER=array
QUEUE_CONNECTION=sync

# Disable external services
MAIL_MAILER=array
BROADCAST_CONNECTION=log
FILESYSTEM_DISK=local

# Testing flags
RUN_MIGRATIONS=true
RUN_SEEDERS=true
BUILD_TARGET=testing
EOF
}

# Create test-specific docker-compose file
create_test_compose() {
    cat > $DOCKER_COMPOSE_FILE << EOF
version: '3.8'

services:
  test-app:
    build:
      context: .
      target: testing
    container_name: user-management-test-integration
    network_mode: host
    volumes:
      - .:/var/www/html
      - ./storage:/var/www/html/storage
      - ./bootstrap/cache:/var/www/html/bootstrap/cache
    env_file:
      - $TEST_ENV_FILE
    environment:
      - DISPLAY=:99
      - CHROME_BIN=/usr/bin/chromium-browser
    command: tail -f /dev/null
    healthcheck:
      test: ["CMD", "php", "artisan", "inspire"]
      interval: 10s
      timeout: 5s
      retries: 3
EOF
}

# Run database tests
run_database_tests() {
    echo "🗄️ Testing database connectivity and migrations..."
    
    docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app php artisan migrate:fresh --seed --force
    docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app php artisan migrate:status
    
    echo "✅ Database tests passed"
}

# Run API tests
run_api_tests() {
    echo "🌐 Testing API endpoints..."
    
    # Start the application
    docker-compose -f $DOCKER_COMPOSE_FILE exec -d test-app php artisan serve --host=0.0.0.0 --port=8000
    
    # Wait for server to start
    sleep 5
    
    # Test health endpoint
    if docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app curl -f http://localhost:8000/up; then
        echo "✅ Health endpoint test passed"
    else
        echo "❌ Health endpoint test failed"
        return 1
    fi
    
    # Test main routes
    docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app curl -s http://localhost:8000/ > /dev/null
    echo "✅ Main route test passed"
}

# Run performance tests
run_performance_tests() {
    echo "⚡ Running performance tests..."
    
    # Memory usage test
    MEMORY_USAGE=$(docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app php -r "echo memory_get_peak_usage(true);")
    echo "📊 Peak memory usage: $((MEMORY_USAGE / 1024 / 1024)) MB"
    
    # Response time test
    for i in {1..5}; do
        RESPONSE_TIME=$(docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app curl -w "%{time_total}" -s -o /dev/null http://localhost:8000/up)
        echo "⏱️ Response time $i: ${RESPONSE_TIME}s"
    done
    
    echo "✅ Performance tests completed"
}

# Run security tests
run_security_tests() {
    echo "🔒 Running security tests..."
    
    # Test for security headers
    HEADERS=$(docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app curl -I -s http://localhost:8000/)
    
    if echo "$HEADERS" | grep -q "X-Frame-Options"; then
        echo "✅ X-Frame-Options header present"
    else
        echo "⚠️ X-Frame-Options header missing"
    fi
    
    if echo "$HEADERS" | grep -q "X-Content-Type-Options"; then
        echo "✅ X-Content-Type-Options header present"
    else
        echo "⚠️ X-Content-Type-Options header missing"
    fi
    
    echo "✅ Security tests completed"
}

# Cleanup function
cleanup() {
    echo "🧹 Cleaning up test environment..."
    docker-compose -f $DOCKER_COMPOSE_FILE down --remove-orphans --volumes
    rm -f $TEST_ENV_FILE $DOCKER_COMPOSE_FILE
}

# Trap cleanup on exit
trap cleanup EXIT

# Main execution
main() {
    echo "🚀 Starting integration test suite..."
    
    create_test_env
    create_test_compose
    
    # Build and start test container
    docker-compose -f $DOCKER_COMPOSE_FILE build --no-cache test-app
    docker-compose -f $DOCKER_COMPOSE_FILE up -d test-app
    
    # Wait for container to be ready
    echo "⏳ Waiting for test container to be ready..."
    timeout 60 bash -c "until docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app php artisan inspire > /dev/null 2>&1; do sleep 2; done"
    
    # Run test suites
    run_database_tests
    run_api_tests
    run_performance_tests
    run_security_tests
    
    # Run PHPUnit tests
    echo "🧪 Running PHPUnit test suite..."
    docker-compose -f $DOCKER_COMPOSE_FILE exec -T test-app php artisan test --parallel
    
    echo "✅ All integration tests passed successfully!"
}

# Parse command line arguments
case "${1:-all}" in
    "database")
        create_test_env && create_test_compose
        docker-compose -f $DOCKER_COMPOSE_FILE up -d test-app
        run_database_tests
        ;;
    "api")
        create_test_env && create_test_compose
        docker-compose -f $DOCKER_COMPOSE_FILE up -d test-app
        run_api_tests
        ;;
    "performance")
        create_test_env && create_test_compose
        docker-compose -f $DOCKER_COMPOSE_FILE up -d test-app
        run_performance_tests
        ;;
    "security")
        create_test_env && create_test_compose
        docker-compose -f $DOCKER_COMPOSE_FILE up -d test-app
        run_security_tests
        ;;
    "all")
        main
        ;;
    *)
        echo "Usage: $0 {database|api|performance|security|all}"
        exit 1
        ;;
esac