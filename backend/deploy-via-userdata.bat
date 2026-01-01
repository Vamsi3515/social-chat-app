@echo off
REM Deploy using EC2 User Data (No SSH Required)
REM This stops the instance, adds deployment script as user data, and restarts it

echo ====================================
echo Deploying Without SSH
echo ====================================
echo.
echo This will:
echo 1. Stop the instance
echo 2. Add deployment script as user data
echo 3. Start the instance (will auto-deploy)
echo.
pause

set INSTANCE_ID=i-0139d8ec8d73b924f

echo Step 1: Stopping instance...
aws ec2 stop-instances --instance-ids %INSTANCE_ID%
aws ec2 wait instance-stopped --instance-ids %INSTANCE_ID%
echo Instance stopped.
echo.

echo Step 2: Adding deployment script...
aws ec2 modify-instance-attribute --instance-id %INSTANCE_ID% --user-data file://user-data-deploy.sh
echo.

echo Step 3: Starting instance...
aws ec2 start-instances --instance-ids %INSTANCE_ID%
aws ec2 wait instance-running --instance-ids %INSTANCE_ID%
echo Instance started.
echo.

echo ====================================
echo Deployment in Progress
echo ====================================
echo.
echo The instance is now deploying services automatically.
echo Wait 2-3 minutes for deployment to complete.
echo.
echo Then test:
echo   curl http://3.215.183.220:8080/actuator/health
echo   curl http://3.215.183.220:8081/actuator/health
echo   curl http://3.215.183.220:8082/actuator/health
echo.
pause
