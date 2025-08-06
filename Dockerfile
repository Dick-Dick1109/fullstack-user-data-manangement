# Multi-stage build for optimized production image
FROM php:8.2-fpm-alpine AS base

# Install system dependencies and AWS CLI
RUN apk add --no-cache \
    git \
    curl \
    libpng-dev \
    libjpeg-turbo-dev \
    freetype-dev \
    oniguruma-dev \
    libxml2-dev \
    zip \
    unzip \
    sqlite \
    sqlite-dev \
    nginx \
    supervisor \
    aws-cli \
    ca-certificates \
    bash \
    jq \
    mysql-client \
    redis \
    linux-headers \
    && rm -rf /var/cache/apk/*

# Install PHP extensions with optimizations
RUN docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j$(nproc) \
        pdo_mysql \
        pdo_sqlite \
        mbstring \
        exif \
        pcntl \
        bcmath \
        gd \
        opcache

# Install Redis PHP extension
RUN apk add --no-cache --virtual .build-deps $PHPIZE_DEPS \
    && pecl install redis \
    && docker-php-ext-enable redis \
    && apk del .build-deps

# Configure PHP for production
RUN { \
        echo 'opcache.enable=1'; \
        echo 'opcache.memory_consumption=128'; \
        echo 'opcache.interned_strings_buffer=8'; \
        echo 'opcache.max_accelerated_files=4000'; \
        echo 'opcache.revalidate_freq=2'; \
        echo 'opcache.fast_shutdown=1'; \
        echo 'opcache.enable_cli=1'; \
        echo 'opcache.validate_timestamps=0'; \
    } > /usr/local/etc/php/conf.d/opcache.ini

# Install Composer with specific version for reproducibility
COPY --from=composer:2.7 /usr/bin/composer /usr/bin/composer

# Create app directory and set permissions
WORKDIR /var/www/html
RUN chown -R www-data:www-data /var/www/html

# Copy composer files first for better layer caching
COPY --chown=www-data:www-data composer.json composer.lock ./

# Install PHP dependencies (base dependencies only)
RUN composer install --no-dev --optimize-autoloader --no-scripts --no-interaction --prefer-dist

# Copy application code
COPY --chown=www-data:www-data . .

# Set proper permissions and create required directories
RUN mkdir -p storage/logs storage/framework/{cache,sessions,views} bootstrap/cache \
    && mkdir -p /var/log/supervisor \
    && chmod -R 755 storage bootstrap/cache /var/log/supervisor \
    && chown -R www-data:www-data storage bootstrap/cache

# Copy configuration files
COPY docker/nginx.conf /etc/nginx/nginx.conf
COPY docker/supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY docker/php-fpm.conf /usr/local/etc/php-fpm.d/www.conf

# Create entrypoint script for environment-specific setup
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Expose port
EXPOSE 80

# Health check with configurable endpoint and improved reliability
HEALTHCHECK --interval=30s --timeout=10s --start-period=45s --retries=3 \
    CMD curl -f http://localhost${HEALTH_CHECK_PATH:-/up} || exit 1

# Configure AWS CLI for IAM roles (both EC2 and ECS Fargate)
RUN mkdir -p /root/.aws /home/www-data/.aws \
    && echo '[default]' > /root/.aws/config \
    && echo 'region = ${AWS_DEFAULT_REGION:-us-east-1}' >> /root/.aws/config \
    && echo 'credential_source = Ec2InstanceMetadata' >> /root/.aws/config \
    && cp /root/.aws/config /home/www-data/.aws/config \
    && chown -R www-data:www-data /home/www-data/.aws

# Use entrypoint for environment-specific initialization
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf"]

# Development stage
FROM base AS development

# Install development dependencies
RUN composer install --optimize-autoloader --no-interaction

# Install Node.js for asset compilation (use available version)
RUN apk add --no-cache nodejs npm

# Copy package files
COPY --chown=www-data:www-data package.json package-lock.json ./

# Install Node dependencies (including dev dependencies for build)
RUN npm ci --include=dev

# Copy assets and build
COPY --chown=www-data:www-data resources/ resources/
COPY --chown=www-data:www-data vite.config.js tailwind.config.js postcss.config.js ./

# Build assets for development
RUN npm run build

# Enable opcache validation for development
RUN echo 'opcache.validate_timestamps=1' >> /usr/local/etc/php/conf.d/opcache.ini

# Override health check for development (more frequent checks)
HEALTHCHECK --interval=10s --timeout=5s --start-period=15s --retries=2 \
    CMD curl -f http://localhost${HEALTH_CHECK_PATH:-/up} || exit 1

# Development environment variables
ENV APP_ENV=local
ENV APP_DEBUG=true

# Testing stage
FROM development AS testing

# Install testing dependencies and browser automation tools
RUN apk add --no-cache \
    chromium \
    chromium-chromedriver \
    xvfb \
    dbus \
    ttf-freefont \
    && rm -rf /var/cache/apk/*

# Set Chrome/Chromium paths for Dusk and browser testing
ENV CHROME_BIN=/usr/bin/chromium-browser
ENV CHROME_PATH=/usr/lib/chromium/
ENV DISPLAY=:99
ENV DUSK_DRIVER_URL=http://localhost:9515

# Install all composer dependencies including dev
RUN composer install --optimize-autoloader --no-interaction

# Add Laravel Dusk for browser testing
RUN composer require --dev laravel/dusk --no-interaction

# Create test database and set permissions
RUN touch database/database.sqlite \
    && chmod 664 database/database.sqlite \
    && chown www-data:www-data database/database.sqlite

# Create test-specific directories
RUN mkdir -p tests/Browser/screenshots tests/Browser/console \
    && chown -R www-data:www-data tests/

# Set testing environment variables
ENV APP_ENV=testing
ENV APP_DEBUG=true
ENV DB_CONNECTION=sqlite
ENV DB_DATABASE=/var/www/html/database/database.sqlite
ENV CACHE_STORE=array
ENV SESSION_DRIVER=array
ENV QUEUE_CONNECTION=sync
ENV MAIL_MAILER=array

# Disable opcache for testing to ensure fresh code execution
RUN echo 'opcache.enable=0' > /usr/local/etc/php/conf.d/opcache-testing.ini

# Health check for testing environment
HEALTHCHECK --interval=5s --timeout=3s --start-period=10s --retries=2 \
    CMD curl -f http://localhost${HEALTH_CHECK_PATH:-/up} || exit 1

# Create test runner script
RUN echo '#!/bin/bash\nset -e\n\n# Start Xvfb for headless browser testing\nXvfb :99 -screen 0 1920x1080x24 &\nexport DISPLAY=:99\n\n# Start ChromeDriver\nchromium-browser --headless --disable-gpu --remote-debugging-port=9222 --no-sandbox --disable-dev-shm-usage &\n\n# Wait for services to start\nsleep 3\n\n# Run the provided command\nexec "$@"' > /usr/local/bin/test-runner.sh \
    && chmod +x /usr/local/bin/test-runner.sh

# Override entrypoint for testing
ENTRYPOINT ["/usr/local/bin/test-runner.sh"]

# Production stage
FROM base AS production

# Copy built assets from development stage
COPY --from=development --chown=www-data:www-data /var/www/html/public/build /var/www/html/public/build

# Production environment variables
ENV APP_ENV=production
ENV APP_DEBUG=false

# Optimize for production
RUN composer dump-autoload --optimize --classmap-authoritative --no-interaction \
    && composer clear-cache

# Remove unnecessary files for production to reduce image size
RUN rm -rf \
    tests/ \
    .env.example \
    README.md \
    SPECIFICATION.md \
    development-plan.md \
    DOCKER.md \
    node_modules/ \
    package*.json \
    vite.config.js \
    tailwind.config.js \
    postcss.config.js \
    .git* \
    docker/test-* \
    docker/deploy-local.sh \
    && find . -name "*.md" -not -path "./vendor/*" -delete

# Configure PHP for production performance
RUN { \
        echo 'memory_limit=256M'; \
        echo 'max_execution_time=60'; \
        echo 'max_input_vars=3000'; \
        echo 'post_max_size=50M'; \
        echo 'upload_max_filesize=50M'; \
        echo 'expose_php=Off'; \
        echo 'display_errors=Off'; \
        echo 'log_errors=On'; \
        echo 'error_log=/var/log/php_errors.log'; \
    } > /usr/local/etc/php/conf.d/production.ini

# Create non-root user for enhanced security
RUN addgroup -g 1001 -S appgroup \
    && adduser -u 1001 -S appuser -G appgroup

# Final security hardening
RUN find /var/www/html -type f -name "*.php" -exec chmod 644 {} \; \
    && find /var/www/html -type d -exec chmod 755 {} \; \
    && chmod -R 755 storage bootstrap/cache \
    && chown -R appuser:appgroup /var/www/html \
    && chown -R www-data:www-data storage bootstrap/cache

# Enhanced health check for production
HEALTHCHECK --interval=30s --timeout=15s --start-period=60s --retries=3 \
    CMD curl -f http://localhost${HEALTH_CHECK_PATH:-/up} || exit 1

# Switch to non-root user for runtime (supervisor will handle www-data processes)
USER appuser

# Production-specific AWS configuration for ECS Fargate
ENV AWS_METADATA_SERVICE_TIMEOUT=10
ENV AWS_METADATA_SERVICE_NUM_ATTEMPTS=3