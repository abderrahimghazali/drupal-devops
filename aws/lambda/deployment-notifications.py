import json
import boto3
import os
from datetime import datetime
from typing import Dict, Any, Optional

def lambda_handler(event: Dict[str, Any], context: Any) -> Dict[str, Any]:
    """
    Lambda function to send deployment notifications
    Integrates with CodePipeline state changes and custom deployment events
    """
    
    try:
        # Parse the event source
        event_source = event.get('source', 'custom')
        
        if event_source == 'aws.codepipeline':
            return handle_codepipeline_event(event)
        else:
            return handle_custom_event(event)
            
    except Exception as e:
        print(f"Notification handler failed: {str(e)}")
        return {
            'statusCode': 500,
            'body': json.dumps({'error': str(e)})
        }

def handle_codepipeline_event(event: Dict[str, Any]) -> Dict[str, Any]:
    """
    Handle CodePipeline state change events
    """
    detail = event.get('detail', {})
    pipeline = detail.get('pipeline', 'unknown')
    state = detail.get('state', 'unknown')
    execution_id = detail.get('execution-id', 'unknown')
    
    # Determine environment from pipeline name
    environment = extract_environment_from_pipeline(pipeline)
    
    # Get stage information if available
    stage = detail.get('stage', 'unknown')
    action = detail.get('action-name', 'unknown')
    
    # Format notification based on state
    if state == 'SUCCEEDED':
        if 'Deploy' in stage:
            send_deployment_success_notification(environment, pipeline, stage, execution_id)
        else:
            send_stage_success_notification(pipeline, stage, execution_id)
    elif state == 'FAILED':
        send_deployment_failure_notification(environment, pipeline, stage, execution_id, detail)
    elif state == 'STARTED':
        if 'Deploy' in stage and environment in ['rct', 'prod']:
            send_deployment_started_notification(environment, pipeline, stage, execution_id)
    
    return {
        'statusCode': 200,
        'body': json.dumps({'message': 'CodePipeline notification sent'})
    }

def handle_custom_event(event: Dict[str, Any]) -> Dict[str, Any]:
    """
    Handle custom deployment events
    """
    notification_type = event.get('type', 'info')
    environment = event.get('environment', 'unknown')
    message = event.get('message', 'Custom deployment notification')
    
    if notification_type == 'backup_completed':
        send_backup_notification(environment, event.get('details', {}))
    elif notification_type == 'deployment_approved':
        send_approval_notification(environment, event.get('approver', 'unknown'))
    elif notification_type == 'health_check_failed':
        send_health_check_notification(environment, event.get('details', {}))
    else:
        send_generic_notification(message, event.get('details', {}))
    
    return {
        'statusCode': 200,
        'body': json.dumps({'message': 'Custom notification sent'})
    }

def send_deployment_success_notification(environment: str, pipeline: str, stage: str, execution_id: str):
    """
    Send notification for successful deployment
    """
    emoji = get_environment_emoji(environment)
    color = get_environment_color(environment)
    
    subject = f"{emoji} Deployment Successful - {environment.upper()}"
    
    message = f"""
🎉 Deployment completed successfully!

Environment: {environment.upper()}
Pipeline: {pipeline}
Stage: {stage}
Execution ID: {execution_id}
Timestamp: {datetime.now().strftime('%Y-%m-%d %H:%M:%S UTC')}

{get_environment_urls(environment)}

Status: ✅ SUCCESS
"""
    
    # Send to multiple channels
    send_sns_notification(subject, message)
    send_slack_notification(subject, message, color, environment)

def send_deployment_failure_notification(environment: str, pipeline: str, stage: str, execution_id: str, details: Dict):
    """
    Send notification for failed deployment
    """
    subject = f"❌ Deployment Failed - {environment.upper()}"
    
    reason = details.get('failure-reason', 'Unknown error')
    
    message = f"""
🚨 DEPLOYMENT FAILURE ALERT

Environment: {environment.upper()}
Pipeline: {pipeline}
Stage: {stage}
Execution ID: {execution_id}
Timestamp: {datetime.now().strftime('%Y-%m-%d %H:%M:%S UTC')}

Failure Reason: {reason}

Action Required:
1. Check CloudWatch logs for detailed error information
2. Review CodePipeline execution history
3. Verify infrastructure and application health
4. Contact DevOps team if assistance needed

AWS Console: https://console.aws.amazon.com/codesuite/codepipeline/pipelines/{pipeline}/view

Status: ❌ FAILED
"""
    
    # Send urgent notifications
    send_sns_notification(subject, message, urgent=True)
    send_slack_notification(subject, message, 'danger', environment, urgent=True)

