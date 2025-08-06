# User Management Platform - Full Stack Application

A modern, containerized user management platform built with Laravel and designed for scalable deployment.

## 🚀 Features

- **User Authentication & Authorization** - Complete authentication system with Laravel Breeze
- **User Profile Management** - Comprehensive user profile functionality
- **RESTful API** - Well-structured API endpoints for all operations
- **Containerized Deployment** - Docker-based deployment with multi-stage builds
- **Production Ready** - Optimized for production with security best practices
- **Comprehensive Testing** - Full test suite with unit, feature, and integration tests
- **Performance Optimized** - Redis caching, OPcache, and database optimization

## 🏗️ Architecture

### Backend Stack
- **Framework:** Laravel 12.21.0
- **PHP:** 8.2.29
- **Database:** MySQL 8.0
- **Cache:** Redis 7
- **Web Server:** Nginx
- **Process Manager:** Supervisor

### Frontend Stack
- **Build Tool:** Vite
- **CSS Framework:** Tailwind CSS
- **JavaScript:** Modern ES6+

### Infrastructure
- **Containerization:** Docker with multi-stage builds
- **Orchestration:** Docker Compose
- **Cloud Ready:** AWS ECS/Fargate compatible
- **Monitoring:** Health checks and logging

## 📋 Prerequisites

- Docker 20.10+
- Docker Compose 2.0+
- Git
- (Optional) Node.js 18+ for local development

## 🚀 Quick Start

### 1. Clone the Repository
```bash
git clone https://github.com/your-username/cicd-user-management-application-fullstack.git
cd cicd-user-management-application-fullstack
```

### 2. Environment Setup
```bash
# Copy environment file
cp .env.example .env

# Update database and cache settings in .env
# DB_HOST=127.0.0.1
# REDIS_HOST=127.0.0.1
```

### 3. Start with Docker Compose
```bash
# Start all services
docker-compose up -d

# Wait for services to be ready (about 30-45 seconds)
docker-compose logs -f app
```

### 4. Access the Application
- **Web Application:** http://localhost
- **Health Check:** http://localhost/up
- **API Documentation:** http://localhost/api

## 🛠️ Development

### Local Development Setup
```bash
# Install PHP dependencies
composer install

# Install Node.js dependencies
npm install

# Generate application key
php artisan key:generate

# Run database migrations
php artisan migrate

# Build frontend assets
npm run dev

# Start development server
php artisan serve
```

### Running Tests
```bash
# Run all tests
php artisan test

# Run specific test suites
php artisan test --testsuite=Unit
php artisan test --testsuite=Feature

# Run container tests
./test-container.sh

# Run performance tests
./test-performance.sh
```

## 🐳 Docker Deployment

### Development Environment
```bash
docker-compose up -d
```

### Production Environment
```bash
# Build production image
docker-compose --profile production build

# Start production services
docker-compose --profile production up -d app-prod
```

### Testing Environment
```bash
# Run test suite in container
docker-compose --profile testing run --rm test
```

## 📊 API Documentation

### Authentication Endpoints
- `POST /api/register` - User registration
- `POST /api/login` - User login
- `POST /api/logout` - User logout
- `GET /sanctum/csrf-cookie` - CSRF token

### User Management Endpoints
- `GET /api/user` - Get authenticated user
- `PUT /api/user` - Update user profile
- `DELETE /api/user` - Delete user account

### Health & Monitoring
- `GET /up` - Health check endpoint
- `GET /api/health` - Detailed health status

## 🔧 Configuration

### Environment Variables
```bash
# Application
APP_NAME="User Management Platform"
APP_ENV=production
APP_DEBUG=false
APP_URL=https://your-domain.com

# Database
DB_CONNECTION=mysql
DB_HOST=your-db-host
DB_DATABASE=user_management
DB_USERNAME=your-username
DB_PASSWORD=your-password

# Cache & Sessions
CACHE_STORE=redis
SESSION_DRIVER=redis
REDIS_HOST=your-redis-host

# Mail
MAIL_MAILER=smtp
MAIL_HOST=your-mail-host
MAIL_FROM_ADDRESS=noreply@your-domain.com
```

