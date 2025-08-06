#!/bin/bash

# Performance Testing Script for Containerized Laravel Application
# This script performs detailed performance analysis of the container

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
CONTAINER_NAME="user-management-app"
TEST_URL="http://localhost"
HEALTH_URL="http://localhost/up"
CONCURRENT_USERS=50
TOTAL_REQUESTS=1000
TEST_DURATION=60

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

# Check if container is running
check_container() {
    if ! docker ps | grep -q $CONTAINER_NAME; then
        error "Container $CONTAINER_NAME is not running"
        exit 1
    fi
    success "Container $CONTAINER_NAME is running"
}

# Test container startup time
test_startup_time() {
    log "=== TESTING CONTAINER STARTUP TIME ==="
    
    log "Stopping container..."
    docker-compose down > /dev/null 2>&1
    
    log "Starting container and measuring startup time..."
    local start_time=$(date +%s.%N)
    
    docker-compose up -d > /dev/null 2>&1
    
    # Wait for health check to pass
    local max_wait=120
    local check_interval=2
    local waited=0
    
    while [ $waited -lt $max_wait ]; do
        if curl -f $HEALTH_URL > /dev/null 2>&1; then
            local end_time=$(date +%s.%N)
            local startup_time=$(echo "$end_time - $start_time" | bc)
            local startup_time_ms=$(echo "$startup_time * 1000" | bc | cut -d. -f1)
            
            success "Container startup time: ${startup_time}s (${startup_time_ms}ms)"
            
            if (( $(echo "$startup_time < 60" | bc -l) )); then
                success "Startup time meets target (< 60s)"
            else
                warning "Startup time exceeds target (> 60s)"
            fi
            
            return 0
        fi
        
        sleep $check_interval
        waited=$((waited + check_interval))
    done
    
    error "Container failed to start within ${max_wait}s"
    return 1
}

# Test memory usage
test_memory_usage() {
    log "=== TESTING MEMORY USAGE ==="
    
    # Get memory stats
    local memory_stats=$(docker stats --no-stream --format "{{.MemUsage}}" $CONTAINER_NAME)
    local memory_used=$(echo $memory_stats | cut -d'/' -f1 | sed 's/MiB//' | sed 's/ //g')
    local memory_limit=$(echo $memory_stats | cut -d'/' -f2 | sed 's/MiB//' | sed 's/ //g')
    
    success "Memory usage: ${memory_used}MiB / ${memory_limit}MiB"
    
    # Check if memory usage is reasonable
    if (( $(echo "$memory_used < 512" | bc -l) )); then
        success "Memory usage is within acceptable limits (< 512MiB)"
    else
        warning "Memory usage is high (> 512MiB)"
    fi
    
    # Calculate memory percentage
    local memory_percent=$(echo "scale=2; $memory_used / $memory_limit * 100" | bc)
    success "Memory utilization: ${memory_percent}%"
}

# Test CPU usage
test_cpu_usage() {
    log "=== TESTING CPU USAGE ==="
    
    # Monitor CPU usage for 30 seconds
    log "Monitoring CPU usage for 30 seconds..."
    
    local cpu_samples=()
    for i in {1..6}; do
        local cpu_usage=$(docker stats --no-stream --format "{{.CPUPerc}}" $CONTAINER_NAME | sed 's/%//')
        cpu_samples+=($cpu_usage)
        sleep 5
    done
    
    # Calculate average CPU usage
    local total_cpu=0
    for cpu in "${cpu_samples[@]}"; do
        total_cpu=$(echo "$total_cpu + $cpu" | bc)
    done
    local avg_cpu=$(echo "scale=2; $total_cpu / ${#cpu_samples[@]}" | bc)
    
    success "Average CPU usage: ${avg_cpu}%"
    
    if (( $(echo "$avg_cpu < 50" | bc -l) )); then
        success "CPU usage is within acceptable limits (< 50%)"
    else
        warning "CPU usage is high (> 50%)"
    fi
}

# Test response times
test_response_times() {
    log "=== TESTING RESPONSE TIMES ==="
    
    # Test health check endpoint
    log "Testing health check endpoint response time..."
    local health_response_time=$(curl -o /dev/null -s -w '%{time_total}' $HEALTH_URL)
    local health_response_ms=$(echo "$health_response_time * 1000" | bc | cut -d. -f1)
    
    success "Health check response time: ${health_response_ms}ms"
    
    if (( $(echo "$health_response_time < 0.2" | bc -l) )); then
        success "Health check response time meets target (< 200ms)"
    else
        warning "Health check response time exceeds target (> 200ms)"
    fi
    
    # Test main application endpoint
    log "Testing main application endpoint response time..."
    local app_response_time=$(curl -o /dev/null -s -w '%{time_total}' $TEST_URL)
    local app_response_ms=$(echo "$app_response_time * 1000" | bc | cut -d. -f1)
    
    success "Application response time: ${app_response_ms}ms"
    
    if (( $(echo "$app_response_time < 0.5" | bc -l) )); then
        success "Application response time meets target (< 500ms)"
    else
        warning "Application response time exceeds target (> 500ms)"
    fi
}

