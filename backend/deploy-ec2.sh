#!/bin/bash
# This script runs on EC2 to deploy the services
set -e

echo "====================================="
echo "Deploying services on EC2..."
echo "====================================="

S3_BUCKET="social-media-gidut-54513"

# Download JARs from S3
echo "1. Downloading JARs from S3..."
aws s3 cp s3://${S3_BUCKET}/jars/auth-service.jar /tmp/auth-service.jar
aws s3 cp s3://${S3_BUCKET}/jars/social-service.jar /tmp/social-service.jar
aws s3 cp s3://${S3_BUCKET}/jars/api-gateway.jar /tmp/api-gateway.jar

# Download environment files
echo "2. Downloading environment files..."
aws s3 cp s3://${S3_BUCKET}/config/auth-service.env /tmp/auth-service.env
aws s3 cp s3://${S3_BUCKET}/config/social-service.env /tmp/social-service.env
aws s3 cp s3://${S3_BUCKET}/config/api-gateway.env /tmp/api-gateway.env

# Create directories
echo "3. Setting up directories..."
sudo mkdir -p /opt/auth-service /opt/social-service /opt/api-gateway

# Move files to deployment locations
echo "4. Deploying files..."
sudo mv /tmp/auth-service.jar /opt/auth-service/auth-service.jar
sudo mv /tmp/social-service.jar /opt/social-service/social-service.jar
sudo mv /tmp/api-gateway.jar /opt/api-gateway/api-gateway.jar
sudo mv /tmp/auth-service.env /opt/auth-service/auth-service.env
sudo mv /tmp/social-service.env /opt/social-service/social-service.env
sudo mv /tmp/api-gateway.env /opt/api-gateway/api-gateway.env

# Set permissions
echo "5. Setting permissions..."
sudo chown -R ubuntu:ubuntu /opt/auth-service /opt/social-service /opt/api-gateway
sudo chmod 644 /opt/*/*.jar
sudo chmod 600 /opt/*/*.env

# Create systemd service files if they don't exist
echo "6. Setting up systemd services..."

if [ ! -f /etc/systemd/system/auth-service.service ]; then
    sudo tee /etc/systemd/system/auth-service.service > /dev/null <<EOF
[Unit]
Description=Auth Service
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/opt/auth-service
ExecStart=/usr/bin/java -jar /opt/auth-service/auth-service.jar
EnvironmentFile=/opt/auth-service/auth-service.env
Restart=on-failure
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF
fi

if [ ! -f /etc/systemd/system/social-service.service ]; then
    sudo tee /etc/systemd/system/social-service.service > /dev/null <<EOF
[Unit]
Description=Social Service
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/opt/social-service
ExecStart=/usr/bin/java -jar /opt/social-service/social-service.jar
EnvironmentFile=/opt/social-service/social-service.env
Restart=on-failure
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF
fi

if [ ! -f /etc/systemd/system/api-gateway.service ]; then
    sudo tee /etc/systemd/system/api-gateway.service > /dev/null <<EOF
[Unit]
Description=API Gateway
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/opt/api-gateway
ExecStart=/usr/bin/java -jar /opt/api-gateway/api-gateway.jar
EnvironmentFile=/opt/api-gateway/api-gateway.env
Restart=on-failure
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF
fi

# Reload systemd and enable services
echo "7. Reloading systemd..."
sudo systemctl daemon-reload
sudo systemctl enable auth-service social-service api-gateway

# Restart services
echo "8. Restarting services..."
sudo systemctl restart auth-service
sleep 5
sudo systemctl restart social-service
sleep 5
sudo systemctl restart api-gateway
sleep 5

# Check status
echo "9. Checking service status..."
echo "Auth Service:"
sudo systemctl is-active auth-service || echo "NOT RUNNING"
echo "Social Service:"
sudo systemctl is-active social-service || echo "NOT RUNNING"
echo "API Gateway:"
sudo systemctl is-active api-gateway || echo "NOT RUNNING"

echo "====================================="
echo "Deployment complete!"
echo "====================================="
