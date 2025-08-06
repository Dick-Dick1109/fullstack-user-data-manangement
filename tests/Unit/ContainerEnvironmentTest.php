<?php

namespace Tests\Unit;

use PHPUnit\Framework\TestCase;

class ContainerEnvironmentTest extends TestCase
{
    /**
     * Test that PHP extensions required for the application are loaded.
     */
    public function test_required_php_extensions_loaded(): void
    {
        $requiredExtensions = [
            'pdo',
            'pdo_mysql',
            'pdo_sqlite',
            'mbstring',
            'openssl',
            'tokenizer',
            'xml',
            'ctype',
            'json',
            'bcmath',
            'gd',
            'redis',
        ];

        foreach ($requiredExtensions as $extension) {
            $this->assertTrue(
                extension_loaded($extension),
                "Required PHP extension '{$extension}' is not loaded"
            );
        }
    }

    /**
     * Test PHP configuration for production readiness.
     */
    public function test_php_configuration(): void
    {
        // Test memory limit is reasonable
        $memoryLimit = ini_get('memory_limit');
        $this->assertNotEquals('-1', $memoryLimit, 'Memory limit should be set');
        
        // Test that opcache is available (should be in production)
        if (extension_loaded('opcache')) {
            $this->assertTrue(true, 'OPcache extension is loaded');
        } else {
            $this->markTestSkipped('OPcache extension not loaded (may be expected in testing)');
        }
    }

    /**
     * Test that required directories exist and are writable.
     */
    public function test_required_directories_exist(): void
    {
        $requiredDirectories = [
            storage_path(),
            storage_path('app'),
            storage_path('framework'),
            storage_path('framework/cache'),
            storage_path('framework/sessions'),
            storage_path('framework/views'),
            storage_path('logs'),
            base_path('bootstrap/cache'),
        ];

        foreach ($requiredDirectories as $directory) {
            $this->assertDirectoryExists($directory, "Required directory '{$directory}' does not exist");
            $this->assertTrue(is_writable($directory), "Required directory '{$directory}' is not writable");
        }
    }

    /**
     * Test that required files exist.
     */
    public function test_required_files_exist(): void
    {
        $requiredFiles = [
            base_path('.env'),
            base_path('composer.json'),
            base_path('artisan'),
        ];

        foreach ($requiredFiles as $file) {
            $this->assertFileExists($file, "Required file '{$file}' does not exist");
        }
    }

    /**
     * Test environment variables are properly set.
     */
    public function test_environment_variables(): void
    {
        $requiredEnvVars = [
            'APP_NAME',
            'APP_ENV',
            'APP_KEY',
            'DB_CONNECTION',
        ];

        foreach ($requiredEnvVars as $envVar) {
            $this->assertNotEmpty(
                env($envVar),
                "Required environment variable '{$envVar}' is not set or empty"
            );
        }
    }

    /**
     * Test that the application key is properly set.
     */
    public function test_application_key_is_set(): void
    {
        $appKey = config('app.key');
        
        $this->assertNotEmpty($appKey, 'Application key is not set');
        $this->assertStringStartsWith('base64:', $appKey, 'Application key should be base64 encoded');
        
        // Decode and check length
        $decodedKey = base64_decode(substr($appKey, 7));
        $this->assertEquals(32, strlen($decodedKey), 'Application key should be 32 bytes when decoded');
    }

    /**
     * Test timezone configuration.
     */
    public function test_timezone_configuration(): void
    {
        $timezone = config('app.timezone');
        
        $this->assertNotEmpty($timezone, 'Timezone should be configured');
        $this->assertTrue(
            in_array($timezone, timezone_identifiers_list()),
            "Configured timezone '{$timezone}' is not valid"
        );
    }

    /**
     * Test locale configuration.
     */
    public function test_locale_configuration(): void
    {
        $locale = config('app.locale');
        $fallbackLocale = config('app.fallback_locale');
        
        $this->assertNotEmpty($locale, 'Locale should be configured');
        $this->assertNotEmpty($fallbackLocale, 'Fallback locale should be configured');
        $this->assertEquals('en', $locale, 'Default locale should be English');
    }

    /**
     * Test debug configuration based on environment.
     */
    public function test_debug_configuration(): void
    {
        $appEnv = config('app.env');
        $appDebug = config('app.debug');
        
        if ($appEnv === 'production') {
            $this->assertFalse($appDebug, 'Debug should be disabled in production');
        } else {
            // In non-production environments, debug can be enabled or disabled
            $this->assertTrue(is_bool($appDebug), 'Debug should be a boolean value');
        }
    }

    /**
     * Test logging configuration.
     */
    public function test_logging_configuration(): void
    {
        $logChannel = config('logging.default');
        $channels = config('logging.channels');
        
        $this->assertNotEmpty($logChannel, 'Default log channel should be configured');
        $this->assertArrayHasKey($logChannel, $channels, 'Default log channel should exist in channels configuration');
    }

    /**
     * Test database configuration.
     */
    public function test_database_configuration(): void
    {
        $defaultConnection = config('database.default');
        $connections = config('database.connections');
        
        $this->assertNotEmpty($defaultConnection, 'Default database connection should be configured');
        $this->assertArrayHasKey($defaultConnection, $connections, 'Default database connection should exist in connections configuration');
        
        $defaultConfig = $connections[$defaultConnection];
        $this->assertArrayHasKey('driver', $defaultConfig, 'Database driver should be configured');
        
        if ($defaultConfig['driver'] !== 'sqlite') {
            $this->assertArrayHasKey('host', $defaultConfig, 'Database host should be configured');
            $this->assertArrayHasKey('database', $defaultConfig, 'Database name should be configured');
        }
    }

    /**
     * Test cache configuration.
     */
    public function test_cache_configuration(): void
    {
        $defaultStore = config('cache.default');
        $stores = config('cache.stores');
        
        $this->assertNotEmpty($defaultStore, 'Default cache store should be configured');
        $this->assertArrayHasKey($defaultStore, $stores, 'Default cache store should exist in stores configuration');
    }

    /**
     * Test session configuration.
     */
    public function test_session_configuration(): void
    {
        $sessionDriver = config('session.driver');
        $sessionLifetime = config('session.lifetime');
        
        $this->assertNotEmpty($sessionDriver, 'Session driver should be configured');
        $this->assertIsInt($sessionLifetime, 'Session lifetime should be an integer');
        $this->assertGreaterThan(0, $sessionLifetime, 'Session lifetime should be greater than 0');
    }

    /**
     * Test queue configuration.
     */
    public function test_queue_configuration(): void
    {
        $defaultConnection = config('queue.default');
        $connections = config('queue.connections');
        
        $this->assertNotEmpty($defaultConnection, 'Default queue connection should be configured');
        $this->assertArrayHasKey($defaultConnection, $connections, 'Default queue connection should exist in connections configuration');
    }

    /**
     * Test mail configuration.
     */
    public function test_mail_configuration(): void
    {
        $defaultMailer = config('mail.default');
        $mailers = config('mail.mailers');
        
        $this->assertNotEmpty($defaultMailer, 'Default mailer should be configured');
        $this->assertArrayHasKey($defaultMailer, $mailers, 'Default mailer should exist in mailers configuration');
        
        $fromAddress = config('mail.from.address');
        $fromName = config('mail.from.name');
        
        $this->assertNotEmpty($fromAddress, 'Mail from address should be configured');
        $this->assertNotEmpty($fromName, 'Mail from name should be configured');
    }
}
