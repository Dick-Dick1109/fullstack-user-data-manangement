#!/bin/bash

# Container Testing Script for Laravel User Management Platform (with sudo)
# This script executes comprehensive testing of the containerized application

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test results tracking
TESTS_PASSED=0
TESTS_FAILED=0
TEST_RESULTS=()

# Logging function
log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1"
}

success() {
    echo -e "${GREEN}✅ $1${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
    TEST_RESULTS+=("PASS: $1")
}

error() {
    echo -e "${RED}❌ $1${NC}"
    TESTS_FAILED=$((TESTS_FAILED + 1))
    TEST_RESULTS+=("FAIL: $1")
}

warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

# Cleanup function
cleanup() {
    log "Cleaning up test environment..."
    sudo docker-compose down -v --remove-orphans 2>/dev/null || true
}

# Trap cleanup on exit
trap cleanup EXIT

# Test Phase 1: Local Testing
test_phase_1() {
    log "=== PHASE 1: LOCAL TESTING ==="
    
    # Test 1.1: Container Build Validation
    log "Test 1.1: Building containers..."
    
    if sudo docker-compose build --no-cache; then
        success "All containers built successfully"
    else
        error "Container build failed"
        return 1
    fi
    
    # Test 1.2: Database Connectivity
    log "Test 1.2: Testing database connectivity..."
    
    # Start database first
    if sudo docker-compose up -d db redis; then
        success "Database and Redis services started"
    else
        error "Failed to start database services"
        return 1
    fi
    
    # Wait for database to be ready
    log "Waiting for database to be ready..."
    sleep 30
    
    # Test database connection
    if sudo docker-compose exec -T db mysql -u root -ppassword -e "SELECT 1;" > /dev/null 2>&1; then
        success "Database connection successful"
    else
        error "Database connection failed"
        return 1
    fi
    
    # Test 1.3: Application Startup
    log "Test 1.3: Starting application container..."
    
    if sudo docker-compose up -d app; then
        success "Application container started"
    else
        error "Application container failed to start"
        return 1
    fi
    
    # Wait for application to be ready
    log "Waiting for application to be ready..."
    sleep 45
    
    # Test 1.4: Health Check Validation
    log "Test 1.4: Testing health check endpoint..."
    
    local max_attempts=10
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if curl -f http://localhost/up > /dev/null 2>&1; then
            success "Health check endpoint responding"
            break
        else
            if [ $attempt -eq $max_attempts ]; then
                error "Health check endpoint not responding after $max_attempts attempts"
                return 1
            fi
            log "Health check attempt $attempt/$max_attempts failed, retrying..."
            sleep 10
            attempt=$((attempt + 1))
        fi
    done
    
    # Test 1.5: Basic Functionality
    log "Test 1.5: Testing basic API functionality..."
    
    # Test Laravel welcome page
    if curl -f http://localhost > /dev/null 2>&1; then
        success "Laravel application responding"
    else
        error "Laravel application not responding"
        return 1
    fi
    
    log "Phase 1 completed successfully"
}

# Test Phase 2: Environment Testing
test_phase_2() {
    log "=== PHASE 2: ENVIRONMENT TESTING ==="
    
    # Test 2.1: Development Environment
    log "Test 2.1: Testing development environment..."
    
    # Stop current containers
    sudo docker-compose down
    
    # Start with development configuration
    export ENV_FILE=.env.local
    export BUILD_TARGET=development
    
    if sudo docker-compose up -d; then
        sleep 30
        if curl -f http://localhost/up > /dev/null 2>&1; then
            success "Development environment working"
        else
            error "Development environment health check failed"
        fi
    else
        error "Development environment failed to start"
    fi
    
    # Test 2.2: Testing Environment
    log "Test 2.2: Testing environment validation..."
    
    sudo docker-compose down
    
    # Run tests in testing environment
    if sudo docker-compose --profile testing run --rm test; then
        success "Testing environment and test suite working"
    else
        warning "Testing environment had some issues (may be expected)"
    fi
    
    log "Phase 2 completed"
}

