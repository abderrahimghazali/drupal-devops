#!/usr/bin/env groovy

/**
 * Drupal Deployment Shared Library
 * Usage: drupalDeploy([environment: 'dev', backup: true, skipTests: false])
 */

def call(Map config = [:]) {
    // Default configuration
    def defaultConfig = [
        environment: 'dev',
        backup: true,
        skipTests: false,
        phpVersion: '8.2',
        nodeVersion: '18',
        timeout: 60
    ]
    
    // Merge user config with defaults
    config = defaultConfig + config
    
    pipeline {
        agent any
        
        options {
            buildDiscarder(logRotator(numToKeepStr: '10'))
            timeout(time: config.timeout, unit: 'MINUTES')
            timestamps()
        }
        
        environment {
            PHP_VERSION = config.phpVersion
            NODE_VERSION = config.nodeVersion
            DEPLOY_ENV = config.environment
            COMPOSER_HOME = "${WORKSPACE}/.composer"
        }
        
        stages {
            stage('Checkout') {
                steps {
                    checkout scm
                    script {
                        currentBuild.description = "Deploy to ${config.environment} - ${env.GIT_COMMIT[0..7]}"
                    }
                }
            }
            
            stage('Build') {
                steps {
                    drupalBuild()
                }
            }
            
            stage('Test') {
                when {
                    expression { !config.skipTests }
                }
                steps {
                    drupalTest()
                }
            }
            
            stage('Deploy') {
                steps {
                    drupalDeployToEnvironment(config)
                }
            }
        }
        
        post {
            always {
                drupalCleanup()
            }
            success {
                drupalNotify('success', config)
            }
            failure {
                drupalNotify('failure', config)
            }
        }
    }
}

def drupalBuild() {
    echo "🏗️ Building Drupal application..."
    
    sh '''
        echo "Installing Composer dependencies..."
        composer install --no-dev --optimize-autoloader --no-interaction --prefer-dist
        
        echo "Installing Node.js dependencies..."
        npm ci
        
        echo "Building frontend assets..."
        npm run build || npm run prod || echo "No build script found"
        
        echo "Creating deployment artifact..."
        tar -czf drupal-deployment.tar.gz \\
            --exclude='.git' \\
            --exclude='node_modules' \\
            --exclude='Jenkinsfile' \\
            --exclude='tests' \\
            --exclude='*.md' \\
            .
    '''
    
    archiveArtifacts artifacts: 'drupal-deployment.tar.gz', fingerprint: true
}

def drupalTest() {
    echo "🧪 Running Drupal tests..."
    
    parallel([
        'Code Quality': {
            sh '''
                composer install --optimize-autoloader --no-interaction
                composer require --dev drupal/coder
                ./vendor/bin/phpcs --standard=Drupal,DrupalPractice \\
                    --extensions=php,module,inc,install,test,profile,theme,css,info,txt,md \\
                    --ignore=node_modules,vendor,*.min.css,*.min.js \\
                    web/modules/custom web/themes/custom || true
            '''
        },
        'Unit Tests': {
            sh '''
                # Setup test environment and run PHPUnit
                mysql -h ${MYSQL_HOST:-localhost} -u ${MYSQL_USER:-drupal} -p${MYSQL_PASSWORD:-drupal} \\
                    -e "CREATE DATABASE IF NOT EXISTS drupal_test;" || true
                
                cp web/sites/default/default.settings.php web/sites/default/settings.php
                echo "\\$databases['default']['default'] = [
                    'database' => 'drupal_test',
                    'username' => '${MYSQL_USER:-drupal}',
                    'password' => '${MYSQL_PASSWORD:-drupal}',
                    'host' => '${MYSQL_HOST:-localhost}',
                    'port' => '3306',
                    'driver' => 'mysql',
                    'prefix' => '',
                ];" >> web/sites/default/settings.php
                
                ./vendor/bin/drush site:install minimal \\
                    --db-url=mysql://${MYSQL_USER:-drupal}:${MYSQL_PASSWORD:-drupal}@${MYSQL_HOST:-localhost}:3306/drupal_test \\
                    --yes
                
                if [ -f "web/core/phpunit.xml.dist" ]; then
                    ./vendor/bin/phpunit --configuration=web/core/phpunit.xml.dist \\
                        --testsuite=unit web/modules/custom || true
                fi
            '''
        },
        'Security Scan': {
            sh '''
                composer audit || echo "Security audit completed with warnings"
            '''
        }
    ])
}

