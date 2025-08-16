# GitLab CI/CD for Drupal 10

Comprehensive GitLab CI/CD pipeline for Drupal 10 deployment with Docker-based builds, parallel testing, and multi-environment deployment (dev, rct, prod).

## Features Overview

### 🏗️ Build Pipeline
- **Docker-based**: PHP 8.2, MySQL 8.0, Redis 7.0, Node.js 18
- **Dependency Management**: Composer + npm with intelligent caching
- **Asset Compilation**: Frontend build process with fallback support
- **Artifact Creation**: Compressed deployment packages

### 🧪 Testing Pipeline
- **Code Quality**: PHPCS with Drupal/DrupalPractice standards
- **Unit Testing**: PHPUnit with isolated test database
- **Security Scanning**: Composer audit for vulnerability detection
- **Parallel Execution**: All tests run concurrently for speed

### 🚀 Deployment Pipeline
- **Development**: Auto-deploy on main branch commits
- **Recette**: Manual approval + backup + smoke tests
- **Production**: Tag-based deployment + approval + full verification

## Files Structure

```
gitlab/
├── README.md                    # This comprehensive guide
├── .gitlab-ci.yml              # Main pipeline configuration
└── templates/
    └── drupal-deploy.yml       # Reusable deployment templates
```

## Quick Start

### 1. Repository Setup

#### Copy Pipeline Configuration
```bash
# Copy the .gitlab-ci.yml to your Drupal project root
cp gitlab/.gitlab-ci.yml /path/to/your/drupal/project/

# Optional: Use templates for advanced configuration
cp gitlab/templates/drupal-deploy.yml /path/to/your/drupal/project/.gitlab/
```

#### Project Structure Requirements
```
your-drupal-project/
├── .gitlab-ci.yml              # Pipeline configuration
├── composer.json               # PHP dependencies
├── package.json                # Node.js dependencies (optional)
├── web/                        # Drupal root directory
│   ├── modules/custom/         # Custom modules
│   ├── themes/custom/          # Custom themes
│   └── sites/default/          # Site configuration
└── scripts/                    # Custom deployment scripts (optional)
```

### 2. GitLab CI/CD Configuration

#### Project Variables
Navigate to your GitLab project: **Settings → CI/CD → Variables**

##### SSH Connection Variables
```bash
# Development Environment
DEV_SSH_PRIVATE_KEY          # SSH private key (Type: File, Protected: No)
DEV_SERVER_HOST=dev.yoursite.com
DEV_SERVER_USER=deploy
DEV_SERVER_PATH=/var/www/drupal

# Recette Environment  
RCT_SSH_PRIVATE_KEY          # SSH private key (Type: File, Protected: Yes)
RCT_SERVER_HOST=rct.yoursite.com
RCT_SERVER_USER=deploy
RCT_SERVER_PATH=/var/www/drupal

# Production Environment
PROD_SSH_PRIVATE_KEY         # SSH private key (Type: File, Protected: Yes)
PROD_SERVER_HOST=www.yoursite.com
PROD_SERVER_USER=deploy
PROD_SERVER_PATH=/var/www/drupal
```

##### Database Configuration
```bash
# Development Database
DEV_DB_HOST=dev-db.yoursite.com
DEV_DB_USER=drupal_dev
DEV_DB_PASSWORD=dev_password      # Type: Variable, Protected: No
DEV_DB_NAME=drupal_dev

# Recette Database
RCT_DB_HOST=rct-db.yoursite.com
RCT_DB_USER=drupal_rct
RCT_DB_PASSWORD=rct_password      # Type: Variable, Protected: Yes
RCT_DB_NAME=drupal_rct

# Production Database
PROD_DB_HOST=prod-db.yoursite.com
PROD_DB_USER=drupal_prod
PROD_DB_PASSWORD=prod_password    # Type: Variable, Protected: Yes
PROD_DB_NAME=drupal_prod
```

##### Site URLs
```bash
DEV_URL=https://dev.yoursite.com
RCT_URL=https://rct.yoursite.com
PROD_URL=https://www.yoursite.com
```

