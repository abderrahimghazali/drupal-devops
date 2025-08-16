# AWS CI/CD for Drupal 10

Complete AWS-native CI/CD pipeline using CodePipeline, CodeBuild, CodeDeploy, and supporting infrastructure for Drupal 10 deployment across three environments (dev, rct, prod).

## Architecture Overview

### 🏗️ Infrastructure Components
- **CodePipeline**: Orchestrates the entire CI/CD workflow
- **CodeBuild**: Handles build, test, and artifact creation
- **CodeDeploy**: Manages deployments to EC2 instances
- **CloudFormation**: Infrastructure as Code
- **Lambda**: Backup automation and notifications
- **RDS MySQL 8.0**: Database layer
- **ElastiCache Redis**: Caching layer
- **Application Load Balancer**: Traffic distribution
- **Auto Scaling Group**: High availability

### 🔄 Pipeline Flow
1. **Source**: GitHub repository trigger
2. **Build**: PHP 8.2 + Composer + Node.js asset compilation
3. **Test**: PHPCS, PHPUnit, security scanning
4. **Deploy Dev**: Automatic deployment to development
5. **Approval RCT**: Manual approval for recette environment
6. **Deploy RCT**: Deployment with backup and smoke tests
7. **Approval Prod**: Manual approval for production
8. **Deploy Prod**: Production deployment with verification

## Files Structure

```
aws/
├── README.md                           # This file
├── codepipeline/
│   └── drupal-pipeline.yml             # Main pipeline CloudFormation template
├── codebuild/
│   └── buildspec.yml                   # Build and test specifications
├── codedeploy/
│   ├── appspec.yml                     # CodeDeploy application specification
│   └── scripts/                        # Deployment lifecycle scripts
│       ├── stop_application.sh         # Stop services before deployment
│       ├── before_install.sh           # Backup and environment preparation
│       ├── after_install.sh            # Drupal configuration and updates
│       ├── start_application.sh        # Start services after deployment
│       └── validate_service.sh         # Post-deployment verification
├── cloudformation/
│   └── drupal-infrastructure.yml       # Complete infrastructure template
└── lambda/
    ├── backup-automation.py            # Automated backup Lambda function
    └── deployment-notifications.py     # Notification Lambda function
```

## Quick Start

### 1. Prerequisites

#### AWS CLI Configuration
```bash
aws configure
# Enter your AWS Access Key ID, Secret Access Key, and preferred region
```

#### Required AWS Services
- CodePipeline, CodeBuild, CodeDeploy
- EC2, RDS, ElastiCache
- IAM, S3, SNS
- Lambda, CloudFormation

### 2. Infrastructure Deployment

#### Deploy Infrastructure Stack
```bash
# Create the infrastructure
aws cloudformation create-stack \
  --stack-name drupal-infrastructure-dev \
  --template-body file://cloudformation/drupal-infrastructure.yml \
  --parameters ParameterKey=Environment,ParameterValue=dev \
               ParameterKey=KeyPairName,ParameterValue=your-key-pair \
               ParameterKey=InstanceType,ParameterValue=t3.medium \
  --capabilities CAPABILITY_IAM

# Monitor stack creation
aws cloudformation wait stack-create-complete \
  --stack-name drupal-infrastructure-dev
```

#### Deploy Pipeline Stack
```bash
# Create the CI/CD pipeline
aws cloudformation create-stack \
  --stack-name drupal-pipeline \
  --template-body file://codepipeline/drupal-pipeline.yml \
  --parameters ParameterKey=GitHubRepo,ParameterValue=your-org/drupal-project \
               ParameterKey=GitHubBranch,ParameterValue=main \
               ParameterKey=GitHubToken,ParameterValue=your-github-token \
  --capabilities CAPABILITY_IAM

# Monitor pipeline creation
aws cloudformation wait stack-create-complete \
  --stack-name drupal-pipeline
```

### 3. Configuration Setup

#### Systems Manager Parameters
```bash
# Store sensitive configuration in Parameter Store
aws ssm put-parameter \
  --name "/drupal/dev/db-identifier" \
  --value "drupal-infrastructure-dev-drupal-db" \
  --type "String"

aws ssm put-parameter \
  --name "/drupal/dev/db-password" \
  --value "your-secure-password" \
  --type "SecureString"

aws ssm put-parameter \
  --name "/drupal/rct/db-identifier" \
  --value "drupal-infrastructure-rct-drupal-db" \
  --type "String"

aws ssm put-parameter \
  --name "/drupal/prod/db-identifier" \
  --value "drupal-infrastructure-prod-drupal-db" \
  --type "String"
```

