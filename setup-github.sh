#!/bin/bash

# GitHub Repository Setup Script
# This script sets up the GitHub repository with proper configuration

set -e

echo "🚀 Setting up GitHub repository for User Management Platform"
echo "============================================================"

# Check if we're in the right directory
if [ ! -f "composer.json" ]; then
    echo "❌ Error: Please run this script from the project root directory"
    exit 1
fi

# Check if git is initialized
if [ ! -d ".git" ]; then
    echo "❌ Error: Git repository not initialized. Please run 'git init' first"
    exit 1
fi

echo "📋 Step 1: Authenticate with GitHub CLI"
echo "Please run the following command and follow the prompts:"
echo "gh auth login"
echo ""
echo "Choose the following options:"
echo "- What account do you want to log into? GitHub.com"
echo "- What is your preferred protocol for Git operations? HTTPS"
echo "- Authenticate Git with your GitHub credentials? Yes"
echo "- How would you like to authenticate GitHub CLI? Login with a web browser"
echo ""
read -p "Press Enter after you have completed GitHub authentication..."

echo ""
echo "📋 Step 2: Create GitHub repository"
echo "Creating private repository: cicd-user-management-application-fullstack"

# Create the repository
gh repo create cicd-user-management-application-fullstack \
    --private \
    --source=. \
    --remote=origin \
    --description="A modern, containerized user management platform built with Laravel and designed for scalable deployment" \
    --push

echo ""
echo "📋 Step 3: Configure repository settings"

# Set up branch protection rules
echo "Setting up branch protection for main branch..."
gh api repos/:owner/cicd-user-management-application-fullstack/branches/main/protection \
    --method PUT \
    --field required_status_checks='{"strict":true,"contexts":["continuous-integration"]}' \
    --field enforce_admins=true \
    --field required_pull_request_reviews='{"required_approving_review_count":1,"dismiss_stale_reviews":true}' \
    --field restrictions=null \
    --field allow_force_pushes=false \
    --field allow_deletions=false || echo "⚠️  Branch protection setup failed (may require admin permissions)"

echo ""
echo "📋 Step 4: Create repository labels"

# Create custom labels for issue management
labels=(
    "bug:Something isn't working:d73a4a"
    "enhancement:New feature or request:a2eeef"
    "documentation:Improvements or additions to documentation:0075ca"
    "docker:Docker related issues:0052cc"
    "testing:Testing related issues:1d76db"
    "security:Security related issues:b60205"
    "performance:Performance related issues:fbca04"
    "deployment:Deployment related issues:5319e7"
)

for label in "${labels[@]}"; do
    IFS=':' read -r name description color <<< "$label"
    gh label create "$name" --description "$description" --color "$color" || echo "Label $name already exists"
done

echo ""
echo "📋 Step 5: Create initial issue templates"

# Create .github directory structure
mkdir -p .github/ISSUE_TEMPLATE
mkdir -p .github/workflows

# Bug report template
cat > .github/ISSUE_TEMPLATE/bug_report.md << 'EOF'
---
name: Bug report
about: Create a report to help us improve
title: '[BUG] '
labels: 'bug'
assignees: ''
---

**Describe the bug**
A clear and concise description of what the bug is.

**To Reproduce**
Steps to reproduce the behavior:
1. Go to '...'
2. Click on '....'
3. Scroll down to '....'
4. See error

**Expected behavior**
A clear and concise description of what you expected to happen.

**Screenshots**
If applicable, add screenshots to help explain your problem.

**Environment (please complete the following information):**
- OS: [e.g. Ubuntu 20.04]
- Docker Version: [e.g. 20.10.7]
- Browser [e.g. chrome, safari]
- Version [e.g. 22]

**Additional context**
Add any other context about the problem here.
EOF

# Feature request template
cat > .github/ISSUE_TEMPLATE/feature_request.md << 'EOF'
---
name: Feature request
about: Suggest an idea for this project
title: '[FEATURE] '
labels: 'enhancement'
assignees: ''
---

**Is your feature request related to a problem? Please describe.**
A clear and concise description of what the problem is. Ex. I'm always frustrated when [...]

**Describe the solution you'd like**
A clear and concise description of what you want to happen.

**Describe alternatives you've considered**
A clear and concise description of any alternative solutions or features you've considered.

**Additional context**
Add any other context or screenshots about the feature request here.
EOF

# Pull request template
cat > .github/pull_request_template.md << 'EOF'
## Description
Brief description of the changes in this PR.

## Type of Change
- [ ] Bug fix (non-breaking change which fixes an issue)
- [ ] New feature (non-breaking change which adds functionality)
- [ ] Breaking change (fix or feature that would cause existing functionality to not work as expected)
- [ ] Documentation update
- [ ] Performance improvement
- [ ] Code refactoring

## Testing
- [ ] Tests pass locally with my changes
- [ ] I have added tests that prove my fix is effective or that my feature works
- [ ] I have added necessary documentation (if appropriate)

## Checklist
- [ ] My code follows the style guidelines of this project
- [ ] I have performed a self-review of my own code
- [ ] I have commented my code, particularly in hard-to-understand areas
- [ ] My changes generate no new warnings
- [ ] Any dependent changes have been merged and published in downstream modules

## Screenshots (if applicable)
Add screenshots to help explain your changes.
EOF

echo ""
echo "📋 Step 6: Add files to git and push"

# Add the new GitHub files
git add .github/
git commit -m "Add GitHub issue templates and PR template

- Bug report template with environment details
- Feature request template
- Pull request template with checklist
- Repository configuration for better project management"

# Push the changes
git push origin main
git push origin --tags

echo ""
echo "✅ GitHub repository setup completed successfully!"
echo ""
echo "📊 Repository Information:"
echo "- Repository: https://github.com/$(gh api user --jq .login)/cicd-user-management-application-fullstack"
echo "- Branch: main (protected)"
echo "- Tags: v1.0.0"
echo "- Issues: Templates configured"
echo "- Labels: Custom labels created"
echo ""
echo "🎉 Your repository is now ready for development and collaboration!"
echo ""
echo "Next steps:"
echo "1. Review the repository settings on GitHub"
echo "2. Invite collaborators if needed"
echo "3. Set up CI/CD workflows"
echo "4. Start developing new features"
EOF
