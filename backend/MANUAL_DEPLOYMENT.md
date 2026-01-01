# Manual Backend Deployment Guide

## Current Status ✅

- **EC2 Instance**: Running (3.215.183.220)
- **JAR Files**: Built and uploaded to S3
- **Config Files**: Uploaded to S3
- **Deployment Script**: Ready in S3

---

## Quick Deployment (Option 1 - Easiest)

### Step 1: Connect to EC2

Run this from your backend folder:

```bash
ssh-to-ec2.bat
```

Or manually:

```bash
ssh -i "C:\Users\gidut\Downloads\social-media-key.pem" ubuntu@3.215.183.220
```

### Step 2: Run Deployment Script

Once connected to EC2, run this **single command**:

```bash
curl -s https://s3.amazonaws.com/social-media-gidut-54513/scripts/manual-deploy.sh | bash
```

That's it! The script will:
1. Install Java 17 if needed
2. Download JARs from S3
3. Download configs from S3
4. Create systemd services
5. Start all services
6. Show status

---

## Manual Deployment (Option 2 - Step by Step)

If the automated script fails, follow these manual steps:

### Step 1: SSH into EC2

```bash
ssh -i "C:\Users\gidut\Downloads\social-media-key.pem" ubuntu@3.215.183.220
```

### Step 2: Check Java Version

```bash
java -version
```

If not Java 17, install it:

```bash
sudo apt update
sudo apt install -y openjdk-17-jdk
```

### Step 3: Create Directories

```bash
sudo mkdir -p /opt/auth-service /opt/social-service /opt/api-gateway
sudo chown -R ubuntu:ubuntu /opt/auth-service /opt/social-service /opt/api-gateway
```

### Step 4: Download JARs from S3

```bash
aws s3 cp s3://social-media-gidut-54513/jars/auth-service.jar /opt/auth-service/auth-service.jar
aws s3 cp s3://social-media-gidut-54513/jars/social-service.jar /opt/social-service/social-service.jar
aws s3 cp s3://social-media-gidut-54513/jars/api-gateway.jar /opt/api-gateway/api-gateway.jar
```

### Step 5: Download Config Files

```bash
aws s3 cp s3://social-media-gidut-54513/config/auth-service.env /opt/auth-service/auth-service.env
aws s3 cp s3://social-media-gidut-54513/config/social-service.env /opt/social-service/social-service.env
aws s3 cp s3://social-media-gidut-54513/config/api-gateway.env /opt/api-gateway/api-gateway.env
```

### Step 6: Stop Any Running Services

```bash
sudo systemctl stop auth-service 2>/dev/null || true
sudo systemctl stop social-service 2>/dev/null || true
sudo systemctl stop api-gateway 2>/dev/null || true
pkill -f auth-service.jar || true
pkill -f social-service.jar || true
pkill -f api-gateway.jar || true
```

### Step 7: Create Systemd Services

**Auth Service:**

```bash
sudo nano /etc/systemd/system/auth-service.service
```

Paste this content:

```ini
[Unit]
Description=Auth Service
After=network.target

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/opt/auth-service
ExecStart=/usr/bin/java -jar /opt/auth-service/auth-service.jar
EnvironmentFile=/opt/auth-service/auth-service.env
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
```

**Social Service:**

```bash
sudo nano /etc/systemd/system/social-service.service
```

Paste this content:

```ini
[Unit]
Description=Social Service
After=network.target auth-service.service

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/opt/social-service
ExecStart=/usr/bin/java -jar /opt/social-service/social-service.jar
EnvironmentFile=/opt/social-service/social-service.env
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
```

**API Gateway:**

```bash
sudo nano /etc/systemd/system/api-gateway.service
```

Paste this content:

```ini
[Unit]
Description=API Gateway
After=network.target auth-service.service social-service.service

[Service]
Type=simple
User=ubuntu
WorkingDirectory=/opt/api-gateway
ExecStart=/usr/bin/java -jar /opt/api-gateway/api-gateway.jar
EnvironmentFile=/opt/api-gateway/api-gateway.env
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
```

### Step 8: Enable and Start Services

```bash
# Reload systemd
sudo systemctl daemon-reload

# Enable services to start on boot
sudo systemctl enable auth-service social-service api-gateway

# Start services (wait 10 seconds between each)
sudo systemctl start auth-service
sleep 10
sudo systemctl start social-service
sleep 10
sudo systemctl start api-gateway
sleep 10
```