##### Notification Settings (Optional)
```bash
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/YOUR/SLACK/WEBHOOK
EMAIL_RECIPIENTS=admin@yoursite.com,devops@yoursite.com
```

### 3. Server Preparation

#### SSH Key Setup
```bash
# Generate deployment key pair
ssh-keygen -t rsa -b 4096 -C "gitlab-deploy@yoursite.com" -f ~/.ssh/gitlab_deploy

# Copy public key to target servers
ssh-copy-id -i ~/.ssh/gitlab_deploy.pub deploy@dev.yoursite.com
ssh-copy-id -i ~/.ssh/gitlab_deploy.pub deploy@rct.yoursite.com
ssh-copy-id -i ~/.ssh/gitlab_deploy.pub deploy@prod.yoursite.com

# Add private key to GitLab CI/CD variables
cat ~/.ssh/gitlab_deploy  # Copy this content to DEV_SSH_PRIVATE_KEY, etc.
```

#### Server Directory Structure
```bash
# Create deployment structure on each server
sudo mkdir -p /var/www/drupal
sudo mkdir -p /var/backups
sudo chown deploy:www-data /var/www/drupal
sudo chown deploy:deploy /var/backups
```

#### Required Server Software
```bash
# Install on each target server
sudo apt update
sudo apt install -y php8.2 php8.2-fpm php8.2-mysql php8.2-xml php8.2-gd \
  php8.2-mbstring php8.2-zip php8.2-intl php8.2-redis php8.2-opcache \
  php8.2-curl mysql-client rsync

# Install Composer
curl -sS https://getcomposer.org/installer | php
sudo mv composer.phar /usr/local/bin/composer

# Install Drush globally
composer global require drush/drush
echo 'export PATH="$HOME/.composer/vendor/bin:$PATH"' >> ~/.bashrc
```

## Pipeline Configuration Details

### Stage Breakdown

#### 1. Build Stage
```yaml
Purpose: Create deployment artifact
Duration: ~3-5 minutes
Resources: PHP 8.2 container + MySQL service
Output: drupal-deployment.tar.gz
```

**Process:**
1. Install system dependencies (PHP extensions, Node.js)
2. Install Composer dependencies (production mode)
3. Install Node.js dependencies and build assets
4. Create compressed deployment package
5. Cache dependencies for future builds

#### 2. Test Stage
```yaml
Purpose: Quality assurance and security
Duration: ~5-10 minutes
Resources: PHP 8.2 + MySQL 8.0 + Redis 7.0
Parallel Jobs: Code Quality, Unit Tests, Security Scan
```

**Process:**
1. **Code Quality**: PHPCS with Drupal standards
2. **Unit Tests**: PHPUnit with test database setup
3. **Security**: Composer audit for vulnerabilities
4. Generate test reports and artifacts

#### 3. Deploy Stages
```yaml
Dev Deploy: Automatic on main branch
RCT Deploy: Manual trigger with approval
Prod Deploy: Manual trigger on tags only
```

**Common Process:**
1. Extract deployment package
2. Create database backup (RCT/Prod only)
3. Sync files to target server
4. Run Drupal maintenance commands
5. Perform health checks
6. Send notifications

### Environment-Specific Behaviors

#### Development Environment
- **Trigger**: Every push to `main` branch
- **Approval**: None required
- **Backup**: Not performed (data not critical)
- **Verification**: Basic health check
- **Rollback**: Not automated

#### Recette Environment
- **Trigger**: Manual deployment only
- **Approval**: Manual approval step in pipeline
- **Backup**: Automatic database backup
- **Verification**: Smoke tests (login, admin pages)
- **Rollback**: Manual using backup

#### Production Environment
- **Trigger**: Git tags only (v*.*.*)
- **Approval**: Manual approval with audit trail
- **Backup**: Critical database backup
- **Verification**: Comprehensive health checks
- **Rollback**: Manual using backup + deployment history

## Advanced Configuration

### Using Reusable Templates

