# Backend Deployment Guide

## Quick Start

### Deploy Everything (Build + Upload + Restart)
```bash
deploy.bat
```

### Individual Steps
```bash
deploy.bat build    # Only build with Maven
deploy.bat upload   # Only upload to S3
deploy.bat restart  # Only restart services on EC2
```

### Check Health
```bash
health-check.bat
```

## Configuration Files

### AWS Infrastructure
- `aws-config.env` - Central AWS configuration (reference only)

### Service Environment Files (Used in deployment)
- `auth-service.env` - Auth service configuration
- `social-service.env` - Social service configuration  
- `api-gateway.env` - API Gateway configuration

## AWS Resources

### EC2 Instance
- **Instance ID:** i-0139d8ec8d73b924f
- **Public IP:** 3.215.183.220
- **Private IP:** 172.31.74.81
- **All 3 services run on this single instance**

### Service Ports
- Auth Service: 8081
- Social Service: 8082
- API Gateway: 8080

### RDS Database
- **Endpoint:** social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com:3306
- **Database:** social_app
- **Username:** admin
- **Password:** SecurePass123!

### ElastiCache Redis
- **Endpoint:** social-media-redis.0k0afe.0001.use1.cache.amazonaws.com:6379

### S3 Bucket
- **Name:** social-media-gidut-54513
- **JARs Path:** s3://social-media-gidut-54513/jars/
- **Config Path:** s3://social-media-gidut-54513/config/

## Deployment Flow

1. **Build** - Maven builds all 3 services
2. **Upload** - JARs and env files uploaded to S3
3. **Deploy** - EC2 downloads from S3, sets up systemd services, restarts all

## Troubleshooting

### Check service logs on EC2
```bash
ssh -i C:\Users\gidut\Downloads\social-media-key.pem ubuntu@3.215.183.220
sudo journalctl -u auth-service -n 50 -f
sudo journalctl -u social-service -n 50 -f
sudo journalctl -u api-gateway -n 50 -f
```

### Check service status
```bash
ssh -i C:\Users\gidut\Downloads\social-media-key.pem ubuntu@3.215.183.220
sudo systemctl status auth-service social-service api-gateway
```

### Manual restart
```bash
ssh -i C:\Users\gidut\Downloads\social-media-key.pem ubuntu@3.215.183.220
sudo systemctl restart auth-service social-service api-gateway
```

## GitHub Actions

Auto-deployment is configured in `.github/workflows/deploy-backend.yml`

- **Triggers:** Push to `DEV` or `production` branches
- **Actions:** Build → Upload to S3 → Deploy to EC2 → Health Check

### Required GitHub Secrets
- `AWS_ACCESS_KEY_ID`
- `AWS_SECRET_ACCESS_KEY`
- `S3_BUCKET`
- `EC2_HOST`
- `EC2_SSH_KEY`
