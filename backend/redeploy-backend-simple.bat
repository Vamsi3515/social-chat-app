@echo off
echo ============================================
echo AWS Backend Rebuild and Redeploy
echo ============================================
echo.

echo NOTE: Schema must be applied manually via:
echo   1. AWS Console RDS Query Editor, OR
echo   2. MySQL Workbench, OR  
echo   3. SSH to EC2 and run: mysql -h social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com -u admin -p social_app ^< schema.sql
echo.
pause

cd "%~dp0"

echo ============================================
echo Step 1/3: Building backend services...
echo ============================================

REM Build auth-service
echo Building auth-service...
cd auth-service
call mvn clean package -DskipTests
if %ERRORLEVEL% NEQ 0 (
    echo Auth service build failed!
    pause
    exit /b 1
)
cd ..

REM Build social-service
echo Building social-service...
cd social-service
call mvn clean package -DskipTests
if %ERRORLEVEL% NEQ 0 (
    echo Social service build failed!
    pause
    exit /b 1
)
cd ..

REM Build api-gateway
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
echo Step 2/3: Uploading JARs to S3...
echo ============================================

REM Read S3 bucket name
if not exist s3-bucket-name.txt (
    echo ERROR: s3-bucket-name.txt not found!
    pause
    exit /b 1
)
set /p S3_BUCKET=<s3-bucket-name.txt

echo S3 Bucket: %S3_BUCKET%
echo.

echo Uploading auth-service.jar...
aws s3 cp auth-service/target/auth-service-1.0.0.jar s3://%S3_BUCKET%/jars/auth-service.jar

echo Uploading social-service.jar...
aws s3 cp social-service/target/social-service-1.0.0.jar s3://%S3_BUCKET%/jars/social-service.jar

echo Uploading api-gateway.jar...
aws s3 cp api-gateway/target/api-gateway-1.0.0.jar s3://%S3_BUCKET%/jars/api-gateway.jar

echo.
echo ============================================
echo Step 3/3: Starting EC2 instances...
echo ============================================

echo Starting EC2 instances...
for /f "tokens=*" %%i in ('aws ec2 describe-instances --filters "Name=tag:Name,Values=social-media-*" "Name=instance-state-name,Values=stopped" --query "Reservations[*].Instances[*].InstanceId" --output text') do (
    echo Starting instance: %%i
    aws ec2 start-instances --instance-ids %%i
)

echo.
echo Waiting for instances to start (30 seconds)...
timeout /t 30 /nobreak

echo.
echo ============================================
echo Deployment Summary
echo ============================================
echo ✓ Services built successfully
echo ✓ JARs uploaded to S3
echo ✓ EC2 instances starting
echo.
echo NEXT STEPS:
echo 1. Wait 2-3 minutes for EC2 instances to fully start
echo 2. Services will auto-download updated JARs from S3
echo 3. Services will restart automatically
echo.
echo To verify deployment, check:
echo   - EC2 Console for instance status
echo   - CloudWatch Logs for service logs
echo   - Test API endpoints
echo.
echo ============================================
echo Deployment Complete!
echo ============================================
pause
