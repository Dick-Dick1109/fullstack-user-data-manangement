#!/bin/bash
set -e

echo "🌐 Starting End-to-End (E2E) Testing Suite..."

# Configuration
E2E_ENV_FILE=".env.e2e"
DOCKER_COMPOSE_E2E="docker-compose.e2e.yml"

# Create E2E environment file
create_e2e_env() {
    cat > $E2E_ENV_FILE << EOF
APP_NAME="User Management Platform E2E"
APP_ENV=testing
APP_KEY=base64:$(openssl rand -base64 32)
APP_DEBUG=true
APP_URL=http://localhost:8080

LOG_CHANNEL=single
LOG_LEVEL=debug

# E2E database
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=user_management_e2e
DB_USERNAME=root
DB_PASSWORD=password

# E2E cache and session
CACHE_STORE=redis
SESSION_DRIVER=redis
QUEUE_CONNECTION=redis

REDIS_HOST=127.0.0.1
REDIS_PORT=6379

# E2E mail
MAIL_MAILER=log

# E2E flags
RUN_MIGRATIONS=true
RUN_SEEDERS=true
BUILD_TARGET=testing
EOF
}

# Create E2E docker-compose file
create_e2e_compose() {
    cat > $DOCKER_COMPOSE_E2E << EOF
version: '3.8'

services:
  e2e-app:
    build:
      context: .
      target: testing
    container_name: user-management-e2e-app
    network_mode: host
    volumes:
      - .:/var/www/html
      - ./storage:/var/www/html/storage
      - ./bootstrap/cache:/var/www/html/bootstrap/cache
    env_file:
      - $E2E_ENV_FILE
    environment:
      - DISPLAY=:99
      - CHROME_BIN=/usr/bin/chromium-browser
      - CHROME_PATH=/usr/lib/chromium/
    depends_on:
      e2e-db:
        condition: service_healthy
      e2e-redis:
        condition: service_healthy
    ports:
      - "8080:80"
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost/up"]
      interval: 10s
      timeout: 5s
      retries: 3

  e2e-db:
    image: mysql:8.0
    container_name: user-management-e2e-db
    network_mode: host
    environment:
      MYSQL_ROOT_PASSWORD: password
      MYSQL_DATABASE: user_management_e2e
      MYSQL_USER: laravel
      MYSQL_PASSWORD: password
    ports:
      - "3306:3306"
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost", "-u", "root", "-ppassword"]
      interval: 10s
      timeout: 5s
      retries: 5

  e2e-redis:
    image: redis:7-alpine
    container_name: user-management-e2e-redis
    network_mode: host
    ports:
      - "6379:6379"
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 5s
      retries: 3

  e2e-chrome:
    image: selenium/standalone-chrome:latest
    container_name: user-management-e2e-chrome
    network_mode: host
    ports:
      - "4444:4444"
    environment:
      - SE_SCREEN_WIDTH=1920
      - SE_SCREEN_HEIGHT=1080
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:4444/wd/hub/status"]
      interval: 10s
      timeout: 5s
      retries: 3
EOF
}

# Run user registration E2E test
run_user_registration_test() {
    echo "👤 Testing user registration flow..."
    
    docker-compose -f $DOCKER_COMPOSE_E2E exec -T e2e-app php artisan dusk:make UserRegistrationTest || true
    
    # Create a basic registration test
    cat > tests/Browser/UserRegistrationTest.php << 'EOF'
<?php

namespace Tests\Browser;

use Illuminate\Foundation\Testing\DatabaseMigrations;
use Laravel\Dusk\Browser;
use Tests\DuskTestCase;

class UserRegistrationTest extends DuskTestCase
{
    use DatabaseMigrations;

    public function testUserCanRegister()
    {
        $this->browse(function (Browser $browser) {
            $browser->visit('/register')
                    ->assertSee('Register')
                    ->type('name', 'Test User')
                    ->type('email', 'test@example.com')
                    ->type('password', 'password123')
                    ->type('password_confirmation', 'password123')
                    ->press('Register')
                    ->assertPathIs('/dashboard')
                    ->assertSee('Dashboard');
        });
    }

    public function testUserCanLogin()
    {
        $this->browse(function (Browser $browser) {
            // First register a user
            $browser->visit('/register')
                    ->type('name', 'Login Test User')
                    ->type('email', 'login@example.com')
                    ->type('password', 'password123')
                    ->type('password_confirmation', 'password123')
                    ->press('Register');

            // Logout
            $browser->clickLink('Logout');

            // Now test login
            $browser->visit('/login')
                    ->assertSee('Login')
                    ->type('email', 'login@example.com')
                    ->type('password', 'password123')
                    ->press('Login')
                    ->assertPathIs('/dashboard')
                    ->assertSee('Dashboard');
        });
    }
}
EOF

    # Run the registration test
    docker-compose -f $DOCKER_COMPOSE_E2E exec -T e2e-app php artisan dusk tests/Browser/UserRegistrationTest.php
    echo "✅ User registration E2E test passed"
}

