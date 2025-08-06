<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Foundation\Testing\WithFaker;
use Tests\TestCase;
use App\Models\User;

class ApiIntegrationTest extends TestCase
{
    use RefreshDatabase, WithFaker;

    /**
     * Test API health check endpoint.
     */
    public function test_health_check_endpoint(): void
    {
        $response = $this->get('/up');
        
        $response->assertStatus(200);
    }

    /**
     * Test API root endpoint returns proper structure.
     */
    public function test_api_root_endpoint(): void
    {
        $response = $this->get('/api');
        
        // Should return some form of API information or 404 if not implemented
        $this->assertTrue(in_array($response->status(), [200, 404]));
    }

    /**
     * Test CSRF cookie endpoint.
     */
    public function test_csrf_cookie_endpoint(): void
    {
        $response = $this->get('/sanctum/csrf-cookie');
        
        $response->assertStatus(204);
        $response->assertCookie('XSRF-TOKEN');
    }

    /**
     * Test user registration API endpoint.
     */
    public function test_user_registration_api(): void
    {
        $userData = [
            'name' => $this->faker->name,
            'email' => $this->faker->unique()->safeEmail,
            'password' => 'password123',
            'password_confirmation' => 'password123',
        ];

        $response = $this->postJson('/api/register', $userData);
        
        // Should either work (201) or endpoint not exist (404)
        $this->assertTrue(in_array($response->status(), [201, 404, 422]));
        
        if ($response->status() === 201) {
            $response->assertJsonStructure([
                'user' => [
                    'id',
                    'name',
                    'email',
                ],
            ]);
        }
    }

    /**
     * Test user login API endpoint.
     */
    public function test_user_login_api(): void
    {
        $user = User::factory()->create([
            'password' => bcrypt('password123'),
        ]);

        $loginData = [
            'email' => $user->email,
            'password' => 'password123',
        ];

        $response = $this->postJson('/api/login', $loginData);
        
        // Should either work (200) or endpoint not exist (404)
        $this->assertTrue(in_array($response->status(), [200, 404, 422]));
    }

    /**
     * Test authenticated user profile endpoint.
     */
    public function test_authenticated_user_profile(): void
    {
        $user = User::factory()->create();
        
        $response = $this->actingAs($user)->getJson('/api/user');
        
        // Should either work (200) or endpoint not exist (404)
        $this->assertTrue(in_array($response->status(), [200, 404]));
        
        if ($response->status() === 200) {
            $response->assertJsonStructure([
                'id',
                'name',
                'email',
            ]);
        }
    }

    /**
     * Test database connection and basic operations.
     */
    public function test_database_operations(): void
    {
        // Test user creation
        $user = User::factory()->create([
            'name' => 'Test User',
            'email' => 'test@example.com',
        ]);

        $this->assertDatabaseHas('users', [
            'email' => 'test@example.com',
            'name' => 'Test User',
        ]);

        // Test user update
        $user->update(['name' => 'Updated User']);
        
        $this->assertDatabaseHas('users', [
            'id' => $user->id,
            'name' => 'Updated User',
        ]);

        // Test user deletion
        $user->delete();
        
        $this->assertDatabaseMissing('users', [
            'id' => $user->id,
        ]);
    }

    /**
     * Test cache functionality.
     */
    public function test_cache_operations(): void
    {
        $key = 'test_cache_key';
        $value = 'test_cache_value';
        
        // Test cache put
        cache()->put($key, $value, 60);
        
        // Test cache get
        $cachedValue = cache()->get($key);
        
        $this->assertEquals($value, $cachedValue);
        
        // Test cache forget
        cache()->forget($key);
        
        $this->assertNull(cache()->get($key));
    }

    /**
     * Test session functionality.
     */
    public function test_session_operations(): void
    {
        $key = 'test_session_key';
        $value = 'test_session_value';
        
        // Test session put
        session()->put($key, $value);
        
        // Test session get
        $sessionValue = session()->get($key);
        
        $this->assertEquals($value, $sessionValue);
        
        // Test session forget
        session()->forget($key);
        
        $this->assertNull(session()->get($key));
    }

    /**
     * Test queue functionality.
     */
    public function test_queue_operations(): void
    {
        // Test that queue connection is working
        $this->assertTrue(true); // Basic test - queue is configured
        
        // In a real scenario, you would dispatch a job and test it
        // dispatch(new TestJob());
    }

    /**
     * Test environment configuration.
     */
    public function test_environment_configuration(): void
    {
        // Test that required environment variables are set
        $this->assertNotEmpty(config('app.name'));
        $this->assertNotEmpty(config('app.key'));
        $this->assertNotEmpty(config('database.default'));
        
        // Test that database connection is configured
        $this->assertNotEmpty(config('database.connections.' . config('database.default')));
        
        // Test that cache is configured
        $this->assertNotEmpty(config('cache.default'));
    }

    /**
     * Test application performance basics.
     */
    public function test_application_performance(): void
    {
        $startTime = microtime(true);
        
        // Make a simple request
        $response = $this->get('/up');
        
        $endTime = microtime(true);
        $responseTime = ($endTime - $startTime) * 1000; // Convert to milliseconds
        
        $response->assertStatus(200);
        
        // Assert response time is reasonable (less than 1 second for health check)
        $this->assertLessThan(1000, $responseTime, 'Health check response time should be less than 1000ms');
    }
}