#### SNS Topics for Notifications
```bash
# Create notification topic
aws sns create-topic --name drupal-notifications

# Subscribe to notifications
aws sns subscribe \
  --topic-arn arn:aws:sns:region:account:drupal-notifications \
  --protocol email \
  --notification-endpoint your-email@domain.com
```

### 4. Server Preparation

#### EC2 Instance Tags (Required for CodeDeploy)
```bash
# Tag development instances
aws ec2 create-tags \
  --resources i-1234567890abcdef0 \
  --tags Key=Environment,Value=dev Key=Application,Value=drupal

# Tag recette instances
aws ec2 create-tags \
  --resources i-abcdef1234567890 \
  --tags Key=Environment,Value=rct Key=Application,Value=drupal

# Tag production instances
aws ec2 create-tags \
  --resources i-0987654321fedcba \
  --tags Key=Environment,Value=prod Key=Application,Value=drupal
```

## Detailed Configuration

### CodeBuild Environment

#### Build Environment
- **OS**: Amazon Linux 2023
- **Runtime**: PHP 8.2, Node.js 18
- **Compute**: BUILD_GENERAL1_MEDIUM (4 vCPU, 7 GB RAM)
- **Privileges**: Standard (no Docker daemon)

#### Environment Variables
```yaml
PHP_VERSION: "8.2"
NODE_VERSION: "18"
COMPOSER_CACHE_DIR: "/tmp/composer-cache"
DRUPAL_ENV: "build"
```

#### Parameter Store Integration
```yaml
DB_PASSWORD: "/drupal/build/db-password"
SECURITY_CHECKER_TOKEN: "/drupal/build/security-checker-token"
```

### CodeDeploy Configuration

#### Deployment Groups
- **Dev**: `CodeDeployDefault.AllAtOnceHalfAtATime`
- **RCT**: `CodeDeployDefault.OneAtATime`
- **Prod**: `CodeDeployDefault.OneAtATime`

#### Lifecycle Hooks
1. **ApplicationStop**: Stop web services gracefully
2. **BeforeInstall**: Create backups and prepare environment
3. **AfterInstall**: Configure Drupal and run updates
4. **ApplicationStart**: Start web services
5. **ValidateService**: Verify deployment success

### Lambda Functions

#### Backup Automation
```python
# Environment variables required:
BACKUP_BUCKET=your-backup-bucket
RETENTION_DAYS=30
SNS_TOPIC_ARN=arn:aws:sns:region:account:drupal-notifications

# Trigger events:
{
    "environment": "prod",
    "backup_files": true,
    "wait_for_completion": true
}
```

#### Deployment Notifications
```python
# Handles CodePipeline state changes and custom events
# Integrates with Slack, SNS, and email notifications

# Environment variables:
SNS_TOPIC_ARN=arn:aws:sns:region:account:drupal-notifications
SNS_URGENT_TOPIC_ARN=arn:aws:sns:region:account:drupal-urgent
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/YOUR/SLACK/WEBHOOK
```

## Environment-Specific Configurations

### Development Environment
```yaml
Features:
  - Auto-deployment on main branch commits
  - Minimal infrastructure (1 instance, basic RDS)
  - No manual approvals
  - Basic health checks

Configuration:
  - Instance Type: t3.small
  - RDS: db.t3.micro (single AZ)
  - Cache: cache.t3.micro
  - Auto Scaling: 1-2 instances
```

### Recette Environment
```yaml
Features:
  - Manual approval required
  - Database backup before deployment
  - Smoke tests after deployment
  - Load balancer health checks

Configuration:
  - Instance Type: t3.medium
  - RDS: db.t3.small (Multi-AZ)
  - Cache: cache.t3.small
  - Auto Scaling: 1-3 instances
```

### Production Environment
```yaml
Features:
  - Tags-only deployment
  - Multi-step manual approval
  - Critical database backup
  - Comprehensive verification
  - Rollback capability

Configuration:
  - Instance Type: t3.large
  - RDS: db.t3.medium (Multi-AZ + Read Replica)
  - Cache: cache.t3.medium (Multi-AZ)
  - Auto Scaling: 2-6 instances
```

## Security & Best Practices

### IAM Roles & Policies
- **Principle of Least Privilege**: Each service has minimal required permissions
- **Cross-Service Access**: Secure integration between CodePipeline, CodeBuild, CodeDeploy
- **Secrets Management**: Database credentials stored in Secrets Manager
- **Parameter Store**: Non-sensitive configuration in Systems Manager

### Network Security
- **VPC**: Isolated network environment
- **Security Groups**: Restrictive firewall rules
- **Private Subnets**: Database and cache in private subnets
- **NAT Gateway**: Secure outbound internet access

