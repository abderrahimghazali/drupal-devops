import json
import boto3
import os
from datetime import datetime, timedelta
from typing import Dict, Any

def lambda_handler(event: Dict[str, Any], context: Any) -> Dict[str, Any]:
    """
    Lambda function to automate Drupal database and file backups
    Triggered before RCT/PROD deployments or on schedule
    """
    
    # Initialize AWS clients
    rds = boto3.client('rds')
    s3 = boto3.client('s3')
    ssm = boto3.client('ssm')
    
    # Get environment variables
    environment = event.get('environment', os.environ.get('ENVIRONMENT', 'dev'))
    backup_bucket = os.environ.get('BACKUP_BUCKET')
    retention_days = int(os.environ.get('RETENTION_DAYS', '30'))
    
    try:
        # Get database identifier from SSM Parameter Store
        db_identifier = ssm.get_parameter(
            Name=f'/drupal/{environment}/db-identifier'
        )['Parameter']['Value']
        
        # Create timestamp for backup naming
        timestamp = datetime.now().strftime('%Y%m%d_%H%M%S')
        
        # Create RDS snapshot
        snapshot_id = f"{db_identifier}-backup-{timestamp}"
        
        print(f"Creating RDS snapshot: {snapshot_id}")
        rds.create_db_snapshot(
            DBSnapshotIdentifier=snapshot_id,
            DBInstanceIdentifier=db_identifier,
            Tags=[
                {'Key': 'Environment', 'Value': environment},
                {'Key': 'BackupType', 'Value': 'automated'},
                {'Key': 'CreatedBy', 'Value': 'lambda-backup'},
                {'Key': 'RetainUntil', 'Value': (datetime.now() + timedelta(days=retention_days)).isoformat()}
            ]
        )
        
        # Wait for snapshot to be available (for critical deployments)
        if event.get('wait_for_completion', False):
            print("Waiting for snapshot completion...")
            waiter = rds.get_waiter('db_snapshot_completed')
            waiter.wait(
                DBSnapshotIdentifier=snapshot_id,
                WaiterConfig={'Delay': 30, 'MaxAttempts': 60}
            )
        
        # Backup Drupal files to S3 (if file server details provided)
        files_backup_key = None
        if event.get('backup_files', True):
            files_backup_key = backup_drupal_files(
                s3, backup_bucket, environment, timestamp
            )
        
        # Clean up old backups
        cleanup_old_backups(rds, s3, backup_bucket, environment, retention_days)
        
        # Prepare response
        response = {
            'statusCode': 200,
            'body': json.dumps({
                'message': 'Backup completed successfully',
                'environment': environment,
                'snapshot_id': snapshot_id,
                'files_backup': files_backup_key,
                'timestamp': timestamp
            })
        }
        
        print(f"Backup completed successfully: {snapshot_id}")
        return response
        
    except Exception as e:
        print(f"Backup failed: {str(e)}")
        
        # Send failure notification
        send_notification(
            f"❌ Backup failed for {environment}",
            f"Error: {str(e)}\nEnvironment: {environment}\nTimestamp: {datetime.now().isoformat()}"
        )
        
        return {
            'statusCode': 500,
            'body': json.dumps({
                'error': str(e),
                'environment': environment
            })
        }

def backup_drupal_files(s3, backup_bucket: str, environment: str, timestamp: str) -> str:
    """
    Backup Drupal files directory to S3
    This would typically involve copying from the EC2 instance or EFS
    """
    try:
        # This is a placeholder - in real implementation, you would:
        # 1. Connect to EC2 instance via SSM
        # 2. Create tar.gz of /var/www/drupal/web/sites/default/files
        # 3. Upload to S3
        
        files_backup_key = f"drupal-backups/{environment}/files/files-backup-{timestamp}.tar.gz"
        
        print(f"Files backup would be created at: s3://{backup_bucket}/{files_backup_key}")
        
        # Placeholder for actual file backup logic
        # In production, this would execute SSM commands on target instances
        
        return files_backup_key
        
    except Exception as e:
        print(f"Files backup failed: {str(e)}")
        raise

def cleanup_old_backups(rds, s3, backup_bucket: str, environment: str, retention_days: int):
    """
    Clean up old backups beyond retention period
    """
    cutoff_date = datetime.now() - timedelta(days=retention_days)
    
    try:
        # Clean up old RDS snapshots
        snapshots = rds.describe_db_snapshots(
            SnapshotType='manual',
            MaxRecords=100
        )['DBSnapshots']
        
        for snapshot in snapshots:
            if (snapshot['DBSnapshotIdentifier'].startswith(f"drupal-{environment}") and
                snapshot['SnapshotCreateTime'].replace(tzinfo=None) < cutoff_date):
                
                print(f"Deleting old snapshot: {snapshot['DBSnapshotIdentifier']}")
                rds.delete_db_snapshot(
                    DBSnapshotIdentifier=snapshot['DBSnapshotIdentifier']
                )
        
        # Clean up old S3 files backups
        if backup_bucket:
            response = s3.list_objects_v2(
                Bucket=backup_bucket,
                Prefix=f"drupal-backups/{environment}/files/"
            )
            
            for obj in response.get('Contents', []):
                if obj['LastModified'].replace(tzinfo=None) < cutoff_date:
                    print(f"Deleting old file backup: {obj['Key']}")
                    s3.delete_object(Bucket=backup_bucket, Key=obj['Key'])
                    
    except Exception as e:
        print(f"Cleanup warning: {str(e)}")
        # Don't fail the backup if cleanup fails

def send_notification(subject: str, message: str):
    """
    Send notification via SNS
    """
    try:
        sns = boto3.client('sns')
        topic_arn = os.environ.get('SNS_TOPIC_ARN')
        
        if topic_arn:
            sns.publish(
                TopicArn=topic_arn,
                Subject=subject,
                Message=message
            )
    except Exception as e:
        print(f"Notification failed: {str(e)}")

# Test handler for local development
if __name__ == "__main__":
    test_event = {
        'environment': 'dev',
        'backup_files': True,
        'wait_for_completion': False
    }
    
    test_context = type('Context', (), {
        'function_name': 'test-backup-function',
        'memory_limit_in_mb': 128,
        'invoked_function_arn': 'arn:aws:lambda:us-east-1:123456789012:function:test',
        'aws_request_id': 'test-request-id'
    })()
    
    result = lambda_handler(test_event, test_context)
    print(json.dumps(result, indent=2))