### Step 9: Check Status

```bash
# Check if services are running
sudo systemctl status auth-service
sudo systemctl status social-service
sudo systemctl status api-gateway

# Test health endpoints
curl http://localhost:8081/actuator/health
curl http://localhost:8082/actuator/health
curl http://localhost:8080/actuator/health
```

---

## Troubleshooting

### View Logs

```bash
# Auth Service logs
sudo journalctl -u auth-service -f

# Social Service logs
sudo journalctl -u social-service -f

# API Gateway logs
sudo journalctl -u api-gateway -f

# View last 100 lines
sudo journalctl -u auth-service -n 100
```

### Restart a Service

```bash
sudo systemctl restart auth-service
sudo systemctl restart social-service
sudo systemctl restart api-gateway
```

### Check if Ports are Open

```bash
# Check listening ports
sudo netstat -tlnp | grep java

# Should show:
# 8081 - auth-service
# 8082 - social-service
# 8080 - api-gateway
```

### Test from Outside EC2

From your local machine:

```bash
# Test API Gateway
curl http://3.215.183.220:8080/actuator/health

# Test Auth Service
curl http://3.215.183.220:8081/actuator/health

# Test Social Service
curl http://3.215.183.220:8082/actuator/health
```

---

## Configuration Summary

### Services on Single EC2 Instance (3.215.183.220)

| Service | Port | URL |
|---------|------|-----|
| Auth Service | 8081 | http://3.215.183.220:8081 |
| Social Service | 8082 | http://3.215.183.220:8082 |
| API Gateway | 8080 | http://3.215.183.220:8080 |

### External Dependencies

- **Database**: social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com:3306
- **Redis**: social-media-redis.0k0afe.0001.use1.cache.amazonaws.com:6379
- **S3 Bucket**: social-media-gidut-54513

### Security Group Ports

Make sure these ports are open in your security group:

- **22**: SSH
- **8080**: API Gateway (public access)
- **8081**: Auth Service (internal/testing)
- **8082**: Social Service (internal/testing)

To check security group:

```bash
aws ec2 describe-security-groups --filters "Name=group-name,Values=*social*" --query "SecurityGroups[*].[GroupId,GroupName,IpPermissions]" --output table
```

---

## Quick Commands Reference

```bash
# SSH to EC2
ssh -i "C:\Users\gidut\Downloads\social-media-key.pem" ubuntu@3.215.183.220

# Deploy everything
curl -s https://s3.amazonaws.com/social-media-gidut-54513/scripts/manual-deploy.sh | bash

# Check all services
sudo systemctl status auth-service social-service api-gateway

# Restart all services
sudo systemctl restart auth-service social-service api-gateway

# View all logs
sudo journalctl -u auth-service -u social-service -u api-gateway -f

# Test health
curl http://localhost:8080/actuator/health
curl http://localhost:8081/actuator/health
curl http://localhost:8082/actuator/health
```

---

## What Was Fixed

1. ✅ **JAR files built**: All three services compiled successfully
2. ✅ **Uploaded to S3**: JARs and configs in S3 bucket
3. ✅ **Deployment script created**: Automated deployment script ready
4. ✅ **Localhost configuration**: All services use localhost since they're on the same instance
5. ✅ **Systemd services**: Auto-restart on failure, start on boot

---

## Next Steps After Deployment

1. **Test API endpoints**: Use Postman or curl to test your APIs
2. **Check mobile app**: Update your Flutter app to use `http://3.215.183.220:8080` as base URL
3. **Monitor logs**: Keep an eye on logs for any errors
4. **Set up domain** (optional): Point a domain to 3.215.183.220
5. **Enable HTTPS** (optional): Set up SSL certificate with Let's Encrypt

---

## Why Deployment Was Sticking

The `deploy-ec2.sh` script was likely sticking because:

1. **SSH connection issues**: The script tries to SSH and run commands, which can hang
2. **No output during long operations**: Downloading large JARs without progress indication
3. **Service startup**: Services take time to start, script might timeout
4. **Missing Java**: EC2 might not have Java 17 installed

The manual approach fixes these issues by:
- Running commands directly on EC2 (no SSH from Windows)
- Showing progress at each step
- Using systemd for reliable service management
- Installing dependencies first
