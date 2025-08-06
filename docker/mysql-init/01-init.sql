-- Initialize database for local development
CREATE DATABASE IF NOT EXISTS user_management CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE DATABASE IF NOT EXISTS user_management_testing CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- Create user with proper permissions
CREATE USER IF NOT EXISTS 'laravel'@'%' IDENTIFIED BY 'password';
GRANT ALL PRIVILEGES ON user_management.* TO 'laravel'@'%';
GRANT ALL PRIVILEGES ON user_management_testing.* TO 'laravel'@'%';
FLUSH PRIVILEGES;