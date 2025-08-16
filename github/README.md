# Drupal 10 CI/CD Pipeline

Complete GitHub Actions workflow for Drupal 10 deployment with three environments: dev, rct (recette), and prod.

## Features

### Build Stage
- PHP 8.2 with required extensions
- Composer dependency management with caching
- Node.js asset compilation
- Artifact creation for deployment

### Testing Stage
- **Code Quality**: PHPCS with Drupal coding standards
- **Unit Tests**: PHPUnit with coverage
- **Security**: Composer audit + PHP Security Checker
- **Services**: MySQL 8.0 + Redis for testing

### Deployment Stages

#### Development (Auto)
- **Trigger**: Push to `main` branch
- **Actions**: Deploy → Update DB → Import config → Clear cache
- **URL**: Configured via `DEV_URL` variable

#### Recette/RCT (Manual)
- **Trigger**: Manual dispatch or main branch
- **Actions**: Backup → Deploy → Smoke tests
- **Safety**: Database backup before deployment
- **Verification**: Login and admin page checks

#### Production (Controlled)
- **Trigger**: Git tags `v*` (e.g., v1.2.3)
- **Approval**: Manual approval required
- **Actions**: Backup → Deploy → Verification
- **Safety**: Critical database backup + health checks

## Setup Instructions

### 1. Repository Secrets & Variables

Configure in GitHub repository settings:

**Secrets:**
```
DEV_DB_PASS=your_dev_password
RCT_DB_PASS=your_rct_password  
PROD_DB_PASS=your_prod_password
DEV_SSH_PRIVATE_KEY=base64_encoded_key
RCT_SSH_PRIVATE_KEY=base64_encoded_key
PROD_SSH_PRIVATE_KEY=base64_encoded_key
```

**Variables:**
```
DEV_URL=https://dev.yoursite.com
RCT_URL=https://rct.yoursite.com
PROD_URL=https://www.yoursite.com
PROD_APPROVERS=admin1,admin2
```

### 2. Environment Configuration

Copy `.env.example` to configure your environments:

```bash
cp .env.example .env
# Edit .env with your actual values
```

### 3. Drupal Project Structure

Ensure your Drupal project has:
```
composer.json          # Dependencies
package.json          # Frontend assets
web/                  # Drupal root
  modules/custom/     # Custom modules  
  themes/custom/      # Custom themes
  sites/default/      # Site configuration
```

### 4. Required Composer Dependencies

Add to your `composer.json`:
```json
{
  "require": {
    "drush/drush": "^11.0"
  },
  "require-dev": {
    "drupal/coder": "^8.3",
    "phpunit/phpunit": "^9.5"
  }
}
```

## Deployment Flow

### Development
```
Push to main → Build → Test → Auto-deploy to DEV
```

### Recette Testing  
```
Manual trigger → Build → Test → Backup → Deploy to RCT → Smoke tests
```

### Production Release
```
Tag vX.X.X → Build → Test → Manual approval → Backup → Deploy to PROD → Verify
```

## Drush Commands Used

- `drush updb` - Run database updates
- `drush cim` - Import configuration  
- `drush cr` - Clear all caches
- `drush site:install` - Install Drupal (testing)

## Security Features

- **Code Standards**: PHPCS with Drupal/DrupalPractice rules
- **Dependency Scanning**: Composer audit for vulnerabilities
- **Security Checker**: Local PHP Security Checker
- **Manual Approval**: Production deployments require approval
- **Backup Strategy**: Automatic backups before RCT/PROD deployments

## Notifications

Basic notification system included with deployment status. Extend with:
- Slack/Discord webhooks
- Email notifications  
- Custom monitoring integrations

## Customization

### Adding More Environments
1. Duplicate deploy job
2. Add environment variables
3. Configure triggers

### Custom Tests
Extend the test job with:
- Behat/functional tests
- Performance testing
- Accessibility checks
- Custom security scans

### Deployment Scripts
Replace simulation commands with actual deployment logic:
- SSH deployment scripts
- Docker container updates
- Cloud platform deployments (Acquia, Platform.sh, etc.)

## Troubleshooting

**Build Failures:**
- Check Composer dependencies
- Verify PHP extensions
- Review Node.js build process

**Test Failures:**
- PHPCS: Fix coding standard violations
- PHPUnit: Review failing tests
- Security: Update vulnerable dependencies

**Deployment Issues:**
- Verify environment variables
- Check SSH key configuration
- Review server connectivity