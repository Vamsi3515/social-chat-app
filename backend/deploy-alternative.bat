@echo off
REM Deploy using SSH with aggressive connection settings
set EC2_HOST=3.215.183.220
set SSH_KEY=C:\Users\gidut\Downloads\social-media-key.pem

echo Attempting SSH connection with optimized settings...
echo.

REM Create the command as a single line
ssh -i "%SSH_KEY%" ^
    -o ConnectTimeout=10 ^
    -o ServerAliveInterval=5 ^
    -o ServerAliveCountMax=3 ^
    -o StrictHostKeyChecking=no ^
    -o Compression=yes ^
    ubuntu@%EC2_HOST% ^
    "aws s3 cp s3://social-media-gidut-54513/scripts/deploy-from-s3.sh /tmp/ && bash /tmp/deploy-from-s3.sh"

if errorlevel 1 (
    echo.
    echo SSH failed. Trying alternative method...
    goto ALTERNATIVE
)

echo.
echo Deployment successful!
goto END

:ALTERNATIVE
echo.
echo ============================================
echo Alternative: Use AWS EC2 User Data
echo ============================================
echo.
echo This will add a startup script to EC2 that runs on next reboot.
echo The instance will automatically deploy from S3 on startup.
echo.
choice /C YN /M "Add auto-deploy script to EC2 user data (requires reboot)"

if errorlevel 2 goto END
if errorlevel 1 goto USERDATA

:USERDATA
echo.
echo Creating user data script...

REM Create user data script
echo ^#!/bin/bash > %TEMP%\user-data.sh
echo aws s3 cp s3://social-media-gidut-54513/scripts/deploy-from-s3.sh /tmp/ ^&^& bash /tmp/deploy-from-s3.sh >> %TEMP%\user-data.sh

REM Stop instance
echo Stopping EC2 instance...
aws ec2 stop-instances --instance-ids i-0139d8ec8d73b924f
echo Waiting for instance to stop...
aws ec2 wait instance-stopped --instance-ids i-0139d8ec8d73b924f

REM Update user data
echo Updating user data...
aws ec2 modify-instance-attribute --instance-id i-0139d8ec8d73b924f --user-data file://%TEMP%\user-data.sh

REM Start instance
echo Starting instance...
aws ec2 start-instances --instance-ids i-0139d8ec8d73b924f
echo Waiting for instance to start...
aws ec2 wait instance-running --instance-ids i-0139d8ec8d73b924f

echo.
echo Instance restarted! Deployment script will run automatically.
echo Wait 3-4 minutes, then run: health-check.bat

:END
pause
