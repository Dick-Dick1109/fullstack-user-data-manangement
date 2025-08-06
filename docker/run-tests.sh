#!/bin/bash
set -e

echo "🧪 Starting comprehensive test suite..."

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
    echo -e "${color}${message}${NC}"
}

# Function to run tests with proper cleanup
run_tests() {
    local test_type=$1
    print_status $BLUE "🔍 Running ${test_type} tests..."
    
    case $test_type in
        "unit")
            print_status $YELLOW "Running unit tests..."
            docker-compose --profile testing run --rm test php artisan test --testsuite=Unit --parallel --stop-on-failure
            ;;
        "feature")
            print_status $YELLOW "Running feature tests..."
            docker-compose --profile testing run --rm test php artisan test --testsuite=Feature --parallel --stop-on-failure
            ;;
        "integration")
            print_status $YELLOW "Running integration tests..."
            docker-compose --profile testing run --rm test php artisan test --parallel --stop-on-failure
            ;;
        "e2e")
            print_status $YELLOW "🌐 Starting E2E tests with browser automation..."
            docker-compose --profile testing run --rm test-e2e
            ;;
        "all")
            run_tests "unit"
            run_tests "feature" 
            run_tests "integration"
            # run_tests "e2e"  # Uncomment when Dusk tests are available
            ;;
    esac
}