#### Include Templates in Your Pipeline
```yaml
# .gitlab-ci.yml
include:
  - local: '.gitlab/drupal-deploy.yml'

stages:
  - build
  - test
  - deploy

# Use template jobs
build:drupal:
  extends: .drupal_build_template

test:drupal:
  extends: .drupal_test_template

deploy:dev:
  extends: .dev_deploy

deploy:rct:
  extends: .rct_deploy
  when: manual

deploy:prod:
  extends: .prod_deploy
  only:
    - tags
  when: manual
```

#### Custom Environment Configuration
```yaml
# Override template defaults
deploy:staging:
  extends: .drupal_deploy_template
  variables:
    ENVIRONMENT: "staging"
    SSH_PRIVATE_KEY: $STAGING_SSH_PRIVATE_KEY
  environment:
    name: staging
    url: https://staging.yoursite.com
  only:
    - develop
```

### Conditional Deployments

#### Branch-based Deployment
```yaml
deploy:feature:
  extends: .dev_deploy
  variables:
    ENVIRONMENT: "feature"
  environment:
    name: feature/$CI_COMMIT_REF_SLUG
    url: https://$CI_COMMIT_REF_SLUG.dev.yoursite.com
  only:
    - branches
  except:
    - main
    - develop
```

#### Environment-specific Rules
```yaml
deploy:prod:
  script:
    - echo "Deploying to production..."
  rules:
    - if: $CI_COMMIT_TAG =~ /^v\d+\.\d+\.\d+$/
      when: manual
    - when: never
```

## Monitoring & Notifications

### Pipeline Monitoring

#### GitLab CI/CD Interface
- **Pipeline Status**: Real-time execution status
- **Job Logs**: Detailed build and deployment logs
- **Artifacts**: Download deployment packages and reports
- **Environments**: Track deployment history per environment

#### Pipeline Analytics
```bash
# View pipeline history
curl --header "PRIVATE-TOKEN: <your_token>" \
  "https://gitlab.example.com/api/v4/projects/:id/pipelines"

# Get specific pipeline details
curl --header "PRIVATE-TOKEN: <your_token>" \
  "https://gitlab.example.com/api/v4/projects/:id/pipelines/:pipeline_id"
```

### Notification Configuration

#### Slack Integration
```yaml
# Add to .gitlab-ci.yml notification job
notify:slack:
  stage: .post
  image: alpine:latest
  before_script:
    - apk add --no-cache curl jq
  script:
    - |
      PIPELINE_URL="$CI_PIPELINE_URL"
      if [ "$CI_PIPELINE_STATUS" = "success" ]; then
        MESSAGE="✅ Pipeline succeeded for $CI_COMMIT_REF_NAME"
        COLOR="good"
      else
        MESSAGE="❌ Pipeline failed for $CI_COMMIT_REF_NAME"
        COLOR="danger"
      fi
      
      curl -X POST -H 'Content-type: application/json' \
        --data "{
          \"text\": \"$MESSAGE\",
          \"attachments\": [{
            \"color\": \"$COLOR\",
            \"fields\": [
              {\"title\": \"Project\", \"value\": \"$CI_PROJECT_NAME\", \"short\": true},
              {\"title\": \"Branch\", \"value\": \"$CI_COMMIT_REF_NAME\", \"short\": true},
              {\"title\": \"Commit\", \"value\": \"$CI_COMMIT_SHA\", \"short\": true},
              {\"title\": \"Pipeline\", \"value\": \"<$PIPELINE_URL|View Pipeline>\", \"short\": false}
            ]
          }]
        }" \
        $SLACK_WEBHOOK_URL
  when: always
```

#### Email Notifications
```yaml
# Configure in GitLab project settings
# Settings → Integrations → Pipelines emails
# Or use GitLab's built-in notification system
```

## Security Best Practices

### Secrets Management
- **Variable Protection**: Mark sensitive variables as protected
- **Environment Restriction**: Limit protected variables to protected branches/tags
- **SSH Key Rotation**: Regularly rotate deployment SSH keys
- **Database Credentials**: Use strong passwords and consider key rotation

