@echo off
REM Quick SSH connection to EC2 instance

echo ====================================
echo Connecting to EC2 Instance
echo ====================================
echo.
echo IP: 3.215.183.220
echo User: ec2-user
echo.
echo After connecting, run:
echo   wget https://s3.amazonaws.com/social-media-gidut-54513/scripts/manual-deploy.sh
echo   chmod +x manual-deploy.sh
echo   ./manual-deploy.sh
echo.
echo Or run directly:
echo   curl -s https://s3.amazonaws.com/social-media-gidut-54513/scripts/manual-deploy.sh ^| bash
echo.
pause
echo.

ssh -i "C:\Users\gidut\Downloads\social-media-key.pem" ec2-user@3.215.183.220