# Health check test
health_check() {
    print_status $BLUE "🏥 Running health check tests..."
    
    # Start services for health check
    docker-compose up -d app
    
    # Wait for application to be ready
    print_status $YELLOW "Waiting for application to start..."
    local max_attempts=30
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if curl -f -s http://localhost/up > /dev/null 2>&1; then
            print_status $GREEN "✅ Application is ready"
            break
        fi
        
        if [ $attempt -eq $max_attempts ]; then
            print_status $RED "❌ Application failed to start within timeout"
            docker-compose logs app
            docker-compose down
            exit 1
        fi
        
        sleep 2
        attempt=$((attempt + 1))
    done
    
    # Test health endpoint
    print_status $YELLOW "Testing health endpoint..."
    local health_response=$(curl -s -w "%{http_code}" http://localhost/up)
    local http_code="${health_response: -3}"
    
    if [ "$http_code" = "200" ]; then
        print_status $GREEN "✅ Health check passed (HTTP $http_code)"
    else
        print_status $RED "❌ Health check failed (HTTP $http_code)"
        docker-compose logs app
        docker-compose down
        exit 1
    fi
    
    # Test database connectivity
    print_status $YELLOW "Testing database connectivity..."
    if docker-compose exec -T app php artisan migrate:status > /dev/null 2>&1; then
        print_status $GREEN "✅ Database connectivity test passed"
    else
        print_status $RED "❌ Database connectivity test failed"
        docker-compose logs app
        docker-compose logs db
        docker-compose down
        exit 1
    fi
    
    # Test Redis connectivity
    print_status $YELLOW "Testing Redis connectivity..."
    if docker-compose exec -T app php artisan tinker --execute="Redis::ping()" | grep -q "PONG"; then
        print_status $GREEN "✅ Redis connectivity test passed"
    else
        print_status $RED "❌ Redis connectivity test failed"
        docker-compose logs app
        docker-compose logs redis
        docker-compose down
        exit 1
    fi
    
    # Cleanup
    docker-compose down
}

# Performance test
performance_test() {
    print_status $BLUE "⚡ Running basic performance tests..."
    
    docker-compose up -d app
    
    # Wait for application to be ready
    print_status $YELLOW "Waiting for application to start..."
    timeout 60 bash -c 'until curl -f -s http://localhost/up; do sleep 2; done'
    
    # Simple load test with curl
    print_status $YELLOW "📊 Testing response times..."
    local total_time=0
    local requests=10
    
    for i in $(seq 1 $requests); do
        local response_time=$(curl -w "%{time_total}" -o /dev/null -s http://localhost/up)
        total_time=$(echo "$total_time + $response_time" | bc -l)
        echo "Request $i: ${response_time}s"
    done
    
    local avg_time=$(echo "scale=3; $total_time / $requests" | bc -l)
    print_status $GREEN "📈 Average response time: ${avg_time}s"
    
    # Check if average response time is acceptable (< 1 second)
    if (( $(echo "$avg_time < 1.0" | bc -l) )); then
        print_status $GREEN "✅ Performance test passed"
    else
        print_status $YELLOW "⚠️ Performance test warning: Average response time > 1s"
    fi
    
    docker-compose down
}

# Security test
security_test() {
    print_status $BLUE "🔒 Running basic security tests..."
    
    docker-compose up -d app
    timeout 60 bash -c 'until curl -f -s http://localhost/up; do sleep 2; done'
    
    # Test for common security headers
    print_status $YELLOW "🛡️ Checking security headers..."
    local headers=$(curl -I -s http://localhost/)
    
    local security_checks=0
    local total_checks=3
    
    if echo "$headers" | grep -q "X-Frame-Options"; then
        print_status $GREEN "✅ X-Frame-Options header present"
        security_checks=$((security_checks + 1))
    else
        print_status $YELLOW "⚠️ X-Frame-Options header missing"
    fi
    
    if echo "$headers" | grep -q "X-Content-Type-Options"; then
        print_status $GREEN "✅ X-Content-Type-Options header present"
        security_checks=$((security_checks + 1))
    else
        print_status $YELLOW "⚠️ X-Content-Type-Options header missing"
    fi
    
    if echo "$headers" | grep -q "X-XSS-Protection"; then
        print_status $GREEN "✅ X-XSS-Protection header present"
        security_checks=$((security_checks + 1))
    else
        print_status $YELLOW "⚠️ X-XSS-Protection header missing"
    fi
    
    # Test for sensitive information exposure
    print_status $YELLOW "🔍 Checking for sensitive information exposure..."
    local response=$(curl -s http://localhost/)
    
    if echo "$response" | grep -qi "laravel"; then
        print_status $YELLOW "⚠️ Laravel framework detected in response"
    else
        print_status $GREEN "✅ No framework information exposed"
    fi
    
    print_status $BLUE "Security check results: $security_checks/$total_checks headers present"
    
    docker-compose down
}

# Container security scan
container_security_scan() {
    print_status $BLUE "🔐 Running container security scan..."
    
    # Check if Docker image has any known vulnerabilities (basic check)
    print_status $YELLOW "Checking base image security..."
    
    # Build the image first
    docker-compose build app
    
    # Get image ID
    local image_id=$(docker images --format "table {{.Repository}}:{{.Tag}}\t{{.ID}}" | grep "fullstack-user-data-management" | head -1 | awk '{print $2}')
    
    if [ -n "$image_id" ]; then
        print_status $GREEN "✅ Container image built successfully: $image_id"
        
        # Basic security checks
        print_status $YELLOW "Checking for non-root user..."
        local user_check=$(docker run --rm "$image_id" whoami 2>/dev/null || echo "root")
        
        if [ "$user_check" != "root" ]; then
            print_status $GREEN "✅ Container runs as non-root user: $user_check"
        else
            print_status $YELLOW "⚠️ Container runs as root user"
        fi
    else
        print_status $RED "❌ Failed to build container image"
        exit 1
    fi
}

# Cleanup function
cleanup() {
    print_status $YELLOW "🧹 Cleaning up test environment..."
    docker-compose down --volumes --remove-orphans 2>/dev/null || true
    docker system prune -f 2>/dev/null || true
}

# Trap cleanup on exit
trap cleanup EXIT

# Parse command line arguments
TEST_TYPE=${1:-all}

print_status $BLUE "🚀 Starting test suite with type: $TEST_TYPE"

case $TEST_TYPE in
    "unit"|"feature"|"integration"|"e2e"|"all")
        run_tests $TEST_TYPE
        ;;
    "health")
        health_check
        ;;
    "performance")
        performance_test
        ;;
    "security")
        security_test
        ;;
    "container-security")
        container_security_scan
        ;;
    "integration-full")
        print_status $BLUE "🔄 Running comprehensive integration tests..."
        ./docker/test-integration.sh
        ;;
    "e2e-full")
        print_status $BLUE "🌐 Running comprehensive E2E tests..."
        ./docker/test-e2e.sh
        ;;
    "full")
        print_status $BLUE "🎯 Running complete test suite..."
        run_tests "all"
        health_check
        performance_test
        security_test
        container_security_scan
        print_status $BLUE "🔄 Running comprehensive integration tests..."
        ./docker/test-integration.sh
        print_status $BLUE "🌐 Running comprehensive E2E tests..."
        ./docker/test-e2e.sh
        ;;
    *)
        print_status $RED "❌ Invalid test type: $TEST_TYPE"
        echo ""
        echo "Usage: $0 {unit|feature|integration|e2e|all|health|performance|security|container-security|integration-full|e2e-full|full}"
        echo ""
        echo "Test types:"
        echo "  unit                - Run unit tests only"
        echo "  feature             - Run feature tests only"
        echo "  integration         - Run all integration tests"
        echo "  e2e                 - Run end-to-end browser tests"
        echo "  all                 - Run all code tests"
        echo "  health              - Run health check tests"
        echo "  performance         - Run basic performance tests"
        echo "  security            - Run basic security tests"
        echo "  container-security  - Run container security scan"
        echo "  integration-full    - Run comprehensive integration tests"
        echo "  e2e-full           - Run comprehensive E2E tests"
        echo "  full               - Run complete test suite including all comprehensive tests"
        exit 1
        ;;
esac

print_status $GREEN "✅ Test suite completed successfully!"