# Test database performance
test_database_performance() {
    log "=== TESTING DATABASE PERFORMANCE ==="
    
    # Test database connection time
    log "Testing database connection time..."
    local db_start_time=$(date +%s.%N)
    
    docker-compose exec -T app php artisan tinker --execute="DB::connection()->getPdo();" > /dev/null 2>&1
    
    local db_end_time=$(date +%s.%N)
    local db_connection_time=$(echo "$db_end_time - $db_start_time" | bc)
    local db_connection_ms=$(echo "$db_connection_time * 1000" | bc | cut -d. -f1)
    
    success "Database connection time: ${db_connection_ms}ms"
    
    if (( $(echo "$db_connection_time < 0.1" | bc -l) )); then
        success "Database connection time meets target (< 100ms)"
    else
        warning "Database connection time exceeds target (> 100ms)"
    fi
    
    # Test simple query performance
    log "Testing simple query performance..."
    local query_start_time=$(date +%s.%N)
    
    docker-compose exec -T app php artisan tinker --execute="DB::select('SELECT 1');" > /dev/null 2>&1
    
    local query_end_time=$(date +%s.%N)
    local query_time=$(echo "$query_end_time - $query_start_time" | bc)
    local query_ms=$(echo "$query_time * 1000" | bc | cut -d. -f1)
    
    success "Simple query time: ${query_ms}ms"
}

# Test cache performance
test_cache_performance() {
    log "=== TESTING CACHE PERFORMANCE ==="
    
    # Test cache write performance
    log "Testing cache write performance..."
    local cache_write_start=$(date +%s.%N)
    
    docker-compose exec -T app php artisan tinker --execute="cache()->put('perf_test', 'test_value', 60);" > /dev/null 2>&1
    
    local cache_write_end=$(date +%s.%N)
    local cache_write_time=$(echo "$cache_write_end - $cache_write_start" | bc)
    local cache_write_ms=$(echo "$cache_write_time * 1000" | bc | cut -d. -f1)
    
    success "Cache write time: ${cache_write_ms}ms"
    
    # Test cache read performance
    log "Testing cache read performance..."
    local cache_read_start=$(date +%s.%N)
    
    docker-compose exec -T app php artisan tinker --execute="cache()->get('perf_test');" > /dev/null 2>&1
    
    local cache_read_end=$(date +%s.%N)
    local cache_read_time=$(echo "$cache_read_end - $cache_read_start" | bc)
    local cache_read_ms=$(echo "$cache_read_time * 1000" | bc | cut -d. -f1)
    
    success "Cache read time: ${cache_read_ms}ms"
    
    # Cleanup
    docker-compose exec -T app php artisan tinker --execute="cache()->forget('perf_test');" > /dev/null 2>&1
}

# Load testing with Apache Bench
test_load_performance() {
    log "=== TESTING LOAD PERFORMANCE ==="
    
    if ! command -v ab > /dev/null 2>&1; then
        warning "Apache Bench (ab) not available, installing..."
        sudo apt-get update && sudo apt-get install -y apache2-utils
    fi
    
    log "Running load test with $CONCURRENT_USERS concurrent users and $TOTAL_REQUESTS total requests..."
    
    # Run load test on health endpoint (most reliable)
    local ab_output=$(ab -n $TOTAL_REQUESTS -c $CONCURRENT_USERS -q $HEALTH_URL 2>/dev/null)
    
    # Parse results
    local requests_per_second=$(echo "$ab_output" | grep "Requests per second" | awk '{print $4}')
    local time_per_request=$(echo "$ab_output" | grep "Time per request" | head -1 | awk '{print $4}')
    local failed_requests=$(echo "$ab_output" | grep "Failed requests" | awk '{print $3}')
    local total_time=$(echo "$ab_output" | grep "Time taken for tests" | awk '{print $5}')
    
    success "Load test completed in ${total_time}s"
    success "Requests per second: $requests_per_second"
    success "Time per request: ${time_per_request}ms"
    success "Failed requests: $failed_requests"
    
    # Check if performance meets targets
    if (( $(echo "$requests_per_second > 100" | bc -l) )); then
        success "Requests per second meets target (> 100 RPS)"
    else
        warning "Requests per second below target (< 100 RPS)"
    fi
    
    if [ "$failed_requests" = "0" ]; then
        success "No failed requests during load test"
    else
        warning "Some requests failed during load test"
    fi
}

