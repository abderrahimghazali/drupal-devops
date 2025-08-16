# Jenkins CI/CD for Drupal 10

Complete Jenkins pipeline configuration for Drupal 10 with multi-environment deployment (dev, rct, prod).

## Features

### 🏗️ Build Stage
- PHP 8.2 + Composer dependency management
- Node.js 18 asset compilation
- Deployment artifact creation
- Build caching and optimization

### 🧪 Testing Stage
- **Code Quality**: PHPCS with Drupal standards
- **Unit Tests**: PHPUnit with test database
- **Security**: Composer audit scanning
- **Parallel Execution**: All tests run concurrently

### 🚀 Deployment Stages

#### Development (Auto)
- **Trigger**: Every commit to main branch
- **Process**: Build → Test → Auto-deploy
- **Target**: Development servers

#### Recette/RCT (Manual)
- **Trigger**: Manual deployment via Jenkins
- **Process**: Build → Test → Manual approval → Backup → Deploy → Smoke tests
- **Safety**: Database backup + health verification

#### Production (Controlled)
- **Trigger**: Git tags only (v*.*.*)
- **Process**: Build → Test → Manual approval → Backup → Deploy → Full verification
- **Security**: Multi-step approval + comprehensive health checks

## Setup Instructions

### 1. Jenkins Configuration

#### Required Plugins
```bash
# Install these Jenkins plugins:
- Pipeline
- Git
- SSH Agent
- Credentials Binding
- Build Timeout
- Timestamper
- NodeJS
- Email Extension
```

#### Global Tool Configuration
```
Manage Jenkins → Global Tool Configuration

NodeJS Installations:
- Name: NodeJS-18
- Version: NodeJS 18.x

Git:
- Default git installation
```

### 2. Credentials Setup

Create these credentials in Jenkins:

#### SSH Keys
```
Manage Jenkins → Credentials → Add Credentials

1. dev-ssh-key (SSH Username with private key)
   - ID: dev-ssh-key
   - Username: deploy
   - Private Key: [DEV server SSH private key]

2. rct-ssh-key (SSH Username with private key)
   - ID: rct-ssh-key
   - Username: deploy
   - Private Key: [RCT server SSH private key]

3. prod-ssh-key (SSH Username with private key)
   - ID: prod-ssh-key
   - Username: deploy
   - Private Key: [PROD server SSH private key]
```

#### Database Credentials
```
1. dev-db-creds (Username with password)
   - ID: dev-db-creds
   - Username: drupal_dev
   - Password: [DEV database password]

2. rct-db-creds (Username with password)
   - ID: rct-db-creds
   - Username: drupal_rct
   - Password: [RCT database password]

3. prod-db-creds (Username with password)
   - ID: prod-db-creds
   - Username: drupal_prod
   - Password: [PROD database password]
```

### 3. Environment Variables

Configure these in Jenkins system configuration:

#### Global Environment Variables
```
Manage Jenkins → Configure System → Global properties

# Development Environment
DEV_SERVER_HOST=dev-server.yoursite.com
DEV_SERVER_USER=deploy
DEV_SERVER_PATH=/var/www/drupal
DEV_DB_HOST=dev-db.yoursite.com
DEV_DB_NAME=drupal_dev
DEV_SITE_URL=https://dev.yoursite.com

# Recette Environment
RCT_SERVER_HOST=rct-server.yoursite.com
RCT_SERVER_USER=deploy
RCT_SERVER_PATH=/var/www/drupal
RCT_DB_HOST=rct-db.yoursite.com
RCT_DB_NAME=drupal_rct
RCT_SITE_URL=https://rct.yoursite.com

# Production Environment
PROD_SERVER_HOST=prod-server.yoursite.com
PROD_SERVER_USER=deploy
PROD_SERVER_PATH=/var/www/drupal
PROD_DB_HOST=prod-db.yoursite.com
PROD_DB_NAME=drupal_prod
PROD_SITE_URL=https://www.yoursite.com

# Notification Settings
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/YOUR/SLACK/WEBHOOK
EMAIL_RECIPIENTS=admin@yoursite.com,devops@yoursite.com

# Database Connection (for testing)
MYSQL_HOST=localhost
MYSQL_USER=drupal
MYSQL_PASSWORD=drupal
```

