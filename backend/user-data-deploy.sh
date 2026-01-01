#!/bin/bash
# EC2 User Data - Runs automatically on instance start
exec > >(tee /var/log/user-data.log)
exec 2>&1

echo "======================================"
echo "Auto-Deployment Started"
echo "======================================"

# Download and run deployment script
curl -s https://s3.amazonaws.com/social-media-gidut-54513/scripts/manual-deploy.sh | bash

echo "======================================"
echo "Auto-Deployment Complete"
echo "======================================"
