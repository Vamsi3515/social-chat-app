# GitHub Secrets Setup Guide

## Required Secrets

You need to add these secrets in GitHub: Settings → Secrets and variables → Actions → New repository secret

### 1. EC2_HOST
**Value:** `3.215.183.220`

### 2. EC2_SSH_KEY
**Value:** The contents of your PEM key file

To get the key content:
```bash
# On Windows:
type "C:\Users\gidut\Downloads\social-media-key.pem"

# Or use this PowerShell command to copy to clipboard:
Get-Content "C:\Users\gidut\Downloads\social-media-key.pem" | Set-Clipboard
```

**Important:** 
- Copy the ENTIRE file including `-----BEGIN RSA PRIVATE KEY-----` and `-----END RSA PRIVATE KEY-----`
- Do NOT add any extra spaces or newlines
- Paste directly into GitHub Secrets

### 3. S3_BUCKET
Get your bucket name:
```bash
type backend\s3-bucket-name.txt
```

### 4. AWS_ACCESS_KEY_ID
Your AWS Access Key ID from AWS IAM

### 5. AWS_SECRET_ACCESS_KEY  
Your AWS Secret Access Key from AWS IAM

## How to Add Secrets

1. Go to: https://github.com/Vamsi3515/social-chat-app/settings/secrets/actions
2. Click "New repository secret"
3. Enter the name (e.g., `EC2_SSH_KEY`)
4. Paste the value
5. Click "Add secret"
6. Repeat for all 5 secrets

## Verify Secrets

After adding, you should see all 5 secrets listed (values are hidden):
- ✓ AWS_ACCESS_KEY_ID
- ✓ AWS_SECRET_ACCESS_KEY
- ✓ EC2_HOST
- ✓ EC2_SSH_KEY
- ✓ S3_BUCKET
