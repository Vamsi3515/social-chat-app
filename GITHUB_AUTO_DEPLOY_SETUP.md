# GitHub Actions Auto-Deploy Setup Guide

## Overview
Automatic deployment triggers when you push code to `main` or `production` branch.

## Required GitHub Secrets

Go to your GitHub repository → Settings → Secrets and variables → Actions → New repository secret

Add the following secrets:

### 1. AWS_ACCESS_KEY_ID
Your AWS Access Key ID for programmatic access
- Get from AWS IAM Console
- User: Your IAM user with EC2, S3, and RDS permissions

### 2. AWS_SECRET_ACCESS_KEY
Your AWS Secret Access Key
- Paired with the Access Key ID above

### 3. S3_BUCKET
Your S3 bucket name: `social-media-gidut-54513`

### 4. EC2_HOST
Your EC2 instance public IP: `3.215.183.220`

### 5. EC2_SSH_KEY
Your private SSH key content from: `social-media-key.pem`
- Open the .pem file in notepad
- Copy the ENTIRE content including:
  ```
  -----BEGIN RSA PRIVATE KEY-----
  ...content...
  -----END RSA PRIVATE KEY-----
  ```
- Paste as the secret value

## How to Use

### Automatic Deployment
1. Make changes to backend code
2. Commit and push to `main` or `production` branch:
   ```bash
   git add .
   git commit -m "Updated backend services"
   git push origin main
   ```
3. GitHub Actions will automatically:
   - Build all 3 services
   - Upload JARs to S3
   - Deploy to EC2
   - Restart services
   - Verify deployment

### Manual Deployment
You can also trigger deployment manually:
1. Go to GitHub repository → Actions tab
2. Select "Deploy Backend to EC2" workflow
3. Click "Run workflow"
4. Choose branch and click "Run workflow"

## Monitoring Deployment

1. Go to GitHub repository → Actions tab
2. Click on the latest workflow run
3. Watch the deployment progress in real-time
4. Check logs for each step

## Deployment Flow

```
Push to Git
    ↓
GitHub Actions triggered
    ↓
Build all services (Maven)
    ↓
Upload JARs to S3
    ↓
SSH to EC2
    ↓
Download JARs from S3
    ↓
Deploy & Restart Services
    ↓
Health Check
    ↓
Notification
```

## Rollback

If deployment fails, you can:
1. Revert the git commit
2. Push the revert to trigger auto-deploy of previous version
3. Or manually deploy previous version using local scripts

## Testing Before Push

Before pushing to trigger auto-deploy, test locally:
```bash
cd backend
mvn clean package -DskipTests
```

## Branches

- `main`: Deploys to production EC2
- `production`: Deploys to production EC2
- Other branches: No auto-deploy (use workflow_dispatch for manual)

## Security Notes

- Never commit AWS credentials or SSH keys to the repository
- Use GitHub Secrets for all sensitive data
- Rotate credentials periodically
- Limit IAM user permissions to minimum required

## Troubleshooting

### Deployment fails at "Build" step
- Check Java version in pom.xml matches workflow
- Ensure all dependencies are available
- Check Maven logs in Actions tab

### Deployment fails at "Upload to S3" step
- Verify AWS credentials in GitHub Secrets
- Check S3 bucket exists and permissions are correct
- Verify bucket name is correct

### Deployment fails at "Deploy to EC2" step
- Verify EC2_HOST is correct and instance is running
- Check EC2_SSH_KEY is complete and correctly formatted
- Ensure security group allows SSH from GitHub Actions IPs
- Check EC2 instance has AWS CLI installed

### Services not starting after deployment
- SSH to EC2 manually and check logs:
  ```bash
  sudo journalctl -u auth-service -n 50
  sudo journalctl -u social-service -n 50
  sudo journalctl -u api-gateway -n 50
  ```

## Current Configuration

- **EC2 Instance:** i-0139d8ec8d73b924f (3.215.183.220)
- **S3 Bucket:** social-media-gidut-54513
- **Services:**
  - Auth Service: Port 8081
  - Social Service: Port 8082
  - API Gateway: Port 8080

## Next Steps

1. ✅ Create GitHub Secrets (see above)
2. ✅ Push code to trigger deployment
3. ✅ Monitor deployment in Actions tab
4. ✅ Verify services are running
5. ✅ Test API endpoints
