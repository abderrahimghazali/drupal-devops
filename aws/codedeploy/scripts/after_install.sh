#!/bin/bash
# CodeDeploy - After Install  
# Configure Drupal, run updates, and prepare for service start

set -e

echo "⚙️  Configuring Drupal installation..."

# Change to Drupal directory
cd /var/www/drupal

# Get environment from EC2 tags or default to dev
ENVIRONMENT=$(curl -s http://169.254.169.254/latest/meta-data/tags/instance/Environment || echo "dev")
echo "Configuring for environment: $ENVIRONMENT"

# Load environment variables
if [ -f ".env" ]; then
    export $(cat .env | grep -v '^#' | xargs)
fi

# Set proper file permissions
echo "Setting file permissions..."
chown -R www-data:www-data /var/www/drupal
find /var/www/drupal -type d -exec chmod 755 {} \;
find /var/www/drupal -type f -exec chmod 644 {} \;

# Create files directory if it doesn't exist
mkdir -p /var/www/drupal/web/sites/default/files
chown -R www-data:www-data /var/www/drupal/web/sites/default/files
chmod 755 /var/www/drupal/web/sites/default/files

# Create private files directory
mkdir -p /var/www/drupal/private-files
chown -R www-data:www-data /var/www/drupal/private-files
chmod 755 /var/www/drupal/private-files

# Set up settings.php
echo "Configuring Drupal settings..."
if [ ! -f "web/sites/default/settings.php" ]; then
    cp web/sites/default/default.settings.php web/sites/default/settings.php
fi

# Append environment-specific settings
cat >> web/sites/default/settings.php << EOF

// Environment-specific settings added by deployment
\$databases['default']['default'] = [
  'database' => '${DB_NAME}',
  'username' => '${DB_USER}',
  'password' => '${DB_PASSWORD}',
  'host' => '${DB_HOST}',
  'port' => '${DB_PORT}',
  'driver' => 'mysql',
  'prefix' => '',
  'collation' => 'utf8mb4_general_ci',
];

// Redis configuration
\$settings['redis.connection']['interface'] = 'PhpRedis';
\$settings['redis.connection']['host'] = '${REDIS_HOST}';
\$settings['redis.connection']['port'] = '${REDIS_PORT}';
\$settings['cache']['default'] = 'cache.backend.redis';

// Hash salt
\$settings['hash_salt'] = '${DRUPAL_HASH_SALT}';

// File paths
\$settings['file_private_path'] = '/var/www/drupal/private-files';

// Environment indicator
\$config['environment_indicator.indicator']['name'] = '${ENVIRONMENT}';

// Trusted host patterns
\$settings['trusted_host_patterns'] = [
  '^${ENVIRONMENT}\.yoursite\.com$',
  '^www\.yoursite\.com$',
];

// Performance settings for production
if ('${ENVIRONMENT}' === 'prod') {
  \$config['system.performance']['cache']['page']['max_age'] = 86400;
  \$config['system.performance']['css']['preprocess'] = TRUE;
  \$config['system.performance']['js']['preprocess'] = TRUE;
  \$config['system.logging']['error_level'] = 'hide';
}

// Development settings
if ('${ENVIRONMENT}' === 'dev') {
  \$config['system.performance']['cache']['page']['max_age'] = 0;
  \$config['system.performance']['css']['preprocess'] = FALSE;
  \$config['system.performance']['js']['preprocess'] = FALSE;
  \$config['system.logging']['error_level'] = 'verbose';
}
EOF

# Install/update Composer dependencies
echo "Installing Composer dependencies..."
composer install --no-dev --optimize-autoloader --no-interaction

# Run Drush commands for database updates and configuration
echo "Running Drush maintenance tasks..."

# Check if Drupal is installed
if vendor/bin/drush status --fields=bootstrap | grep -q "Successful"; then
    echo "Drupal is installed, running updates..."
    
    # Put site in maintenance mode for non-dev environments
    if [ "$ENVIRONMENT" != "dev" ]; then
        echo "Enabling maintenance mode..."
        vendor/bin/drush state:set system.maintenance_mode 1 -y
    fi
    
    # Clear cache before updates
    vendor/bin/drush cache:rebuild
    
    # Run database updates
    echo "Running database updates..."
    vendor/bin/drush updatedb -y
    
    # Import configuration
    echo "Importing configuration..."
    vendor/bin/drush config:import -y || echo "Configuration import completed with warnings"
    
    # Clear cache after updates
    vendor/bin/drush cache:rebuild
    
    # Disable maintenance mode
    if [ "$ENVIRONMENT" != "dev" ]; then
        echo "Disabling maintenance mode..."
        vendor/bin/drush state:set system.maintenance_mode 0 -y
    fi
    
else
    echo "Drupal not installed, running fresh installation..."
    vendor/bin/drush site:install minimal \
        --db-url=mysql://${DB_USER}:${DB_PASSWORD}@${DB_HOST}:${DB_PORT}/${DB_NAME} \
        --site-name="Drupal ${ENVIRONMENT}" \
        --account-name=admin \
        --account-pass=admin123 \
        -y
fi

# Clear all caches one final time
echo "Final cache clear..."
vendor/bin/drush cache:rebuild

# Set final permissions
chmod 644 web/sites/default/settings.php
chown www-data:www-data web/sites/default/settings.php

# Create deployment marker
echo "$(date): Deployment completed for environment $ENVIRONMENT" > /var/www/drupal/deployment.log

echo "✅ Drupal configuration completed successfully"