### Docker Configuration
- **Development:** Uses `.env.local` with hot reloading
- **Production:** Uses `.env.production` with optimizations
- **Testing:** Uses `.env.testing` with SQLite

## 🧪 Testing

### Test Coverage
- **Unit Tests:** Core functionality and business logic
- **Feature Tests:** HTTP endpoints and user flows
- **Integration Tests:** Database, cache, and external services
- **Container Tests:** Docker deployment validation
- **Performance Tests:** Load testing and benchmarks

### Test Reports
- Container validation results in `CONTAINER_VALIDATION_REPORT.md`
- Performance benchmarks in `performance-test-report.txt`
- Testing summary in `TESTING_SUMMARY.md`

## 🚀 Deployment

### AWS ECS/Fargate
```bash
# Build and push to ECR
docker build -t your-repo/user-management .
docker push your-repo/user-management

# Deploy using ECS task definition
aws ecs update-service --cluster your-cluster --service user-management
```

### Kubernetes
```bash
# Apply Kubernetes manifests
kubectl apply -f k8s/

# Check deployment status
kubectl get pods -l app=user-management
```

### Traditional VPS
```bash
# Pull and run container
docker pull your-repo/user-management
docker run -d --name user-management -p 80:80 your-repo/user-management
```

## 📈 Performance

### Benchmarks
- **Container Startup:** < 10 seconds
- **Memory Usage:** ~200MB baseline
- **Response Time:** < 100ms for API endpoints
- **Throughput:** 100+ requests/second

### Optimization Features
- OPcache enabled for PHP acceleration
- Redis caching for sessions and data
- Nginx with optimized configuration
- Multi-stage Docker builds for minimal image size
- Database query optimization

## 🔒 Security

### Security Features
- CSRF protection enabled
- SQL injection prevention with Eloquent ORM
- XSS protection with Laravel's built-in features
- Secure headers configuration
- Environment variable isolation
- Non-root container execution

### Security Best Practices
- Regular dependency updates
- Secure session configuration
- Database connection encryption
- Input validation and sanitization
- Rate limiting on API endpoints

## 📝 Documentation

### Available Documentation
- [Container Testing Plan](CONTAINER_TESTING_PLAN.md)
- [Container Validation Report](CONTAINER_VALIDATION_REPORT.md)
- [Testing Summary](TESTING_SUMMARY.md)
- [Docker Deployment Guide](DOCKER_DEPLOYMENT_GUIDE.md)
- [Development Specification](SPECIFICATION.md)

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

### Development Guidelines
- Follow PSR-12 coding standards
- Write tests for new features
- Update documentation as needed
- Ensure Docker builds pass
- Run the full test suite before submitting

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🆘 Support

### Getting Help
- Check the [Issues](https://github.com/your-username/cicd-user-management-application-fullstack/issues) page
- Review the documentation in the `/docs` folder
- Check container logs: `docker-compose logs app`

### Common Issues
- **Container won't start:** Check environment variables and port conflicts
- **Database connection failed:** Verify database credentials and network connectivity
- **Frontend assets missing:** Run `npm run build` to compile assets or use `./build-assets.sh`
- **Vite manifest error:** Assets not built properly - run `./build-assets.sh` in container
- **Permission errors:** Ensure proper file permissions in storage directories

## 🏷️ Version History

- **v1.0.0** - Initial release with full user management functionality
- **v1.1.0** - Added containerization and Docker support
- **v1.2.0** - Performance optimizations and comprehensive testing
- **v1.3.0** - Production deployment features and security enhancements

---

**Built with ❤️ using Laravel and Docker**

For more information, visit our [documentation](docs/) or check out the [API documentation](docs/api.md).
# fullstack-user-data-manangement
