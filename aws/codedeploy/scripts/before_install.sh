#!/bin/bash
# CodeDeploy - Before Install
# Prepare environment and backup existing installation

set -e

echo "🔧 Preparing environment for deployment..."

# Get environment from EC2 tags
ENVIRONMENT=$(curl -s http://169.254.169.254/latest/meta-data/tags/instance/Environment || echo "dev")
echo "Deploying to environment: $ENVIRONMENT"

# Create backup directory with timestamp
BACKUP_DIR="/var/backups/drupal/$(date +%Y%m%d_%H%M%S)"
mkdir -p $BACKUP_DIR

# Backup current installation (if exists)
if [ -d "/var/www/drupal" ]; then
    echo "💾 Creating backup of current installation..."
    
    # Backup database
    if [ "$ENVIRONMENT" != "dev" ]; then
        echo "Backing up database..."
        mysqldump -h ${DB_HOST:-localhost} -u ${DB_USER:-drupal} -p${DB_PASSWORD:-drupal} ${DB_NAME:-drupal} > $BACKUP_DIR/database_backup.sql
        gzip $BACKUP_DIR/database_backup.sql
        echo "✅ Database backup created: $BACKUP_DIR/database_backup.sql.gz"
    fi
    
    # Backup files directory
    if [ -d "/var/www/drupal/web/sites/default/files" ]; then
        echo "Backing up files directory..."
        tar -czf $BACKUP_DIR/files_backup.tar.gz -C /var/www/drupal/web/sites/default files/
        echo "✅ Files backup created: $BACKUP_DIR/files_backup.tar.gz"
    fi
    
    # Backup configuration
    if [ -f "/var/www/drupal/web/sites/default/settings.php" ]; then
        echo "Backing up configuration..."
        cp /var/www/drupal/web/sites/default/settings.php $BACKUP_DIR/settings.php.bak
        echo "✅ Settings backup created: $BACKUP_DIR/settings.php.bak"
    fi
fi

# Create/update deployment directory
echo "Preparing deployment directory..."
mkdir -p /var/www/drupal
chown -R www-data:www-data /var/www/drupal

# Install system dependencies if needed
echo "Checking system dependencies..."

# Install PHP 8.2 if not present
if ! php -v | grep -q "PHP 8.2"; then
    echo "Installing PHP 8.2..."
    apt-get update
    apt-get install -y php8.2 php8.2-fpm php8.2-mysql php8.2-xml php8.2-gd php8.2-mbstring php8.2-zip php8.2-intl php8.2-redis php8.2-opcache php8.2-curl
fi

# Install Composer if not present
if ! command -v composer >/dev/null 2>&1; then
    echo "Installing Composer..."
    curl -sS https://getcomposer.org/installer | php
    mv composer.phar /usr/local/bin/composer
    chmod +x /usr/local/bin/composer
fi

# Install Drush globally if not present
if ! command -v drush >/dev/null 2>&1; then
    echo "Installing Drush..."
    composer global require drush/drush
    export PATH="$HOME/.composer/vendor/bin:$PATH"
fi

# Set up environment variables file
echo "Setting up environment configuration..."
cat > /var/www/drupal/.env << EOF
# Environment: $ENVIRONMENT
DB_HOST=${DB_HOST:-localhost}
DB_NAME=${DB_NAME:-drupal}
DB_USER=${DB_USER:-drupal}
DB_PASSWORD=${DB_PASSWORD:-drupal}
DB_PORT=${DB_PORT:-3306}

REDIS_HOST=${REDIS_HOST:-localhost}
REDIS_PORT=${REDIS_PORT:-6379}

DRUPAL_HASH_SALT=${DRUPAL_HASH_SALT:-$(openssl rand -base64 32)}
ENVIRONMENT=$ENVIRONMENT
EOF

# Clean up any old deployment artifacts
echo "Cleaning previous deployment artifacts..."
rm -rf /tmp/drupal-deploy-*

echo "✅ Environment preparation completed"