#!/bin/bash
# CodeDeploy - Validate Service
# Verify deployment success and application health

set -e

echo "🔍 Validating deployment and service health..."

# Get environment
ENVIRONMENT=$(curl -s http://169.254.169.254/latest/meta-data/tags/instance/Environment || echo "dev")

# Determine site URL based on environment
case $ENVIRONMENT in
    "prod")
        SITE_URL="https://www.yoursite.com"
        ;;
    "rct") 
        SITE_URL="https://rct.yoursite.com"
        ;;
    "dev")
        SITE_URL="https://dev.yoursite.com"
        ;;
    *)
        SITE_URL="http://localhost"
        ;;
esac

echo "Validating environment: $ENVIRONMENT"
echo "Site URL: $SITE_URL"

# Check if services are running
echo "Checking service status..."

# Check PHP-FPM
if systemctl is-enabled php8.2-fpm >/dev/null 2>&1; then
    if systemctl is-active --quiet php8.2-fpm; then
        echo "✅ PHP-FPM is running"
    else
        echo "❌ PHP-FPM is not running"
        exit 1
    fi
fi

# Check web server
if systemctl is-enabled apache2 >/dev/null 2>&1; then
    if systemctl is-active --quiet apache2; then
        echo "✅ Apache2 is running"
    else
        echo "❌ Apache2 is not running" 
        exit 1
    fi
elif systemctl is-enabled nginx >/dev/null 2>&1; then
    if systemctl is-active --quiet nginx; then
        echo "✅ Nginx is running"
    else
        echo "❌ Nginx is not running"
        exit 1
    fi
fi

# Check Redis (if configured)
if systemctl is-enabled redis >/dev/null 2>&1; then
    if systemctl is-active --quiet redis; then
        echo "✅ Redis is running"
    else
        echo "⚠️  Redis is not running (may not be required)"
    fi
fi

# Check MySQL connectivity (if local)
if command -v mysql >/dev/null 2>&1; then
    if mysql -h ${DB_HOST:-localhost} -u ${DB_USER:-drupal} -p${DB_PASSWORD:-drupal} -e "SELECT 1;" >/dev/null 2>&1; then
        echo "✅ Database connection successful"
    else
        echo "❌ Database connection failed"
        exit 1
    fi
fi

# Test Drupal application
echo "Testing Drupal application..."
cd /var/www/drupal

# Check Drupal status via Drush
if vendor/bin/drush status --fields=bootstrap | grep -q "Successful"; then
    echo "✅ Drupal bootstrap successful"
else
    echo "❌ Drupal bootstrap failed"
    exit 1
fi

# Check database connectivity via Drush
if vendor/bin/drush status --fields=db-status | grep -q "Connected"; then
    echo "✅ Drupal database connection successful"
else
    echo "❌ Drupal database connection failed"
    exit 1
fi

# HTTP health checks
echo "Performing HTTP health checks..."

# Test homepage
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" "$SITE_URL/" || echo "000")
if [ "$HTTP_CODE" = "200" ]; then
    echo "✅ Homepage accessible (HTTP $HTTP_CODE)"
else
    echo "❌ Homepage failed (HTTP $HTTP_CODE)"
    exit 1
fi

# Test login page
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" "$SITE_URL/user/login" || echo "000")
if [ "$HTTP_CODE" = "200" ]; then
    echo "✅ Login page accessible (HTTP $HTTP_CODE)"
else
    echo "❌ Login page failed (HTTP $HTTP_CODE)"
    exit 1
fi

# Test admin page (should redirect to login)
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" "$SITE_URL/admin" || echo "000")
if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ] || [ "$HTTP_CODE" = "303" ]; then
    echo "✅ Admin area accessible (HTTP $HTTP_CODE)"
else
    echo "❌ Admin area failed (HTTP $HTTP_CODE)"
    exit 1
fi

# Check for PHP errors in logs (last 10 lines)
echo "Checking for recent PHP errors..."
if [ -f "/var/log/php8.2-fpm.log" ]; then
    if tail -10 /var/log/php8.2-fpm.log | grep -i "fatal\|error" >/dev/null; then
        echo "⚠️  Recent PHP errors found in logs"
        tail -5 /var/log/php8.2-fpm.log | grep -i "fatal\|error" || true
    else
        echo "✅ No recent PHP errors found"
    fi
fi

# Check Drupal watchdog for critical errors
echo "Checking Drupal logs for critical errors..."
CRITICAL_ERRORS=$(vendor/bin/drush watchdog:show --severity=emergency,alert,critical --count=5 --format=json 2>/dev/null | jq length 2>/dev/null || echo "0")
if [ "$CRITICAL_ERRORS" -gt 0 ]; then
    echo "⚠️  Found $CRITICAL_ERRORS critical Drupal errors"
    vendor/bin/drush watchdog:show --severity=emergency,alert,critical --count=3 || true
else
    echo "✅ No critical Drupal errors found"
fi

# Performance check
echo "Performing basic performance check..."
RESPONSE_TIME=$(curl -s -o /dev/null -w "%{time_total}" "$SITE_URL/" || echo "999")
RESPONSE_TIME_MS=$(echo "$RESPONSE_TIME * 1000" | bc 2>/dev/null || echo "999")

if [ "$(echo "$RESPONSE_TIME < 5" | bc 2>/dev/null || echo 0)" = "1" ]; then
    echo "✅ Response time acceptable: ${RESPONSE_TIME_MS}ms"
else
    echo "⚠️  Slow response time: ${RESPONSE_TIME_MS}ms"
fi

# Check disk space
echo "Checking disk space..."
DISK_USAGE=$(df /var/www/drupal | tail -1 | awk '{print $5}' | sed 's/%//')
if [ "$DISK_USAGE" -lt 80 ]; then
    echo "✅ Disk space OK: ${DISK_USAGE}% used"
else
    echo "⚠️  Low disk space: ${DISK_USAGE}% used"
fi

# Final validation summary
echo ""
echo "🎉 DEPLOYMENT VALIDATION SUMMARY"
echo "================================"
echo "Environment: $ENVIRONMENT"
echo "Site URL: $SITE_URL"
echo "Timestamp: $(date)"
echo "Services: ✅ Running"
echo "Database: ✅ Connected"
echo "HTTP Tests: ✅ Passed"
echo "Response Time: ${RESPONSE_TIME_MS}ms"
echo "Disk Usage: ${DISK_USAGE}%"

# Log validation results
echo "$(date): Deployment validation successful for environment $ENVIRONMENT" >> /var/www/drupal/deployment.log

echo ""
echo "✅ Deployment validation completed successfully!"
echo "🌐 Site is ready at: $SITE_URL"