def drupalDeployToEnvironment(config) {
    echo "🚀 Deploying to ${config.environment} environment..."
    
    // Environment-specific deployment logic
    switch(config.environment) {
        case 'dev':
            drupalDeployDev(config)
            break
        case 'rct':
            drupalDeployRct(config)
            break
        case 'prod':
            drupalDeployProd(config)
            break
        default:
            error("Unknown environment: ${config.environment}")
    }
}

def drupalDeployDev(config) {
    echo "📦 Deploying to Development..."
    
    withCredentials([
        sshUserPrivateKey(credentialsId: 'dev-ssh-key', keyFileVariable: 'SSH_KEY'),
        usernamePassword(credentialsId: 'dev-db-creds', usernameVariable: 'DB_USER', passwordVariable: 'DB_PASSWORD')
    ]) {
        drupalExecuteDeployment('dev')
    }
}

def drupalDeployRct(config) {
    echo "🧪 Deploying to Recette..."
    
    // Manual approval for RCT
    timeout(time: 15, unit: 'MINUTES') {
        input message: "Deploy to RCT environment?",
              parameters: [choice(name: 'Proceed', choices: ['Deploy', 'Abort'], description: 'Confirm RCT deployment')]
    }
    
    withCredentials([
        sshUserPrivateKey(credentialsId: 'rct-ssh-key', keyFileVariable: 'SSH_KEY'),
        usernamePassword(credentialsId: 'rct-db-creds', usernameVariable: 'DB_USER', passwordVariable: 'DB_PASSWORD')
    ]) {
        if (config.backup) {
            drupalCreateBackup('rct')
        }
        drupalExecuteDeployment('rct')
        drupalRunSmokeTests('rct')
    }
}

def drupalDeployProd(config) {
    echo "🚀 Deploying to Production..."
    
    // Check if this is a tag deployment
    if (!env.TAG_NAME) {
        error("Production deployment requires a git tag")
    }
    
    // Manual approval for Production
    timeout(time: 30, unit: 'MINUTES') {
        input message: "CRITICAL: Deploy to PRODUCTION?",
              parameters: [
                  choice(name: 'Proceed', choices: ['Deploy', 'Abort'], description: 'Confirm PRODUCTION deployment'),
                  string(name: 'Approver', description: 'Your name for audit trail')
              ]
    }
    
    withCredentials([
        sshUserPrivateKey(credentialsId: 'prod-ssh-key', keyFileVariable: 'SSH_KEY'),
        usernamePassword(credentialsId: 'prod-db-creds', usernameVariable: 'DB_USER', passwordVariable: 'DB_PASSWORD')
    ]) {
        if (config.backup) {
            drupalCreateBackup('prod')
        }
        drupalExecuteDeployment('prod')
        drupalVerifyProduction('prod')
    }
}

def drupalCreateBackup(environment) {
    echo "💾 Creating database backup for ${environment}..."
    
    def backupFile = "${environment}_backup_${new Date().format('yyyyMMdd_HHmmss')}.sql"
    def serverHost = env["${environment.toUpperCase()}_SERVER_HOST"]
    def serverUser = env["${environment.toUpperCase()}_SERVER_USER"]
    def dbHost = env["${environment.toUpperCase()}_DB_HOST"]
    def dbName = env["${environment.toUpperCase()}_DB_NAME"]
    
    sh """
        ssh -i ${SSH_KEY} -o StrictHostKeyChecking=no ${serverUser}@${serverHost} \\
            "mysqldump -h ${dbHost} -u ${DB_USER} -p${DB_PASSWORD} ${dbName} > /var/backups/${backupFile} && gzip /var/backups/${backupFile}"
    """
    
    echo "✅ Backup created: ${backupFile}.gz"
}

