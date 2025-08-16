#!/bin/bash
# CodeDeploy - Start Application
# Start web services and verify they're running

set -e

echo "🚀 Starting application services..."

# Get environment
ENVIRONMENT=$(curl -s http://169.254.169.254/latest/meta-data/tags/instance/Environment || echo "dev")

# Start Redis first (if not running)
if systemctl is-enabled redis >/dev/null 2>&1; then
    if ! systemctl is-active --quiet redis; then
        echo "Starting Redis..."
        systemctl start redis
        sleep 2
        systemctl status redis --no-pager
    fi
fi

# Start MySQL (if local)
if systemctl is-enabled mysql >/dev/null 2>&1; then
    if ! systemctl is-active --quiet mysql; then
        echo "Starting MySQL..."
        systemctl start mysql
        sleep 3
    fi
fi

# Start PHP-FPM
if systemctl is-enabled php8.2-fpm >/dev/null 2>&1; then
    echo "Starting PHP-FPM..."
    systemctl start php8.2-fpm
    sleep 2
    systemctl status php8.2-fpm --no-pager
fi

# Start web server (Apache or Nginx)
if systemctl is-enabled apache2 >/dev/null 2>&1; then
    echo "Starting Apache2..."
    # Test Apache configuration first
    apache2ctl configtest
    systemctl start apache2
    sleep 3
    systemctl status apache2 --no-pager
    
elif systemctl is-enabled nginx >/dev/null 2>&1; then
    echo "Starting Nginx..."
    # Test Nginx configuration first
    nginx -t
    systemctl start nginx
    sleep 3
    systemctl status nginx --no-pager
fi

# Warm up OpCache and application
echo "Warming up application..."
cd /var/www/drupal

# Clear and warm up OpCache
if command -v php >/dev/null 2>&1; then
    php -r "if (function_exists('opcache_reset')) { opcache_reset(); echo 'OpCache cleared\n'; }"
fi

# Warm up Drupal cache
vendor/bin/drush cache:rebuild

# Pre-warm critical pages (background process)
{
    sleep 10
    echo "Pre-warming critical pages..."
    
    # Determine the site URL based on environment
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
    
    # Warm up pages (non-blocking)
    curl -s -o /dev/null "$SITE_URL/" || echo "Homepage warm-up completed"
    curl -s -o /dev/null "$SITE_URL/user/login" || echo "Login page warm-up completed"
    
    echo "Page warm-up completed"
} &

# Enable services to start on boot
echo "Enabling services for auto-start..."
if systemctl is-enabled php8.2-fpm >/dev/null 2>&1; then
    systemctl enable php8.2-fpm
fi

if systemctl is-enabled apache2 >/dev/null 2>&1; then
    systemctl enable apache2
elif systemctl is-enabled nginx >/dev/null 2>&1; then
    systemctl enable nginx
fi

if systemctl is-enabled redis >/dev/null 2>&1; then
    systemctl enable redis
fi

# Log startup completion
echo "$(date): Application services started successfully for environment $ENVIRONMENT" >> /var/www/drupal/deployment.log

echo "✅ Application services started successfully"
echo "🌐 Site should be accessible at the configured URL"