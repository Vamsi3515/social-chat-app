#!/bin/bash
# Simple deployment - just run the JARs (no systemd)
# Paste this into AWS Console EC2 Instance Connect

set -e

echo "======================================"
echo "Simple Deployment (No Systemd)"
echo "======================================"

# Check Java
if ! command -v java &> /dev/null; then
    echo "Installing Java 17..."
    sudo yum install -y java-17-amazon-corretto
fi

java -version

# Create directories
echo "Creating directories..."
sudo mkdir -p /opt/auth-service /opt/social-service /opt/api-gateway
sudo chown -R ec2-user:ec2-user /opt/auth-service /opt/social-service /opt/api-gateway

# Download JARs
echo "Downloading JARs from S3..."
aws s3 cp s3://social-media-gidut-54513/jars/auth-service.jar /opt/auth-service/auth-service.jar
aws s3 cp s3://social-media-gidut-54513/jars/social-service.jar /opt/social-service/social-service.jar
aws s3 cp s3://social-media-gidut-54513/jars/api-gateway.jar /opt/api-gateway/api-gateway.jar

# Download configs
echo "Downloading configs from S3..."
aws s3 cp s3://social-media-gidut-54513/config/auth-service.env /opt/auth-service/.env
aws s3 cp s3://social-media-gidut-54513/config/social-service.env /opt/social-service/.env
aws s3 cp s3://social-media-gidut-54513/config/api-gateway.env /opt/api-gateway/.env

# Kill any existing Java processes
echo "Stopping existing services..."
pkill -9 -f auth-service.jar || true
pkill -9 -f social-service.jar || true
pkill -9 -f api-gateway.jar || true

# Source env files and start services
echo "Starting auth-service on port 8081..."
cd /opt/auth-service
export $(cat .env | xargs)
nohup java -jar auth-service.jar > /opt/auth-service/app.log 2>&1 &
echo "Auth service PID: $!"

sleep 10

echo "Starting social-service on port 8082..."
cd /opt/social-service
export $(cat .env | xargs)
nohup java -jar social-service.jar > /opt/social-service/app.log 2>&1 &
echo "Social service PID: $!"

sleep 10

echo "Starting api-gateway on port 8080..."
cd /opt/api-gateway
export $(cat .env | xargs)
nohup java -jar api-gateway.jar > /opt/api-gateway/app.log 2>&1 &
echo "API Gateway PID: $!"

sleep 10

echo "======================================"
echo "Services Started!"
echo "======================================"

# Check if running
echo "Java processes:"
ps aux | grep java | grep -v grep

echo ""
echo "Testing health endpoints..."
echo ""

echo "Auth Service (8081):"
curl -s http://localhost:8081/actuator/health || echo "NOT READY YET"

echo ""
echo "Social Service (8082):"
curl -s http://localhost:8082/actuator/health || echo "NOT READY YET"

echo ""
echo "API Gateway (8080):"
curl -s http://localhost:8080/actuator/health || echo "NOT READY YET"

echo ""
echo "======================================"
echo "Deployment Complete!"
echo "======================================"
echo ""
echo "View logs:"
echo "  tail -f /opt/auth-service/app.log"
echo "  tail -f /opt/social-service/app.log"
echo "  tail -f /opt/api-gateway/app.log"
echo ""
echo "Stop services:"
echo "  pkill -f auth-service.jar"
echo "  pkill -f social-service.jar"
echo "  pkill -f api-gateway.jar"
