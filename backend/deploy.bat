@echo off
REM =========================================================================
REM  Deploy Backend Services to EC2
REM  Usage: deploy.bat [build|upload|restart|full]
REM  
REM  Commands:
REM    build   - Build all services with Maven
REM    upload  - Upload JARs to S3 and EC2
REM    restart - Restart services on EC2
REM    full    - Do everything (default)
REM =========================================================================

set ACTION=%1
if "%ACTION%"=="" set ACTION=full

set EC2_HOST=3.215.183.220
set EC2_USER=ec2-user
set SSH_KEY=C:\Users\gidut\Downloads\social-media-key.pem
set S3_BUCKET=social-media-gidut-54513

echo.
echo =========================================================================
echo  Backend Deployment to EC2
echo =========================================================================
echo  EC2: %EC2_HOST%
echo  S3 Bucket: %S3_BUCKET%
echo  Action: %ACTION%
echo =========================================================================
echo.

if "%ACTION%"=="build" goto BUILD
if "%ACTION%"=="upload" goto UPLOAD
if "%ACTION%"=="restart" goto RESTART
if "%ACTION%"=="full" goto BUILD

:BUILD
echo [STEP 1/3] Building services with Maven...
call mvn clean package -DskipTests
if errorlevel 1 (
    echo ERROR: Maven build failed!
    exit /b 1
)
echo Build complete!
echo.
if "%ACTION%"=="build" goto END
goto UPLOAD

:UPLOAD
echo [STEP 2/3] Uploading to S3...
aws s3 cp auth-service/target/auth-service-1.0.0.jar s3://%S3_BUCKET%/jars/auth-service.jar
aws s3 cp social-service/target/social-service-1.0.0.jar s3://%S3_BUCKET%/jars/social-service.jar
aws s3 cp api-gateway/target/api-gateway-1.0.0.jar s3://%S3_BUCKET%/jars/api-gateway.jar
aws s3 cp auth-service.env s3://%S3_BUCKET%/config/auth-service.env
aws s3 cp social-service.env s3://%S3_BUCKET%/config/social-service.env
aws s3 cp api-gateway.env s3://%S3_BUCKET%/config/api-gateway.env
aws s3 cp deploy-from-s3.sh s3://%S3_BUCKET%/scripts/deploy-from-s3.sh
echo Upload complete!
echo.
if "%ACTION%"=="upload" goto END
goto RESTART

:RESTART
echo [STEP 3/4] Deploying to EC2 via SSH...
echo.
ssh -i "%SSH_KEY%" %EC2_USER%@%EC2_HOST% "aws s3 cp s3://%S3_BUCKET%/scripts/deploy-from-s3.sh /tmp/ && bash /tmp/deploy-from-s3.sh"
if errorlevel 1 (
    echo.
    echo ERROR: EC2 deployment failed!
    echo Try manually: ssh -i "%SSH_KEY%" %EC2_USER%@%EC2_HOST%
    echo Then run: aws s3 cp s3://%S3_BUCKET%/scripts/deploy-from-s3.sh /tmp/ ^&^& bash /tmp/deploy-from-s3.sh
    goto END
)
echo.
echo Deployment complete! Waiting for services to start...
timeout /t 15 /nobreak >nul 2>&1
if "%ACTION%"=="restart" goto END
goto COMPLETE

:COMPLETE
echo.
echo [STEP 4/4] Testing services...
echo.
echo Auth Service (8081):
curl --connect-timeout 10 -s http://%EC2_HOST%:8081/actuator/health || echo "⚠️ Not responding"
echo.
echo Social Service (8082):
curl --connect-timeout 10 -s http://%EC2_HOST%:8082/actuator/health || echo "⚠️ Not responding"
echo.
echo API Gateway (8080):
curl --connect-timeout 10 -s http://%EC2_HOST%:8080/actuator/health || echo "⚠️ Not responding"
echo.
echo =========================================================================
echo  Deployment Complete!
echo =========================================================================
echo  Access your services:
echo  - Auth: http://%EC2_HOST%:8081
echo  - Social: http://%EC2_HOST%:8082
echo  - API Gateway: http://%EC2_HOST%:8080
echo =========================================================================
goto END

:END
echo.
pause
