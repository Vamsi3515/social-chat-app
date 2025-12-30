#!/bin/bash
# Deploy all 3 services on single EC2 instance
set -e

echo "============================================"
echo "Deploying All Services to Single Instance"
echo "============================================"

# Configuration
S3_BUCKET="social-media-gidut-54513"
APP_DIR="/home/ubuntu/apps"

# Create directories
echo "Creating application directories..."
sudo mkdir -p $APP_DIR/auth-service
sudo mkdir -p $APP_DIR/social-service
sudo mkdir -p $APP_DIR/api-gateway
sudo chown -R ubuntu:ubuntu $APP_DIR

# Download JARs from S3
echo "Downloading JARs from S3..."
aws s3 cp s3://$S3_BUCKET/jars/auth-service.jar $APP_DIR/auth-service/auth-service.jar
aws s3 cp s3://$S3_BUCKET/jars/social-service.jar $APP_DIR/social-service/social-service.jar
aws s3 cp s3://$S3_BUCKET/jars/api-gateway.jar $APP_DIR/api-gateway/api-gateway.jar

# Create environment files
echo "Creating environment files..."

# Auth Service (Port 8081)
cat > $APP_DIR/auth-service/.env << 'EOF'
SPRING_DATASOURCE_URL=jdbc:mysql://social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com:3306/social_app?createDatabaseIfNotExist=true&useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=UTC
SPRING_DATASOURCE_USERNAME=admin
SPRING_DATASOURCE_PASSWORD=SecurePass123!
JWT_SECRET=5367566B59703373367639792F423F4528482B4D6251655468576D5A71347437
PORT=8081
SPRING_PROFILES_ACTIVE=prod
EOF

# Social Service (Port 8082)
cat > $APP_DIR/social-service/.env << 'EOF'
SPRING_DATASOURCE_URL=jdbc:mysql://social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com:3306/social_app?createDatabaseIfNotExist=true&useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=UTC
SPRING_DATASOURCE_USERNAME=admin
SPRING_DATASOURCE_PASSWORD=SecurePass123!
SPRING_DATA_REDIS_HOST=social-media-redis.0k0afe.0001.use1.cache.amazonaws.com
SPRING_DATA_REDIS_PORT=6379
JWT_SECRET=5367566B59703373367639792F423F4528482B4D6251655468576D5A71347437
PORT=8082
SPRING_PROFILES_ACTIVE=prod
AWS_S3_BUCKET=social-media-gidut-54513
AWS_REGION=us-east-1
EOF

# API Gateway (Port 8080)
cat > $APP_DIR/api-gateway/.env << 'EOF'
AUTH_SERVICE_URL=http://localhost:8081
SOCIAL_SERVICE_URL=http://localhost:8082
JWT_SECRET=5367566B59703373367639792F423F4528482B4D6251655468576D5A71347437
PORT=8080
SPRING_PROFILES_ACTIVE=prod
EOF

# Create systemd service files
echo "Creating systemd services..."

# Auth Service
sudo tee /etc/systemd/system/auth-service.service > /dev/null << 'EOF'
[Unit]
Description=Authentication Service
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/home/ubuntu/apps/auth-service
EnvironmentFile=/home/ubuntu/apps/auth-service/.env
ExecStart=/usr/bin/java -jar /home/ubuntu/apps/auth-service/auth-service.jar
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# Social Service
sudo tee /etc/systemd/system/social-service.service > /dev/null << 'EOF'
[Unit]
Description=Social Service
After=network.target auth-service.service

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/home/ubuntu/apps/social-service
EnvironmentFile=/home/ubuntu/apps/social-service/.env
ExecStart=/usr/bin/java -jar /home/ubuntu/apps/social-service/social-service.jar
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# API Gateway
sudo tee /etc/systemd/system/api-gateway.service > /dev/null << 'EOF'
[Unit]
Description=API Gateway
After=network.target auth-service.service social-service.service

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/home/ubuntu/apps/api-gateway
EnvironmentFile=/home/ubuntu/apps/api-gateway/.env
ExecStart=/usr/bin/java -jar /home/ubuntu/apps/api-gateway/api-gateway.jar
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# Reload systemd
echo "Reloading systemd..."
sudo systemctl daemon-reload

# Enable services
echo "Enabling services..."
sudo systemctl enable auth-service
sudo systemctl enable social-service
sudo systemctl enable api-gateway

# Restart services
echo "Restarting services..."
sudo systemctl restart auth-service
sleep 5
sudo systemctl restart social-service
sleep 5
sudo systemctl restart api-gateway

# Check status
echo ""
echo "============================================"
echo "Service Status"
echo "============================================"
sudo systemctl status auth-service --no-pager -l
echo ""
sudo systemctl status social-service --no-pager -l
echo ""
sudo systemctl status api-gateway --no-pager -l

echo ""
echo "============================================"
echo "Deployment Complete!"
echo "============================================"
echo "Services are running on:"
echo "  - Auth Service:   http://3.215.183.220:8081"
echo "  - Social Service: http://3.215.183.220:8082"
echo "  - API Gateway:    http://3.215.183.220:8080"
echo "============================================"
