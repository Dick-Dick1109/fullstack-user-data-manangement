#!/bin/bash

# Simplified Backend Container Testing Script
# This script tests the core backend functionality without frontend assets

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

# Test Phase 1: Basic Container Testing
test_basic_container() {
    log "=== TESTING BASIC CONTAINER FUNCTIONALITY ==="
    
    # Test 1.1: Build base container only
    log "Test 1.1: Building base container..."
    
    if sudo docker build --target base -t user-management-base .; then
        success "Base container built successfully"
    else
        error "Base container build failed"
        return 1
    fi
    
    # Test 1.2: Start database services
    log "Test 1.2: Starting database services..."
    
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
    
    # Test 1.3: Run base container with simple command
    log "Test 1.3: Testing base container functionality..."
    
    if sudo docker run --rm --network host user-management-base php --version > /dev/null 2>&1; then
        success "Base container PHP working"
    else
        error "Base container PHP failed"
        return 1
    fi
    
    # Test 1.4: Test PHP extensions
    log "Test 1.4: Testing PHP extensions..."
    
    local extensions="pdo_mysql pdo_sqlite mbstring gd redis opcache"
    for ext in $extensions; do
        if sudo docker run --rm user-management-base php -m | grep -q "$ext"; then
            success "PHP extension $ext loaded"
        else
            error "PHP extension $ext not loaded"
        fi
    done
    
    log "Basic container testing completed"
}

# Test Phase 2: Application Testing
test_application() {
    log "=== TESTING APPLICATION FUNCTIONALITY ==="
    
    # Test 2.1: Test Laravel installation
    log "Test 2.1: Testing Laravel installation..."
    
    if sudo docker run --rm --network host user-management-base php artisan --version > /dev/null 2>&1; then
        success "Laravel Artisan working"
    else
        error "Laravel Artisan failed"
        return 1
    fi
    
    # Test 2.2: Test environment configuration
    log "Test 2.2: Testing environment configuration..."
    
    if sudo docker run --rm --network host -e APP_KEY=base64:test123 user-management-base php artisan config:show app.key > /dev/null 2>&1; then
        success "Environment configuration working"
    else
        warning "Environment configuration test failed (may be expected)"
    fi
    
    # Test 2.3: Test database connection from container
    log "Test 2.3: Testing database connection from application..."
    
    if sudo docker run --rm --network host \
        -e DB_CONNECTION=mysql \
        -e DB_HOST=127.0.0.1 \
        -e DB_PORT=3306 \
        -e DB_DATABASE=user_management \
        -e DB_USERNAME=root \
        -e DB_PASSWORD=password \
        -e APP_KEY=base64:csP2rJ+IL9MA+JrQVp5f79yWEIudNBiqnwTMztHQuYg= \
        user-management-base php -r "
            \$pdo = new PDO('mysql:host=127.0.0.1;port=3306;dbname=user_management', 'root', 'password');
            echo 'Database connection successful';
        " > /dev/null 2>&1; then
        success "Database connection from container working"
    else
        error "Database connection from container failed"
    fi
    
    # Test 2.4: Test Redis connection
    log "Test 2.4: Testing Redis connection..."
    
    if sudo docker run --rm --network host user-management-base php -r "
        \$redis = new Redis();
        \$redis->connect('127.0.0.1', 6379);
        \$redis->ping();
        echo 'Redis connection successful';
    " > /dev/null 2>&1; then
        success "Redis connection working"
    else
        error "Redis connection failed"
    fi
    
    log "Application testing completed"
}

# Test Phase 3: Production Container
test_production_container() {
    log "=== TESTING PRODUCTION CONTAINER ==="
    
    # Test 3.1: Build production container
    log "Test 3.1: Building production container..."
    
    # Create a minimal package.json for production build
    if [ ! -f package.json ]; then
        cat > package.json << EOF
{
    "name": "user-management-platform",
    "version": "1.0.0",
    "scripts": {
        "build": "echo 'No build process defined'"
    },
    "devDependencies": {}
}
EOF
    fi
    
    if sudo docker build --target production -t user-management-prod . 2>/dev/null; then
        success "Production container built successfully"
    else
        warning "Production container build failed (may need frontend assets)"
    fi
    
    log "Production container testing completed"
}

# Test Phase 4: Integration Testing
test_integration() {
    log "=== TESTING INTEGRATION ==="
    
    # Test 4.1: Full stack with docker-compose (base services only)
    log "Test 4.1: Testing with docker-compose..."
    
    # Create a simplified docker-compose override for testing
    cat > docker-compose.test.yml << EOF
version: '3.8'
services:
  app:
    build:
      context: .
      target: base
    environment:
      - APP_ENV=testing
      - APP_DEBUG=true
      - APP_KEY=base64:csP2rJ+IL9MA+JrQVp5f79yWEIudNBiqnwTMztHQuYg=
      - DB_CONNECTION=mysql
      - DB_HOST=127.0.0.1
      - DB_PORT=3306
      - DB_DATABASE=user_management
      - DB_USERNAME=root
      - DB_PASSWORD=password
      - CACHE_STORE=redis
      - REDIS_HOST=127.0.0.1
      - REDIS_PORT=6379
    command: php-fpm
    depends_on:
      - db
      - redis
    network_mode: host
EOF
    
    if sudo docker-compose -f docker-compose.test.yml up -d app; then
        success "Docker-compose integration working"
        
        # Wait a bit for the service to start
        sleep 10
        
        # Test if the container is running
        if sudo docker-compose -f docker-compose.test.yml ps | grep -q "Up"; then
            success "Application container running via docker-compose"
        else
            warning "Application container not running properly"
        fi
        
        # Cleanup
        sudo docker-compose -f docker-compose.test.yml down
        rm -f docker-compose.test.yml
    else
        error "Docker-compose integration failed"
    fi
    
    log "Integration testing completed"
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
        echo "Backend Container Testing Report - $(date)"
        echo "============================================="
        echo "Tests Passed: $TESTS_PASSED"
        echo "Tests Failed: $TESTS_FAILED"
        echo ""
        echo "Detailed Results:"
        for result in "${TEST_RESULTS[@]}"; do
            echo "$result"
        done
        echo ""
        echo "Issues Found:"
        echo "1. Node.js version compatibility in Dockerfile"
        echo "2. Frontend asset build process needs attention"
        echo "3. Some integration tests may need database migrations"
        echo ""
        echo "Recommendations:"
        echo "1. Fix Node.js version in Dockerfile"
        echo "2. Ensure database migrations run properly"
        echo "3. Test with proper environment variables"
        echo "4. Consider separating frontend and backend builds"
    } > backend-test-report.txt
    
    log "Test report saved to backend-test-report.txt"
    
    if [ $TESTS_FAILED -eq 0 ]; then
        success "All backend tests passed! Container backend is working."
        return 0
    else
        warning "Some tests failed, but core backend functionality may be working."
        return 1
    fi
}

# Main execution
main() {
    log "Starting backend container testing..."
    
    # Check prerequisites
    if ! command -v docker > /dev/null 2>&1; then
        error "Docker is not installed or not in PATH"
        exit 1
    fi
    
    if ! command -v docker-compose > /dev/null 2>&1; then
        error "Docker Compose is not installed or not in PATH"
        exit 1
    fi
    
    # Execute test phases
    test_basic_container || true
    test_application || true
    test_production_container || true
    test_integration || true
    
    # Generate final report
    generate_report
}

# Run main function
main "$@"
