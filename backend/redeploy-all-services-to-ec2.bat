@echo off
REM Deploy All Services to Single EC2 Instance
REM Instance: i-0139d8ec8d73b924f (3.215.183.220)

echo =========================================
echo Backend Services Deployment (All-in-One)
echo =========================================
echo.

set EC2_IP=3.215.183.220
set KEY_FILE=social-media-key.pem
set S3_BUCKET=social-media-gidut-54513

REM Check if JAR files exist, if not build them
echo Checking JAR files...
if not exist "auth-service\target\auth-service-1.0.0.jar" (
    echo Building auth-service...
    cd auth-service
    call mvn clean package -DskipTests
    cd ..
)

if not exist "social-service\target\social-service-1.0.0.jar" (
    echo Building social-service...
    cd social-service
    call mvn clean package -DskipTests
    cd ..
)

if not exist "api-gateway\target\api-gateway-1.0.0.jar" (
    echo Building api-gateway...
    cd api-gateway
    call mvn clean package -DskipTests
    cd ..
)

echo.
echo =========================================
echo Step 1: Uploading JARs to EC2...
echo =========================================
echo Uploading auth-service.jar...
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" auth-service\target\auth-service-1.0.0.jar ubuntu@%EC2_IP%:/tmp/auth-service.jar

echo Uploading social-service.jar...
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" social-service\target\social-service-1.0.0.jar ubuntu@%EC2_IP%:/tmp/social-service.jar

echo Uploading api-gateway.jar...
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" api-gateway\target\api-gateway-1.0.0.jar ubuntu@%EC2_IP%:/tmp/api-gateway.jar

echo.
echo =========================================
echo Step 2: Uploading environment files...
echo =========================================
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" auth-env-fixed.txt ubuntu@%EC2_IP%:/tmp/auth-env.txt
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" social-env-final.txt ubuntu@%EC2_IP%:/tmp/social-env.txt
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" gateway-env-final.txt ubuntu@%EC2_IP%:/tmp/gateway-env.txt

echo.
echo =========================================
echo Step 3: Uploading service files...
echo =========================================
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" auth-service.service ubuntu@%EC2_IP%:/tmp/auth-service.service
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" social-service.service ubuntu@%EC2_IP%:/tmp/social-service.service
scp -o StrictHostKeyChecking=no -i "%KEY_FILE%" api-gateway.service ubuntu@%EC2_IP%:/tmp/api-gateway.service

echo.
echo =========================================
echo Step 4: Deploying Auth Service...
echo =========================================
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "sudo mkdir -p /opt/auth-service && sudo mv /tmp/auth-service.jar /opt/auth-service/auth-service.jar && sudo mv /tmp/auth-env.txt /opt/auth-service/env.txt && sudo mv /tmp/auth-service.service /etc/systemd/system/ && sudo chmod 644 /etc/systemd/system/auth-service.service && sudo systemctl daemon-reload && sudo systemctl enable auth-service && sudo systemctl restart auth-service"

echo Waiting for auth-service to start...
timeout /t 10 /nobreak >nul

echo.
echo =========================================
echo Step 5: Deploying Social Service...
echo =========================================
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "sudo mkdir -p /opt/social-service && sudo mv /tmp/social-service.jar /opt/social-service/social-service.jar && sudo mv /tmp/social-env.txt /opt/social-service/env.txt && sudo mv /tmp/social-service.service /etc/systemd/system/ && sudo chmod 644 /etc/systemd/system/social-service.service && sudo systemctl daemon-reload && sudo systemctl enable social-service && sudo systemctl restart social-service"

echo Waiting for social-service to start...
timeout /t 10 /nobreak >nul

echo.
echo =========================================
echo Step 6: Deploying API Gateway...
echo =========================================
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "sudo mkdir -p /opt/api-gateway && sudo mv /tmp/api-gateway.jar /opt/api-gateway/api-gateway.jar && sudo mv /tmp/gateway-env.txt /opt/api-gateway/env.txt && sudo mv /tmp/api-gateway.service /etc/systemd/system/ && sudo chmod 644 /etc/systemd/system/api-gateway.service && sudo systemctl daemon-reload && sudo systemctl enable api-gateway && sudo systemctl restart api-gateway"

echo Waiting for api-gateway to start...
timeout /t 10 /nobreak >nul

echo.
echo =========================================
echo Step 7: Checking Services Status...
echo =========================================
echo.
echo Auth Service:
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "sudo systemctl status auth-service --no-pager -l | head -n 10"
echo.
echo Social Service:
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "sudo systemctl status social-service --no-pager -l | head -n 10"
echo.
echo API Gateway:
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "sudo systemctl status api-gateway --no-pager -l | head -n 10"

echo.
echo =========================================
echo Step 8: Testing Health Endpoints...
echo =========================================
timeout /t 5 /nobreak >nul
echo.
echo Auth Service Health:
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "curl -s http://localhost:8081/actuator/health || echo 'Starting...'"
echo.
echo Social Service Health:
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "curl -s http://localhost:8082/actuator/health || echo 'Starting...'"
echo.
echo API Gateway Health:
ssh -o StrictHostKeyChecking=no -i "%KEY_FILE%" ubuntu@%EC2_IP% "curl -s http://localhost:8080/actuator/health || echo 'Starting...'"

echo.
echo =========================================
echo Deployment Complete!
echo =========================================
echo.
echo All services deployed to: %EC2_IP%
echo.
echo Service URLs:
echo   - Auth Service:   http://%EC2_IP%:8081
echo   - Social Service: http://%EC2_IP%:8082
echo   - API Gateway:    http://%EC2_IP%:8080
echo.
echo Swagger UIs:
echo   - Auth:   http://%EC2_IP%:8081/swagger-ui.html
echo   - Social: http://%EC2_IP%:8082/swagger-ui.html
echo.
echo Next Steps:
echo   1. Update mobile app API config to: http://%EC2_IP%:8080/api
echo   2. Apply schema to RDS if not done yet
echo   3. Test the endpoints
echo.
pause
