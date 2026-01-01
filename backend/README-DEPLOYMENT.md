# Backend Deployment - Quick Reference

## ✅ Verified Configuration (Dec 30, 2025)

### AWS Resources
| Resource | Details |
|----------|---------|
| **EC2** | i-0139d8ec8d73b924f @ 3.215.183.220 |
| **RDS** | social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com |
| **Database** | social_app |
| **Redis** | social-media-redis.0k0afe.0001.use1.cache.amazonaws.com |
| **S3** | social-media-gidut-54513 |

### Service Ports
- **Auth Service:** 8081
- **Social Service:** 8082  
- **API Gateway:** 8080

## 📁 Clean File Structure

### Configuration Files
```
backend/
├── aws-config.env          # AWS infrastructure reference
├── auth-service.env        # Auth service environment
├── social-service.env      # Social service environment
└── api-gateway.env         # Gateway environment
```

### Deployment Scripts
```
backend/
├── deploy.bat              # Main deployment script (Windows)
├── deploy-ec2.sh          # EC2 deployment script (runs on server)
├── health-check.bat       # Quick health check
└── DEPLOYMENT.md          # Full deployment documentation
```

## 🚀 Usage

### Deploy Everything
```bash
cd backend
deploy.bat
```

### Deploy Specific Steps
```bash
deploy.bat build    # Build only
deploy.bat upload   # Upload to S3 only
deploy.bat restart  # Restart services only
```

### Check Health
```bash
cd backend
health-check.bat
```

## 🔄 GitHub Actions

Auto-deploys on push to `DEV` or `production` branches.

**Workflow:** `.github/workflows/deploy-backend.yml`

**Required Secrets:**
- AWS_ACCESS_KEY_ID
- AWS_SECRET_ACCESS_KEY
- S3_BUCKET = `social-media-gidut-54513`
- EC2_HOST = `3.215.183.220`
- EC2_SSH_KEY = (contents of social-media-key.pem)

## ⚠️ Removed Files (Duplicates/Confusion)

The following files were deleted to eliminate confusion:
- ❌ auth-env-fixed.txt
- ❌ social-env-final.txt  
- ❌ gateway-env-final.txt
- ❌ gateway-env.txt
- ❌ gateway-env-fixed.txt
- ❌ redeploy-*.bat (multiple versions)
- ❌ deploy-all-services.bat
- ❌ deploy-auth-service.bat
- ❌ deploy-api-gateway.bat
- ❌ deploy-social-*.bat (multiple versions)
- ❌ deploy-to-eb.sh
- ❌ quick-deploy-ec2.bat
- ❌ setup-systemd-services.sh

## ✨ Clean Structure Benefits

1. **One deployment script** - `deploy.bat` does everything
2. **Clear naming** - `auth-service.env`, not `auth-env-fixed.txt`
3. **No duplicates** - Single source of truth
4. **Easy to understand** - Logical file organization
5. **Documented** - DEPLOYMENT.md has everything

## 📞 Support

If services aren't responding:
```bash
ssh -i C:\Users\gidut\Downloads\social-media-key.pem ubuntu@3.215.183.220
sudo journalctl -u auth-service -n 50 -f
```
