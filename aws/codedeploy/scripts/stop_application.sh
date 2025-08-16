#!/bin/bash
# CodeDeploy - Stop Application
# Gracefully stop web services before deployment

set -e

echo "🛑 Stopping application services..."

# Stop Apache/Nginx (depending on your setup)
if systemctl is-active --quiet apache2; then
    echo "Stopping Apache2..."
    systemctl stop apache2
elif systemctl is-active --quiet nginx; then
    echo "Stopping Nginx..."
    systemctl stop nginx
    # Also stop PHP-FPM if using Nginx
    if systemctl is-active --quiet php8.2-fpm; then
        systemctl stop php8.2-fpm
    fi
fi

# Stop Redis if running
if systemctl is-active --quiet redis; then
    echo "Stopping Redis..."
    systemctl stop redis
fi

# Clear any existing PHP OpCache
if command -v php >/dev/null 2>&1; then
    echo "Clearing PHP OpCache..."
    php -r "if (function_exists('opcache_reset')) { opcache_reset(); }"
fi

# Remove any temporary files
echo "Cleaning temporary files..."
rm -rf /tmp/drupal-deploy-*

echo "✅ Application services stopped successfully"