# Run API E2E tests
run_api_e2e_tests() {
    echo "🔌 Testing API endpoints E2E..."
    
    # Test health endpoint
    HEALTH_RESPONSE=$(curl -s -w "%{http_code}" http://localhost:8080/up)
    if [[ "$HEALTH_RESPONSE" == *"200" ]]; then
        echo "✅ Health endpoint E2E test passed"
    else
        echo "❌ Health endpoint E2E test failed"
        return 1
    fi
    
    # Test main page
    MAIN_RESPONSE=$(curl -s -w "%{http_code}" http://localhost:8080/)
    if [[ "$MAIN_RESPONSE" == *"200" ]]; then
        echo "✅ Main page E2E test passed"
    else
        echo "❌ Main page E2E test failed"
        return 1
    fi
}

# Run performance E2E tests
run_performance_e2e_tests() {
    echo "⚡ Running performance E2E tests..."
    
    # Load test with multiple concurrent requests
    echo "🔄 Running concurrent request test..."
    for i in {1..10}; do
        curl -s http://localhost:8080/up > /dev/null &
    done
    wait
    
    # Measure response times under load
    echo "📊 Measuring response times under load..."
    for i in {1..5}; do
        RESPONSE_TIME=$(curl -w "%{time_total}" -s -o /dev/null http://localhost:8080/up)
        echo "⏱️ Response time under load $i: ${RESPONSE_TIME}s"
    done
    
    echo "✅ Performance E2E tests completed"
}

# Cleanup function
cleanup() {
    echo "🧹 Cleaning up E2E test environment..."
    docker-compose -f $DOCKER_COMPOSE_E2E down --remove-orphans --volumes
    rm -f $E2E_ENV_FILE $DOCKER_COMPOSE_E2E
    rm -f tests/Browser/UserRegistrationTest.php
}

# Trap cleanup on exit
trap cleanup EXIT

# Main execution
main() {
    echo "🚀 Starting E2E test suite..."
    
    create_e2e_env
    create_e2e_compose
    
    # Build and start services
    docker-compose -f $DOCKER_COMPOSE_E2E build --no-cache e2e-app
    docker-compose -f $DOCKER_COMPOSE_E2E up -d
    
    # Wait for all services to be ready
    echo "⏳ Waiting for services to be ready..."
    timeout 120 bash -c "until docker-compose -f $DOCKER_COMPOSE_E2E exec -T e2e-app curl -f http://localhost/up > /dev/null 2>&1; do sleep 2; done"
    
    # Run E2E test suites
    run_api_e2e_tests
    run_performance_e2e_tests
    
    # Run browser tests if Dusk is available
    if docker-compose -f $DOCKER_COMPOSE_E2E exec -T e2e-app php artisan list | grep -q dusk; then
        run_user_registration_test
    else
        echo "⚠️ Laravel Dusk not available, skipping browser tests"
    fi
    
    echo "✅ All E2E tests passed successfully!"
}

# Parse command line arguments
case "${1:-all}" in
    "api")
        create_e2e_env && create_e2e_compose
        docker-compose -f $DOCKER_COMPOSE_E2E up -d e2e-app e2e-db e2e-redis
        timeout 60 bash -c "until docker-compose -f $DOCKER_COMPOSE_E2E exec -T e2e-app curl -f http://localhost/up > /dev/null 2>&1; do sleep 2; done"
        run_api_e2e_tests
        ;;
    "performance")
        create_e2e_env && create_e2e_compose
        docker-compose -f $DOCKER_COMPOSE_E2E up -d e2e-app e2e-db e2e-redis
        timeout 60 bash -c "until docker-compose -f $DOCKER_COMPOSE_E2E exec -T e2e-app curl -f http://localhost/up > /dev/null 2>&1; do sleep 2; done"
        run_performance_e2e_tests
        ;;
    "browser")
        create_e2e_env && create_e2e_compose
        docker-compose -f $DOCKER_COMPOSE_E2E up -d
        timeout 120 bash -c "until docker-compose -f $DOCKER_COMPOSE_E2E exec -T e2e-app curl -f http://localhost/up > /dev/null 2>&1; do sleep 2; done"
        run_user_registration_test
        ;;
    "all")
        main
        ;;
    *)
        echo "Usage: $0 {api|performance|browser|all}"
        exit 1
        ;;
esac