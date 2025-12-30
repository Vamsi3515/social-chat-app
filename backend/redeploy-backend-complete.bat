@echo off
echo ============================================
echo AWS Backend Redeployment with Updated Schema
echo ============================================
echo.

REM Step 1: Apply schema to RDS
echo Step 1/4: Applying updated schema to RDS...
call apply-schema-to-rds.bat
if %ERRORLEVEL% NEQ 0 (
    echo Schema application failed. Aborting deployment.
    pause
    exit /b 1
)

echo.
echo ============================================
echo Step 2/4: Building backend services...
echo ============================================

cd "%~dp0"

REM Build all services
echo Building auth-service...
cd auth-service
call mvn clean package -DskipTests
if %ERRORLEVEL% NEQ 0 (
    echo Auth service build failed!
    pause
    exit /b 1
)
cd ..

echo Building social-service...
cd social-service
call mvn clean package -DskipTests
if %ERRORLEVEL% NEQ 0 (
    echo Social service build failed!
    pause
    exit /b 1
)
cd ..

echo Building api-gateway...
cd api-gateway
call mvn clean package -DskipTests
if %ERRORLEVEL% NEQ 0 (
    echo API Gateway build failed!
    pause
    exit /b 1
)
cd ..

echo.
echo ============================================
echo Step 3/4: Uploading JARs to S3...
echo ============================================

REM Read S3 bucket name
set /p S3_BUCKET=<s3-bucket-name.txt

echo Uploading auth-service.jar...
aws s3 cp auth-service/target/auth-service-0.0.1-SNAPSHOT.jar s3://%S3_BUCKET%/jars/auth-service.jar

echo Uploading social-service.jar...
aws s3 cp social-service/target/social-service-0.0.1-SNAPSHOT.jar s3://%S3_BUCKET%/jars/social-service.jar

echo Uploading api-gateway.jar...
aws s3 cp api-gateway/target/api-gateway-0.0.1-SNAPSHOT.jar s3://%S3_BUCKET%/jars/api-gateway.jar

echo.
echo ============================================
echo Step 4/4: Restarting EC2 services...
echo ============================================

echo Getting EC2 instance IPs...
for /f "delims=" %%i in ('aws ec2 describe-instances --filters "Name=tag:Name,Values=social-media-*" "Name=instance-state-name,Values=running" --query "Reservations[*].Instances[*].[PublicIpAddress,Tags[?Key==''Name''].Value|[0]]" --output text') do (
    echo Found instance: %%i
)

echo.
echo Connecting to EC2 instances to restart services...
echo This will use SSH with social-media-key.pem
echo.

REM Note: Manual SSH required for restart
echo MANUAL STEP REQUIRED:
echo.
echo SSH into each EC2 instance and run:
echo   sudo systemctl restart auth-service
echo   sudo systemctl restart social-service
echo   sudo systemctl restart api-gateway
echo.
echo Or use the batch file: start-services-on-ec2.bat
echo.

echo ============================================
echo Redeployment Complete!
echo ============================================
echo.
echo Services have been rebuilt and uploaded to S3.
echo Please SSH into EC2 instances to restart services.
echo.
pause