### Access Control
- **Branch Protection**: Protect main and production branches
- **Merge Request Requirements**: Require code review for main branch
- **Deployment Restrictions**: Limit who can trigger manual deployments
- **Audit Logging**: Monitor deployment activities and access

### Network Security
- **SSH Hardening**: Use SSH keys only, disable password authentication
- **Firewall Rules**: Restrict deployment server access
- **VPN Access**: Consider VPN for production deployments
- **SSL/TLS**: Ensure all communications are encrypted

## Troubleshooting Guide

### Common Build Issues

#### Composer Dependencies
```bash
# Debug composer issues
composer diagnose
composer clear-cache

# Check PHP version compatibility
composer check-platform-reqs

# Update dependencies
composer update --with-dependencies
```

#### Node.js Build Problems
```bash
# Clear npm cache
npm cache clean --force

# Delete node_modules and reinstall
rm -rf node_modules package-lock.json
npm install

# Check Node.js version compatibility
node --version
npm --version
```

#### Memory/Timeout Issues
```yaml
# Increase job timeout in .gitlab-ci.yml
build:
  timeout: 30m  # Default is 1h

# For memory issues, consider using larger runners
# Or optimize build process to use less memory
```

### Deployment Issues

#### SSH Connection Problems
```bash
# Test SSH connection manually
ssh -i /path/to/key deploy@server-host

# Check SSH key format
# GitLab expects OpenSSH format, not PuTTY

# Verify server SSH configuration
sudo systemctl status ssh
sudo tail -f /var/log/auth.log
```

#### Permission Errors
```bash
# Fix file permissions on server
sudo chown -R www-data:www-data /var/www/drupal
sudo find /var/www/drupal -type d -exec chmod 755 {} \;
sudo find /var/www/drupal -type f -exec chmod 644 {} \;

# Check deployment user permissions
sudo usermod -a -G www-data deploy
```

#### Database Connection Issues
```bash
# Test database connectivity
mysql -h $DB_HOST -u $DB_USER -p$DB_PASSWORD $DB_NAME -e "SELECT 1;"

# Check Drupal database configuration
./vendor/bin/drush status
./vendor/bin/drush sql-connect
```

### Performance Optimization

#### Build Speed Optimization
```yaml
# Optimize caching strategy
cache:
  key: 
    files:
      - composer.lock
      - package-lock.json
  paths:
    - vendor/
    - node_modules/
    - .composer-cache/
  policy: pull-push  # Default behavior
```

#### Deployment Speed
```bash
# Use rsync instead of scp for faster file transfers
rsync -avz --delete --exclude='.git' ./ user@server:/path/

# Compress deployment artifacts
tar -czf deployment.tar.gz --exclude='large-files' .

# Minimize downtime with atomic deployments
ln -sfn /var/www/drupal-new /var/www/drupal
```

## Cost Optimization

### GitLab.com Usage
- **Shared Runners**: Use efficiently to stay within monthly limits
- **Pipeline Optimization**: Reduce unnecessary job executions
- **Artifact Management**: Clean up old artifacts regularly
- **Cache Strategy**: Optimize to reduce build times

### Self-Hosted Runners
- **Resource Planning**: Size runners appropriately for workload
- **Auto-scaling**: Implement runner auto-scaling for variable workloads
- **Cost Monitoring**: Track runner usage and costs

## Migration & Upgrades

### From Other CI/CD Systems

#### From Jenkins
1. Convert Jenkinsfile to .gitlab-ci.yml
2. Migrate credentials to GitLab CI/CD variables
3. Update notification webhooks
4. Test pipeline functionality

#### From GitHub Actions
1. Convert workflow YAML to GitLab CI format
2. Update action references to script commands
3. Migrate secrets to GitLab variables
4. Adjust environment configurations

### Drupal Version Upgrades
```yaml
# Update PHP version in pipeline
variables:
  PHP_VERSION: "8.3"  # Update as needed

# Update Docker images
image: php:8.3-fpm

# Update Composer constraints
# composer.json: "php": ">=8.3"
```