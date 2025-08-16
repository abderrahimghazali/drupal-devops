# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository Overview

This is a comprehensive Drupal 10 CI/CD implementation repository containing deployment workflows for multiple platforms. Each platform directory contains complete, production-ready configurations for deploying Drupal applications across three environments: development (dev), recette/staging (rct), and production (prod).

## Architecture

### Platform Implementations
The repository provides parallel implementations for different CI/CD platforms, each following the same deployment pattern but optimized for platform-specific features:

- **AWS**: CloudFormation infrastructure, CodePipeline orchestration, CodeBuild for builds/tests, CodeDeploy for deployments, Lambda for automation
- **GitLab**: Docker-based builds with services, parallel testing, environment-specific manual approvals
- **Jenkins**: Declarative pipelines with shared libraries, parametrized builds, comprehensive verification

### Common Deployment Flow
All platforms implement this standardized flow:
1. **Build**: PHP 8.2 + Composer dependencies + Node.js asset compilation → artifact creation
2. **Test**: PHPCS (Drupal standards) + PHPUnit + Security scanning (parallel execution)
3. **Deploy**: dev (automatic) → rct (manual approval + backup) → prod (tags only + approval + backup)

### Environment Strategy
- **dev**: Auto-deploy on main branch, no backups, basic health checks
- **rct**: Manual trigger, database backup, smoke tests, rollback capability
- **prod**: Tag-triggered (v*.*.*), multi-step approval, critical backups, comprehensive verification

## Key Commands

### AWS Deployment
```bash
# Deploy infrastructure
aws cloudformation create-stack --stack-name drupal-infrastructure-dev --template-body file://aws/cloudformation/drupal-infrastructure.yml --parameters ParameterKey=Environment,ParameterValue=dev --capabilities CAPABILITY_IAM

# Deploy pipeline
aws cloudformation create-stack --stack-name drupal-pipeline --template-body file://aws/codepipeline/drupal-pipeline.yml --parameters ParameterKey=GitHubRepo,ParameterValue=your-org/drupal-project --capabilities CAPABILITY_IAM

# Store secrets
aws ssm put-parameter --name "/drupal/dev/db-password" --value "your-password" --type "SecureString"

# Tag EC2 instances for CodeDeploy
aws ec2 create-tags --resources i-instanceid --tags Key=Environment,Value=dev Key=Application,Value=drupal
```

### GitLab Pipeline
```bash
# Test pipeline locally (requires gitlab-runner)
gitlab-runner exec docker build

# Trigger manual deployment
curl -X POST -H "PRIVATE-TOKEN: your-token" "https://gitlab.com/api/v4/projects/:id/jobs/:job_id/play"

# Create deployment tag
git tag -a v1.2.3 -m "Release version 1.2.3"
git push origin v1.2.3
```

### Jenkins Pipeline
```bash
# Trigger build with parameters
curl -X POST http://jenkins:8080/job/drupal-deployment/buildWithParameters \
  --user username:token \
  --data DEPLOY_ENVIRONMENT=dev \
  --data SKIP_TESTS=false

# Using Jenkins CLI
java -jar jenkins-cli.jar -s http://jenkins:8080/ build drupal-deployment -p DEPLOY_ENVIRONMENT=prod
```

## Critical Configuration Points

### AWS Specific
- **appspec.yml**: Located at `aws/codedeploy/appspec.yml`, defines deployment lifecycle hooks
- **buildspec.yml**: Located at `aws/codebuild/buildspec.yml`, contains build and test specifications
- **Lambda functions**: Python-based automation in `aws/lambda/` for backups and notifications
- All deployment scripts in `aws/codedeploy/scripts/` must have execute permissions

### GitLab Specific
- Main pipeline: `.gitlab-ci.yml` in project root
- Reusable templates: `gitlab/templates/drupal-deploy.yml` for shared job definitions
- Variables must be configured in GitLab project settings (Settings → CI/CD → Variables)
- SSH keys should be added as "File" type variables, not "Variable" type

### Jenkins Specific
- Pipeline definition: `jenkins/Jenkinsfile`
- Shared library: `jenkins/shared-libraries/vars/drupalDeploy.groovy`
- Credentials must be added in Jenkins with specific IDs (dev-ssh-key, rct-ssh-key, prod-ssh-key)
- NodeJS tool must be configured in Global Tool Configuration as "NodeJS-18"

## Environment Variables Structure

All platforms expect these environment-specific variables (PREFIX = DEV/RCT/PROD):
- `{PREFIX}_SERVER_HOST`: Target server hostname
- `{PREFIX}_SERVER_USER`: SSH username for deployment
- `{PREFIX}_SERVER_PATH`: Drupal installation path
- `{PREFIX}_DB_HOST`: Database server hostname
- `{PREFIX}_DB_USER`: Database username
- `{PREFIX}_DB_PASSWORD`: Database password
- `{PREFIX}_DB_NAME`: Database name
- `{PREFIX}_SITE_URL`: Public site URL for health checks

## Deployment Scripts Behavior

All platforms execute similar deployment steps through different mechanisms:

1. **Backup** (rct/prod only): Creates timestamped database backup in `/var/backups/`
2. **File Sync**: Uses rsync to deploy files, excluding `.git`, `node_modules`, `*.md`
3. **Permissions**: Sets ownership to `www-data:www-data`, directories to 755, files to 644
4. **Drupal Commands**: Executes in order:
   - `drush state:set system.maintenance_mode 1` (non-dev)
   - `drush cache:rebuild`
   - `drush updatedb -y`
   - `drush config:import -y`
   - `drush cache:rebuild`
   - `drush state:set system.maintenance_mode 0` (non-dev)
5. **Verification**: HTTP checks against homepage and login page

## Testing Requirements

All platforms run these tests in parallel:
- **PHPCS**: Drupal and DrupalPractice standards on `web/modules/custom` and `web/themes/custom`
- **PHPUnit**: Unit tests with isolated test database
- **Security**: Composer audit for dependency vulnerabilities

Test failures are non-blocking for dev deployments but should be addressed before rct/prod.

## Backup and Recovery

- Database backups are created with format: `{env}_backup_{timestamp}.sql.gz`
- Backups are stored in `/var/backups/` on target servers
- AWS additionally creates RDS snapshots via Lambda
- No automated rollback mechanism - manual intervention required using backups

## Notification Integration

All platforms support notifications through:
- **Slack**: Via webhook URL in `SLACK_WEBHOOK_URL` variable
- **Email**: Platform-specific (SNS for AWS, GitLab built-in, Jenkins Email Extension)
- **Custom**: Lambda functions for AWS, script blocks for GitLab/Jenkins