### Data Protection
- **Encryption at Rest**: RDS, ElastiCache, S3 artifacts
- **Encryption in Transit**: HTTPS, TLS for all communications
- **Backup Strategy**: Automated backups with retention policies
- **Access Logging**: CloudTrail for audit compliance

## Monitoring & Troubleshooting

### CloudWatch Integration
```bash
# View CodePipeline logs
aws logs describe-log-groups --log-group-name-prefix /aws/codebuild/

# View CodeBuild logs
aws logs get-log-events \
  --log-group-name /aws/codebuild/drupal-build \
  --log-stream-name latest

# Monitor pipeline execution
aws codepipeline get-pipeline-execution \
  --pipeline-name drupal-pipeline \
  --pipeline-execution-id execution-id
```

### Common Issues & Solutions

#### Build Failures
```bash
# Check CodeBuild logs
aws codebuild batch-get-builds --ids build-id

# Common fixes:
# - Update buildspec.yml PHP/Node versions
# - Check Composer dependencies
# - Verify system package availability
# - Review timeout settings
```

#### Deployment Failures
```bash
# Check CodeDeploy deployment
aws deploy get-deployment --deployment-id deployment-id

# Check deployment logs on instances
ssh ec2-user@instance-ip
sudo tail -f /opt/codedeploy-agent/deployment-root/deployment-logs/codedeploy-agent-deployments.log

# Common fixes:
# - Verify instance tags
# - Check CodeDeploy agent status
# - Review appspec.yml syntax
# - Validate script permissions
```

#### Infrastructure Issues
```bash
# Check CloudFormation stack events
aws cloudformation describe-stack-events --stack-name drupal-infrastructure-dev

# Common fixes:
# - Verify IAM permissions
# - Check resource limits/quotas
# - Review parameter values
# - Validate template syntax
```

## Cost Optimization

### Development Environment
- Use t3.small instances
- Single AZ RDS deployment
- Smaller cache instances
- Schedule stop/start for non-business hours

### Production Environment
- Reserved Instances for predictable workloads
- Spot Instances for development/testing
- S3 Intelligent Tiering for artifacts
- CloudWatch cost monitoring

### Backup Storage
- S3 lifecycle policies for old backups
- Compress backup artifacts
- Cross-region replication for critical data only

## Scaling & Performance

### Auto Scaling Configuration
```yaml
Development:
  Min: 1, Max: 2, Desired: 1
  Scale-out: CPU > 70% for 5 minutes
  Scale-in: CPU < 30% for 15 minutes

Production:
  Min: 2, Max: 6, Desired: 3
  Scale-out: CPU > 60% for 3 minutes
  Scale-in: CPU < 40% for 10 minutes
```

### Database Performance
- Use appropriate instance classes
- Enable Performance Insights
- Configure parameter groups for Drupal
- Implement read replicas for heavy read workloads

### Caching Strategy
- ElastiCache Redis for Drupal cache
- CloudFront CDN for static assets
- Application-level caching optimization

## Backup & Recovery

### Automated Backup Strategy
- **RDS**: Daily automated backups (7-day retention)
- **Files**: Lambda-triggered S3 backup
- **Configuration**: Infrastructure as Code in Git

### Recovery Procedures
```bash
# Database Point-in-Time Recovery
aws rds restore-db-instance-to-point-in-time \
  --source-db-instance-identifier drupal-prod \
  --target-db-instance-identifier drupal-prod-restore \
  --restore-time 2024-01-01T12:00:00Z

# Application Rollback
aws deploy stop-deployment --deployment-id deployment-id
aws deploy create-deployment \
  --application-name drupal-app \
  --deployment-group-name prod-environment \
  --s3-location bucket=artifacts,key=previous-version.zip
```

## Advanced Features

### Blue/Green Deployments
- Modify CodeDeploy configuration for blue/green
- Use Application Load Balancer target group switching
- Implement automated rollback on health check failures

### Multi-Region Setup
- Deploy infrastructure in multiple AWS regions
- Configure Route 53 for DNS failover
- Implement cross-region backup replication

### Container Integration
- Modify for ECS/Fargate deployment
- Use ECR for container image storage
- Implement container-based blue/green deployments

## Support & Maintenance

### Regular Maintenance Tasks
- Update AMIs for security patches
- Review and rotate access keys
- Monitor cost and usage patterns
- Update CodeBuild environments

### Security Updates
- Enable AWS Config for compliance monitoring
- Regular security group audits
- Update Lambda runtime versions
- Review IAM permissions quarterly