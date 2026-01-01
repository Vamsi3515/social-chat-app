#!/bin/bash
# Deploy from S3 - Run this script on EC2
set -e

S3_BUCKET="social-media-gidut-54513"

echo "============================================"
echo "Deploying services from S3..."
echo "============================================"

# Download from S3
echo "1. Downloading JARs..."
aws s3 cp s3://${S3_BUCKET}/jars/auth-service.jar /tmp/auth-service.jar
aws s3 cp s3://${S3_BUCKET}/jars/social-service.jar /tmp/social-service.jar
aws s3 cp s3://${S3_BUCKET}/jars/api-gateway.jar /tmp/api-gateway.jar

echo "2. Downloading configs..."
aws s3 cp s3://${S3_BUCKET}/config/auth-service.env /tmp/auth-service.env
aws s3 cp s3://${S3_BUCKET}/config/social-service.env /tmp/social-service.env
aws s3 cp s3://${S3_BUCKET}/config/api-gateway.env /tmp/api-gateway.env

# Create directories
echo "3. Creating directories..."
sudo mkdir -p /opt/auth-service /opt/social-service /opt/api-gateway

# Move files
echo "4. Moving files..."
sudo mv /tmp/auth-service.jar /opt/auth-service/
sudo mv /tmp/social-service.jar /opt/social-service/
sudo mv /tmp/api-gateway.jar /opt/api-gateway/
sudo mv /tmp/auth-service.env /opt/auth-service/
sudo mv /tmp/social-service.env /opt/social-service/
sudo mv /tmp/api-gateway.env /opt/api-gateway/

# Set permissions
echo "5. Setting permissions..."
sudo chown -R ec2-user:ec2-user /opt/auth-service /opt/social-service /opt/api-gateway

# Create systemd services if they don't exist
echo "6. Setting up systemd services..."
if [ ! -f /etc/systemd/system/auth-service.service ]; then
    echo "Creating auth-service systemd unit..."
    sudo tee /etc/systemd/system/auth-service.service > /dev/null <<'EOF'
[Unit]
Description=Auth Service
After=network.target

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/opt/auth-service
ExecStart=/usr/bin/java -jar /opt/auth-service/auth-service.jar
EnvironmentFile=/opt/auth-service/auth-service.env
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF
fi

if [ ! -f /etc/systemd/system/social-service.service ]; then
    echo "Creating social-service systemd unit..."
    sudo tee /etc/systemd/system/social-service.service > /dev/null <<'EOF'
[Unit]
Description=Social Service
After=network.target

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/opt/social-service
ExecStart=/usr/bin/java -jar /opt/social-service/social-service.jar
EnvironmentFile=/opt/social-service/social-service.env
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF
fi

if [ ! -f /etc/systemd/system/api-gateway.service ]; then
    echo "Creating api-gateway systemd unit..."
    sudo tee /etc/systemd/system/api-gateway.service > /dev/null <<'EOF'
[Unit]
Description=API Gateway
After=network.target

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/opt/api-gateway
ExecStart=/usr/bin/java -jar /opt/api-gateway/api-gateway.jar
EnvironmentFile=/opt/api-gateway/api-gateway.env
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF
fi

# Reload and restart
echo "7. Reloading systemd..."
sudo systemctl daemon-reload
sudo systemctl enable auth-service social-service api-gateway

echo "8. Restarting services..."
sudo systemctl restart auth-service
echo "  - Auth service restarted"
sleep 5
sudo systemctl restart social-service
echo "  - Social service restarted"
sleep 5
sudo systemctl restart api-gateway
echo "  - API Gateway restarted"
sleep 5

# Check status
echo "9. Service status:"
sudo systemctl is-active auth-service && echo "  ✓ Auth Service: RUNNING" || echo "  ✗ Auth Service: STOPPED"
sudo systemctl is-active social-service && echo "  ✓ Social Service: RUNNING" || echo "  ✗ Social Service: STOPPED"
sudo systemctl is-active api-gateway && echo "  ✓ API Gateway: RUNNING" || echo "  ✗ API Gateway: STOPPED"

echo "============================================"
echo "Deployment complete!"
echo "============================================"