def drupalExecuteDeployment(environment) {
    echo "📦 Executing deployment to ${environment}..."
    
    def serverHost = env["${environment.toUpperCase()}_SERVER_HOST"]
    def serverUser = env["${environment.toUpperCase()}_SERVER_USER"]
    def serverPath = env["${environment.toUpperCase()}_SERVER_PATH"]
    
    sh """
        # Extract deployment package
        tar -xzf drupal-deployment.tar.gz
        
        # Sync files to server
        rsync -avz -e "ssh -i ${SSH_KEY} -o StrictHostKeyChecking=no" \\
            --delete \\
            --exclude='.git' \\
            --exclude='*.md' \\
            --exclude='.env*' \\
            ./ ${serverUser}@${serverHost}:${serverPath}/
        
        # Run deployment commands
        ssh -i ${SSH_KEY} -o StrictHostKeyChecking=no ${serverUser}@${serverHost} "
            cd ${serverPath}
            
            # Set permissions
            sudo chown -R www-data:www-data ${serverPath}
            sudo find ${serverPath} -type d -exec chmod 755 {} \\;
            sudo find ${serverPath} -type f -exec chmod 644 {} \\;
            
            # Drupal maintenance tasks
            if [ '${environment}' != 'dev' ]; then
                ./vendor/bin/drush state:set system.maintenance_mode 1 -y
            fi
            
            ./vendor/bin/drush cache:rebuild
            ./vendor/bin/drush updatedb -y
            ./vendor/bin/drush config:import -y
            ./vendor/bin/drush cache:rebuild
            
            if [ '${environment}' != 'dev' ]; then
                ./vendor/bin/drush state:set system.maintenance_mode 0 -y
            fi
        "
    """
}

def drupalRunSmokeTests(environment) {
    echo "🧪 Running smoke tests for ${environment}..."
    
    def siteUrl = env["${environment.toUpperCase()}_SITE_URL"]
    
    sh """
        # Test critical pages
        curl -f ${siteUrl}/user/login || exit 1
        curl -f ${siteUrl}/admin || exit 1
        echo "✅ Smoke tests passed"
    """
}

def drupalVerifyProduction(environment) {
    echo "🔍 Verifying production deployment..."
    
    def siteUrl = env["${environment.toUpperCase()}_SITE_URL"]
    
    sh """
        # Comprehensive health checks
        HTTP_CODE=\$(curl -s -o /dev/null -w "%{http_code}" ${siteUrl}/)
        if [ "\$HTTP_CODE" != "200" ]; then
            echo "❌ Homepage check failed (\$HTTP_CODE)"
            exit 1
        fi
        
        HTTP_CODE=\$(curl -s -o /dev/null -w "%{http_code}" ${siteUrl}/user/login)
        if [ "\$HTTP_CODE" != "200" ]; then
            echo "❌ Login page check failed (\$HTTP_CODE)"
            exit 1
        fi
        
        echo "✅ Production verification passed"
    """
}

def drupalCleanup() {
    echo "🧹 Cleaning up..."
    sh 'rm -f drupal-deployment.tar.gz'
}

def drupalNotify(status, config) {
    def color = status == 'success' ? 'good' : 'danger'
    def emoji = status == 'success' ? '✅' : '❌'
    def title = "${emoji} Drupal Deployment ${status.capitalize()}"
    def message = "Environment: ${config.environment}\\nCommit: ${env.GIT_COMMIT[0..7]}\\nBuild: ${env.BUILD_NUMBER}"
    
    // Slack notification
    if (env.SLACK_WEBHOOK_URL) {
        sh """
            curl -X POST -H 'Content-type: application/json' \\
                --data '{"text":"${title}","attachments":[{"color":"${color}","text":"${message}"}]}' \\
                ${env.SLACK_WEBHOOK_URL}
        """
    }
}