def send_deployment_started_notification(environment: str, pipeline: str, stage: str, execution_id: str):
    """
    Send notification when critical deployment starts
    """
    emoji = get_environment_emoji(environment)
    
    subject = f"{emoji} Deployment Started - {environment.upper()}"
    
    message = f"""
🚀 Deployment in progress...

Environment: {environment.upper()}
Pipeline: {pipeline}
Stage: {stage}
Execution ID: {execution_id}
Started: {datetime.now().strftime('%Y-%m-%d %H:%M:%S UTC')}

This deployment requires manual approval and will include:
- Database backup
- Application deployment
- Health checks and validation

Monitor progress: https://console.aws.amazon.com/codesuite/codepipeline/pipelines/{pipeline}/view

Status: 🔄 IN PROGRESS
"""
    
    send_slack_notification(subject, message, 'warning', environment)

def send_backup_notification(environment: str, details: Dict):
    """
    Send notification for backup completion
    """
    subject = f"💾 Backup Completed - {environment.upper()}"
    
    snapshot_id = details.get('snapshot_id', 'unknown')
    files_backup = details.get('files_backup', 'N/A')
    
    message = f"""
✅ Backup completed successfully

Environment: {environment.upper()}
Database Snapshot: {snapshot_id}
Files Backup: {files_backup}
Timestamp: {datetime.now().strftime('%Y-%m-%d %H:%M:%S UTC')}

The backup is ready for deployment rollback if needed.
"""
    
    send_slack_notification(subject, message, 'good', environment)

def send_sns_notification(subject: str, message: str, urgent: bool = False):
    """
    Send notification via Amazon SNS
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
            
        # Send to urgent topic if critical
        if urgent:
            urgent_topic_arn = os.environ.get('SNS_URGENT_TOPIC_ARN')
            if urgent_topic_arn:
                sns.publish(
                    TopicArn=urgent_topic_arn,
                    Subject=f"🚨 URGENT: {subject}",
                    Message=message
                )
                
    except Exception as e:
        print(f"SNS notification failed: {str(e)}")

def send_slack_notification(subject: str, message: str, color: str, environment: str, urgent: bool = False):
    """
    Send notification to Slack webhook
    """
    try:
        import urllib3
        
        webhook_url = os.environ.get('SLACK_WEBHOOK_URL')
        if not webhook_url:
            return
            
        # Format message for Slack
        slack_payload = {
            "text": subject,
            "attachments": [
                {
                    "color": color,
                    "fields": [
                        {
                            "title": "Environment",
                            "value": environment.upper(),
                            "short": True
                        },
                        {
                            "title": "Details",
                            "value": message,
                            "short": False
                        }
                    ],
                    "footer": "AWS CodePipeline",
                    "ts": int(datetime.now().timestamp())
                }
            ]
        }
        
        if urgent:
            slack_payload["text"] = f"<!channel> {subject}"
        
        http = urllib3.PoolManager()
        response = http.request(
            'POST',
            webhook_url,
            body=json.dumps(slack_payload),
            headers={'Content-Type': 'application/json'}
        )
        
    except Exception as e:
        print(f"Slack notification failed: {str(e)}")

def extract_environment_from_pipeline(pipeline_name: str) -> str:
    """
    Extract environment from pipeline name
    """
    pipeline_lower = pipeline_name.lower()
    if 'prod' in pipeline_lower:
        return 'prod'
    elif 'rct' in pipeline_lower or 'staging' in pipeline_lower:
        return 'rct'
    elif 'dev' in pipeline_lower:
        return 'dev'
    else:
        return 'unknown'

def get_environment_emoji(environment: str) -> str:
    """
    Get emoji for environment
    """
    emoji_map = {
        'dev': '🔧',
        'rct': '🧪',
        'prod': '🚀',
        'unknown': '❓'
    }
    return emoji_map.get(environment, '❓')

def get_environment_color(environment: str) -> str:
    """
    Get color for environment notifications
    """
    color_map = {
        'dev': 'good',
        'rct': 'warning',
        'prod': '#ff5722',
        'unknown': '#9e9e9e'
    }
    return color_map.get(environment, '#9e9e9e')

def get_environment_urls(environment: str) -> str:
    """
    Get environment URLs
    """
    url_map = {
        'dev': 'https://dev.yoursite.com',
        'rct': 'https://rct.yoursite.com',
        'prod': 'https://www.yoursite.com'
    }
    
    url = url_map.get(environment)
    if url:
        return f"Site URL: {url}"
    else:
        return "Site URL: Not configured"

def send_generic_notification(message: str, details: Dict):
    """
    Send generic notification
    """
    subject = "Drupal Deployment Notification"
    
    formatted_message = f"""
{message}

Details: {json.dumps(details, indent=2)}
Timestamp: {datetime.now().strftime('%Y-%m-%d %H:%M:%S UTC')}
"""
    
    send_sns_notification(subject, formatted_message)