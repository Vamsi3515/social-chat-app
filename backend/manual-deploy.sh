#!/bin/bash
# Manual Deployment Script for EC2
# Run this script on your EC2 instance (3.215.183.220)
set -e

echo "======================================"
echo "Starting Manual Deployment..."
echo "======================================"

# Step 1: Install Java 17 if not present
echo "Step 1: Checking Java..."
if ! java -version 2>&1 | grep -q "17"; then
    echo "Installing Java 17..."
    sudo apt update
    sudo apt install -y openjdk-17-jdk
fi
java -version

# Step 2: Create directories
echo "Step 2: Creating service directories..."
sudo mkdir -p /opt/auth-service /opt/social-service /opt/api-gateway
sudo chown -R ec2-user:ec2-user /opt/auth-service /opt/social-service /opt/api-gateway

# Step 3: Download JARs from S3
echo "Step 3: Downloading JARs from S3..."
aws s3 cp s3://social-media-gidut-54513/jars/auth-service.jar /opt/auth-service/auth-service.jar
aws s3 cp s3://social-media-gidut-54513/jars/social-service.jar /opt/social-service/social-service.jar
aws s3 cp s3://social-media-gidut-54513/jars/api-gateway.jar /opt/api-gateway/api-gateway.jar

# Step 4: Download environment files
echo "Step 4: Downloading environment files..."
aws s3 cp s3://social-media-gidut-54513/config/auth-service.env /opt/auth-service/auth-service.env
aws s3 cp s3://social-media-gidut-54513/config/social-service.env /opt/social-service/social-service.env
aws s3 cp s3://social-media-gidut-54513/config/api-gateway.env /opt/api-gateway/api-gateway.env

# Step 5: Set permissions
echo "Step 5: Setting permissions..."
chmod 755 /opt/*/
chmod 644 /opt/*/*.jar
chmod 600 /opt/*/*.env

# Step 6: Stop any running services
echo "Step 6: Stopping existing services..."
sudo systemctl stop auth-service 2>/dev/null || true
sudo systemctl stop social-service 2>/dev/null || true
sudo systemctl stop api-gateway 2>/dev/null || true
pkill -f auth-service.jar || true
pkill -f social-service.jar || true
pkill -f api-gateway.jar || true

# Step 7: Create systemd service files
echo "Step 7: Creating systemd service files..."

# Auth Service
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
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

# Social Service
sudo tee /etc/systemd/system/social-service.service > /dev/null <<'EOF'
[Unit]
Description=Social Service
After=network.target auth-service.service

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/opt/social-service
ExecStart=/usr/bin/java -jar /opt/social-service/social-service.jar
EnvironmentFile=/opt/social-service/social-service.env
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

# API Gateway
sudo tee /etc/systemd/system/api-gateway.service > /dev/null <<'EOF'
[Unit]
Description=API Gateway
After=network.target auth-service.service social-service.service

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/opt/api-gateway
ExecStart=/usr/bin/java -jar /opt/api-gateway/api-gateway.jar
EnvironmentFile=/opt/api-gateway/api-gateway.env
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

# Step 8: Reload systemd and enable services
echo "Step 8: Enabling services..."
sudo systemctl daemon-reload
sudo systemctl enable auth-service social-service api-gateway

# Step 9: Start services sequentially
echo "Step 9: Starting services..."
echo "  Starting auth-service..."
sudo systemctl start auth-service
sleep 10

echo "  Starting social-service..."
sudo systemctl start social-service
sleep 10

echo "  Starting api-gateway..."
sudo systemctl start api-gateway
sleep 10

# Step 10: Check status
echo "======================================"
echo "Step 10: Service Status"
echo "======================================"
echo ""
echo "Auth Service (Port 8081):"
sudo systemctl status auth-service --no-pager || true
echo ""
echo "Social Service (Port 8082):"
sudo systemctl status social-service --no-pager || true
echo ""
echo "API Gateway (Port 8080):"
sudo systemctl status api-gateway --no-pager || true
echo ""

# Step 11: Test health endpoints
echo "======================================"
echo "Testing Health Endpoints..."
echo "======================================"
sleep 5
echo "Auth Service:"
curl -s http://localhost:8081/actuator/health || echo "FAILED"
echo ""
echo "Social Service:"
curl -s http://localhost:8082/actuator/health || echo "FAILED"
echo ""
echo "API Gateway:"
curl -s http://localhost:8080/actuator/health || echo "FAILED"
echo ""

echo "======================================"
echo "Deployment Complete!"
echo "======================================"
echo ""
echo "To view logs:"
echo "  sudo journalctl -u auth-service -f"
echo "  sudo journalctl -u social-service -f"
echo "  sudo journalctl -u api-gateway -f"
echo ""
echo "To restart services:"
echo "  sudo systemctl restart auth-service"
echo "  sudo systemctl restart social-service"
echo "  sudo systemctl restart api-gateway"
echo ""