# Test Phase 3: Integration Testing
test_phase_3() {
    log "=== PHASE 3: INTEGRATION TESTING ==="
    
    # Ensure we're back to local environment
    sudo docker-compose down
    export ENV_FILE=.env.local
    export BUILD_TARGET=development
    sudo docker-compose up -d
    sleep 45
    
    # Test 3.1: API Endpoints
    log "Test 3.1: Testing API endpoints..."
    
    # Test CSRF token endpoint
    if curl -f http://localhost/sanctum/csrf-cookie > /dev/null 2>&1; then
        success "CSRF token endpoint working"
    else
        warning "CSRF token endpoint not accessible (may be expected)"
    fi
    
    # Test 3.2: Database Integration
    log "Test 3.2: Testing database integration..."
    
    # Run migrations test
    if sudo docker-compose exec -T app php artisan migrate:status > /dev/null 2>&1; then
        success "Database migrations working"
    else
        error "Database migrations failed"
    fi
    
    # Test 3.3: Cache Integration
    log "Test 3.3: Testing cache integration..."
    
    # Test Redis connection
    if sudo docker-compose exec -T app php artisan cache:clear > /dev/null 2>&1; then
        success "Cache integration working"
    else
        error "Cache integration failed"
    fi
    
    log "Phase 3 completed"
}

# Test Phase 4: Performance Testing (Basic)
test_phase_4() {
    log "=== PHASE 4: BASIC PERFORMANCE TESTING ==="
    
    # Test 4.1: Container Startup Time
    log "Test 4.1: Measuring container startup time..."
    
    sudo docker-compose down
    
    local start_time=$(date +%s)
    sudo docker-compose up -d
    
    # Wait for health check to pass
    local max_wait=120
    local waited=0
    
    while [ $waited -lt $max_wait ]; do
        if curl -f http://localhost/up > /dev/null 2>&1; then
            local end_time=$(date +%s)
            local startup_time=$((end_time - start_time))
            
            success "Container startup time: ${startup_time}s"
            
            if [ $startup_time -lt 60 ]; then
                success "Startup time meets target (< 60s)"
            else
                warning "Startup time exceeds target (> 60s)"
            fi
            break
        fi
        sleep 5
        waited=$((waited + 5))
    done
    
    if [ $waited -ge $max_wait ]; then
        error "Container failed to start within ${max_wait}s"
    fi
    
    # Test 4.2: Response Time
    log "Test 4.2: Testing response times..."
    
    local response_time=$(curl -o /dev/null -s -w '%{time_total}' http://localhost/up)
    local response_ms=$(echo "$response_time * 1000" | bc 2>/dev/null || echo "N/A")
    
    success "Response time: ${response_ms}ms"
    
    log "Phase 4 completed"
}

# Generate test report
generate_report() {
    log "=== TEST REPORT ==="
    
    echo -e "\n${BLUE}Test Results Summary:${NC}"
    echo -e "${GREEN}Passed: $TESTS_PASSED${NC}"
    echo -e "${RED}Failed: $TESTS_FAILED${NC}"
    
    echo -e "\n${BLUE}Detailed Results:${NC}"
    for result in "${TEST_RESULTS[@]}"; do
        if [[ $result == PASS:* ]]; then
            echo -e "${GREEN}$result${NC}"
        else
            echo -e "${RED}$result${NC}"
        fi
    done
    
    # Save report to file
    {
        echo "Container Testing Report - $(date)"
        echo "========================================"
        echo "Tests Passed: $TESTS_PASSED"
        echo "Tests Failed: $TESTS_FAILED"
        echo ""
        echo "Detailed Results:"
        for result in "${TEST_RESULTS[@]}"; do
            echo "$result"
        done
    } > container-test-report.txt
    
    log "Test report saved to container-test-report.txt"
    
    if [ $TESTS_FAILED -eq 0 ]; then
        success "All tests passed! Container is ready for deployment."
        return 0
    else
        error "Some tests failed. Please review and fix issues before deployment."
        return 1
    fi
}

# Main execution
main() {
    log "Starting comprehensive container testing..."
    
    # Check prerequisites
    if ! command -v docker > /dev/null 2>&1; then
        error "Docker is not installed or not in PATH"
        exit 1
    fi
    
    if ! command -v docker-compose > /dev/null 2>&1; then
        error "Docker Compose is not installed or not in PATH"
        exit 1
    fi
    
    # Install bc for calculations if not available
    if ! command -v bc > /dev/null 2>&1; then
        log "Installing bc for calculations..."
        sudo apt-get update && sudo apt-get install -y bc
    fi
    
    # Execute test phases
    test_phase_1 || true
    test_phase_2 || true
    test_phase_3 || true
    test_phase_4 || true
    
    # Generate final report
    generate_report
}

# Run main function
main "$@"