### 4. Pipeline Job Creation

#### Create New Pipeline Job
```
1. New Item → Pipeline → Enter name: "drupal-deployment"

2. Pipeline Configuration:
   - Definition: Pipeline script from SCM
   - SCM: Git
   - Repository URL: https://github.com/your-org/drupal-project.git
   - Script Path: Jenkinsfile

3. Build Triggers:
   - Poll SCM: H/5 * * * * (every 5 minutes)
   - GitHub hook trigger (if using GitHub)

4. Parameters (if using parametrized builds):
   - DEPLOY_ENVIRONMENT: Choice (dev, rct, prod)
   - SKIP_TESTS: Boolean (default: false)
   - FORCE_BACKUP: Boolean (default: true)
```

### 5. Shared Library Setup (Optional)

#### Configure Shared Library
```
Manage Jenkins → Configure System → Global Pipeline Libraries

Name: drupal-deploy-lib
Default version: main
Retrieval method: Modern SCM
Source Code Management: Git
Repository URL: https://github.com/your-org/jenkins-shared-libraries.git
```

#### Use Shared Library in Pipeline
```groovy
@Library('drupal-deploy-lib') _

pipeline {
    agent any
    stages {
        stage('Deploy') {
            steps {
                drupalDeploy([
                    environment: 'dev',
                    backup: true,
                    skipTests: false
                ])
            }
        }
    }
}
```

## Usage

### 1. Development Deployment
- **Automatic**: Push to main branch triggers deployment
- **Manual**: Run job with DEPLOY_ENVIRONMENT=dev

### 2. RCT Deployment
- **Manual**: Run job with DEPLOY_ENVIRONMENT=rct
- **Approval**: Manual approval step required
- **Backup**: Automatic database backup

### 3. Production Deployment
- **Tag Required**: Create git tag (e.g., v1.2.3)
- **Approval**: Manual approval with audit trail
- **Backup**: Critical database backup
- **Verification**: Comprehensive health checks

## Deployment Flow Examples

### Standard Development Flow
```bash
git checkout main
git pull origin main
# Make changes
git add .
git commit -m "Feature update"
git push origin main
# Jenkins automatically deploys to dev
```

### Production Release Flow
```bash
git checkout main
git pull origin main
git tag v1.2.3
git push origin v1.2.3
# Jenkins pipeline triggers
# Manual approval required
# Deploys to production
```

## Monitoring and Notifications

### Build Status
- **Jenkins Dashboard**: Real-time build status
- **Email Notifications**: Success/failure emails
- **Slack Integration**: Team notifications

### Deployment Verification
- **Health Checks**: Automated post-deployment verification
- **Smoke Tests**: Critical functionality testing
- **Performance Monitoring**: Response time validation

## Troubleshooting

### Common Issues

#### Build Failures
```bash
# Check Jenkins console output
# Verify Composer dependencies
# Check PHP/Node.js versions
# Review system requirements
```

#### Deployment Failures
```bash
# Verify SSH key configuration
# Check server connectivity
# Review file permissions
# Validate environment variables
```

#### Test Failures
```bash
# Check database connectivity
# Review PHPCS errors
# Validate PHPUnit configuration
# Check security audit results
```

### Debug Commands
```bash
# SSH to Jenkins server
ssh jenkins@jenkins-server

# Check job workspace
cd /var/lib/jenkins/workspace/drupal-deployment

# Review deployment logs
tail -f /var/log/jenkins/jenkins.log

# Test server connectivity
ssh -i /path/to/key deploy@target-server
```

## Security Best Practices

### Credentials Management
- Use Jenkins Credentials Plugin
- Never store passwords in plain text
- Rotate SSH keys regularly
- Limit credential access by role

### Access Control
- Configure role-based permissions
- Require approval for production deployments
- Audit deployment activities
- Monitor system access logs

### Backup Strategy
- Automatic database backups
- File system snapshots
- Backup retention policies
- Recovery testing procedures