# Test concurrent connections
test_concurrent_connections() {
    log "=== TESTING CONCURRENT CONNECTIONS ==="
    
    log "Testing concurrent connections with curl..."
    
    # Create multiple background curl processes
    local pids=()
    local start_time=$(date +%s.%N)
    
    for i in $(seq 1 20); do
        curl -s $HEALTH_URL > /dev/null &
        pids+=($!)
    done
    
    # Wait for all processes to complete
    for pid in "${pids[@]}"; do
        wait $pid
    done
    
    local end_time=$(date +%s.%N)
    local total_time=$(echo "$end_time - $start_time" | bc)
    local total_time_ms=$(echo "$total_time * 1000" | bc | cut -d. -f1)
    
    success "20 concurrent requests completed in ${total_time_ms}ms"
    
    if (( $(echo "$total_time < 5" | bc -l) )); then
        success "Concurrent connection handling meets target (< 5s for 20 requests)"
    else
        warning "Concurrent connection handling exceeds target (> 5s for 20 requests)"
    fi
}

# Test disk I/O performance
test_disk_performance() {
    log "=== TESTING DISK I/O PERFORMANCE ==="
    
    # Test log write performance
    log "Testing log write performance..."
    local log_start_time=$(date +%s.%N)
    
    docker-compose exec -T app php artisan tinker --execute="Log::info('Performance test log entry');" > /dev/null 2>&1
    
    local log_end_time=$(date +%s.%N)
    local log_time=$(echo "$log_end_time - $log_start_time" | bc)
    local log_ms=$(echo "$log_time * 1000" | bc | cut -d. -f1)
    
    success "Log write time: ${log_ms}ms"
    
    # Test file system operations
    log "Testing file system operations..."
    local fs_start_time=$(date +%s.%N)
    
    docker-compose exec -T app sh -c "echo 'test' > /tmp/perf_test.txt && cat /tmp/perf_test.txt > /dev/null && rm /tmp/perf_test.txt" > /dev/null 2>&1
    
    local fs_end_time=$(date +%s.%N)
    local fs_time=$(echo "$fs_end_time - $fs_start_time" | bc)
    local fs_ms=$(echo "$fs_time * 1000" | bc | cut -d. -f1)
    
    success "File system operations time: ${fs_ms}ms"
}

# Generate performance report
generate_performance_report() {
    log "=== GENERATING PERFORMANCE REPORT ==="
    
    local report_file="performance-test-report.txt"
    
    {
        echo "Container Performance Test Report - $(date)"
        echo "=================================================="
        echo ""
        echo "Test Configuration:"
        echo "- Container: $CONTAINER_NAME"
        echo "- Test URL: $TEST_URL"
        echo "- Concurrent Users: $CONCURRENT_USERS"
        echo "- Total Requests: $TOTAL_REQUESTS"
        echo ""
        echo "Performance Metrics:"
        echo "- Container startup time: Measured"
        echo "- Memory usage: Monitored"
        echo "- CPU usage: Monitored"
        echo "- Response times: Measured"
        echo "- Database performance: Tested"
        echo "- Cache performance: Tested"
        echo "- Load performance: Tested"
        echo "- Concurrent connections: Tested"
        echo "- Disk I/O performance: Tested"
        echo ""
        echo "Recommendations:"
        echo "- Monitor memory usage in production"
        echo "- Consider implementing connection pooling for high load"
        echo "- Optimize database queries for better performance"
        echo "- Use Redis for caching in production"
        echo "- Implement proper logging rotation"
        echo ""
        echo "Report generated at: $(date)"
    } > $report_file
    
    success "Performance report saved to $report_file"
}

# Main execution
main() {
    log "Starting comprehensive performance testing..."
    
    # Check prerequisites
    if ! command -v docker > /dev/null 2>&1; then
        error "Docker is not installed or not in PATH"
        exit 1
    fi
    
    if ! command -v bc > /dev/null 2>&1; then
        log "Installing bc for calculations..."
        sudo apt-get update && sudo apt-get install -y bc
    fi
    
    # Check if container is running
    check_container
    
    # Run performance tests
    test_startup_time
    test_memory_usage
    test_cpu_usage
    test_response_times
    test_database_performance
    test_cache_performance
    test_load_performance
    test_concurrent_connections
    test_disk_performance
    
    # Generate report
    generate_performance_report
    
    success "Performance testing completed successfully!"
}

# Run main function
main "$@"
