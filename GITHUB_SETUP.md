# GitHub Repository Setup Guide

This guide will help you set up the GitHub repository for the User Management Platform with proper configuration, branch protection, and CI/CD workflows.

## 📋 Prerequisites

- GitHub account
- GitHub CLI installed (`gh` command)
- Git configured with your credentials
- Project files ready for commit

## 🚀 Quick Setup

### Step 1: Authenticate with GitHub CLI

```bash
# Install GitHub CLI (if not already installed)
sudo snap install gh

# Authenticate with GitHub
gh auth login
```

**Authentication Options:**
- Account: GitHub.com
- Protocol: HTTPS
- Authenticate Git: Yes
- Authentication method: Login with a web browser

### Step 2: Run the Setup Script

```bash
# Make the script executable
chmod +x setup-github.sh

# Run the setup script
./setup-github.sh
```

The script will:
- Create the private repository
- Set up branch protection rules
- Create custom labels
- Add issue templates
- Configure CI/CD workflows
- Push initial code and tags

## 🔧 Manual Setup (Alternative)

If you prefer to set up manually or the script fails:

### 1. Create Repository

```bash
cd /path/to/fullstack-user-data-management

# Create repository
gh repo create cicd-user-management-application-fullstack \
    --private \
    --source=. \
    --remote=origin \
    --description="A modern, containerized user management platform built with Laravel and designed for scalable deployment" \
    --push
```

### 2. Configure Branch Protection

```bash
# Set up branch protection for main branch
gh api repos/:owner/cicd-user-management-application-fullstack/branches/main/protection \
    --method PUT \
    --field required_status_checks='{"strict":true,"contexts":["continuous-integration"]}' \
    --field enforce_admins=true \
    --field required_pull_request_reviews='{"required_approving_review_count":1,"dismiss_stale_reviews":true}' \
    --field restrictions=null \
    --field allow_force_pushes=false \
    --field allow_deletions=false
```

### 3. Create Custom Labels

```bash
# Create project-specific labels
gh label create "docker" --description "Docker related issues" --color "0052cc"
gh label create "testing" --description "Testing related issues" --color "1d76db"
gh label create "security" --description "Security related issues" --color "b60205"
gh label create "performance" --description "Performance related issues" --color "fbca04"
gh label create "deployment" --description "Deployment related issues" --color "5319e7"
```

### 4. Set Up Repository Secrets

For CI/CD to work properly, add these secrets to your repository:

```bash
# Add AWS credentials for deployment
gh secret set AWS_ACCESS_KEY_ID --body "your-aws-access-key"
gh secret set AWS_SECRET_ACCESS_KEY --body "your-aws-secret-key"

# Add other secrets as needed
gh secret set DB_PASSWORD --body "your-production-db-password"
gh secret set REDIS_PASSWORD --body "your-redis-password"
```

## 📁 Repository Structure

After setup, your repository will have:

```
cicd-user-management-application-fullstack/
├── .github/
│   ├── workflows/
│   │   └── ci.yml                 # CI/CD pipeline
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug_report.md          # Bug report template
│   │   └── feature_request.md     # Feature request template
│   └── pull_request_template.md   # PR template
├── app/                           # Laravel application
├── docker/                        # Docker configuration
├── tests/                         # Test suites
├── docs/                          # Documentation
├── .gitignore                     # Git ignore rules
├── README.md                      # Project documentation
├── LICENSE                        # MIT License
├── Dockerfile                     # Multi-stage Docker build
├── docker-compose.yml             # Local development
└── setup-github.sh               # Repository setup script
```

## 🔒 Security Configuration

### Branch Protection Rules

The main branch is protected with:
- ✅ Require status checks to pass before merging
- ✅ Require branches to be up to date before merging
- ✅ Require pull request reviews before merging
- ✅ Dismiss stale pull request approvals when new commits are pushed
- ✅ Restrict pushes that create files larger than 100MB
- ❌ Allow force pushes
- ❌ Allow deletions

### Repository Settings

- **Visibility:** Private
- **Features:** Issues, Projects, Wiki enabled
- **Merge button:** Squash merging enabled
- **Branch deletion:** Automatic deletion of head branches enabled

## 🚀 CI/CD Pipeline

The GitHub Actions workflow includes:

### 1. Test Suite
- PHP 8.2 with required extensions
- MySQL 8.0 and Redis 7 services
- Composer and NPM dependency installation
- Frontend asset compilation
- PHPUnit test execution with coverage

### 2. Docker Build Test
- Multi-stage Docker build validation
- Container startup testing
- Image optimization verification

### 3. Security Scan
- Composer security audit
- PHPStan static analysis
- Dependency vulnerability scanning

### 4. Deployment (Production)
- AWS ECR image push
- ECS service update
- Automatic rollback on failure

## 📊 Monitoring and Maintenance

### Issue Management

Custom labels for better organization:
- 🐛 `bug` - Something isn't working
- ✨ `enhancement` - New feature or request
- 📚 `documentation` - Documentation improvements
- 🐳 `docker` - Docker related issues
- 🧪 `testing` - Testing related issues
- 🔒 `security` - Security related issues
- ⚡ `performance` - Performance improvements
- 🚀 `deployment` - Deployment related issues

### Pull Request Process

1. Create feature branch from `main`
2. Implement changes with tests
3. Submit pull request with template
4. Automated CI/CD checks run
5. Code review required
6. Merge after approval and passing checks

### Release Management

```bash
# Create new release
git tag -a v1.1.0 -m "Version 1.1.0: New features and improvements"
git push origin --tags

# Create GitHub release
gh release create v1.1.0 --title "Version 1.1.0" --notes "Release notes here"
```

## 🛠️ Development Workflow

### Local Development

```bash
# Clone repository
git clone https://github.com/your-username/cicd-user-management-application-fullstack.git
cd cicd-user-management-application-fullstack

# Set up local environment
cp .env.example .env
composer install
npm install
php artisan key:generate
php artisan migrate

# Start development
docker-compose up -d
npm run dev
```

### Contributing

1. Fork the repository
2. Create feature branch: `git checkout -b feature/amazing-feature`
3. Make changes and add tests
4. Commit: `git commit -m 'Add amazing feature'`
5. Push: `git push origin feature/amazing-feature`
6. Create Pull Request

## 📞 Support

### Getting Help

- 📋 **Issues:** Use GitHub Issues for bugs and feature requests
- 💬 **Discussions:** Use GitHub Discussions for questions
- 📖 **Documentation:** Check the `/docs` folder
- 🔍 **Search:** Search existing issues before creating new ones

### Common Issues

- **Authentication failed:** Re-run `gh auth login`
- **Permission denied:** Check repository permissions
- **CI/CD failures:** Check secrets and environment variables
- **Docker build issues:** Verify Dockerfile and dependencies

## ✅ Verification

After setup, verify everything is working:

```bash
# Check repository status
gh repo view

# Check CI/CD status
gh run list

# Check branch protection
gh api repos/:owner/cicd-user-management-application-fullstack/branches/main/protection

# Test local development
docker-compose up -d
curl http://localhost/up
```

## 🎉 Next Steps

1. **Invite Collaborators:** Add team members to the repository
2. **Set Up Monitoring:** Configure application monitoring
3. **Deploy to Staging:** Set up staging environment
4. **Documentation:** Add API documentation
5. **Security:** Set up security scanning and monitoring

---

**Repository URL:** `https://github.com/your-username/cicd-user-management-application-fullstack`

*This guide ensures your repository is properly configured for professional development and deployment.*
