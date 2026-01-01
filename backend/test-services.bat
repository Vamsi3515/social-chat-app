@echo off
REM Quick test of all services

echo Testing services on EC2 instance...
echo.

echo API Gateway (8080):
curl --connect-timeout 5 -s http://3.215.183.220:8080/actuator/health
if %errorlevel% neq 0 echo [NOT RUNNING]
echo.

echo Auth Service (8081):
curl --connect-timeout 5 -s http://3.215.183.220:8081/actuator/health
if %errorlevel% neq 0 echo [NOT RUNNING]
echo.

echo Social Service (8082):
curl --connect-timeout 5 -s http://3.215.183.220:8082/actuator/health
if %errorlevel% neq 0 echo [NOT RUNNING]
echo.

echo ==========================================
echo.
echo If all show [NOT RUNNING], services need to be deployed.
echo.
echo To deploy, use AWS Console EC2 Instance Connect:
echo 1. Go to EC2 Console
echo 2. Select instance i-0139d8ec8d73b924f
echo 3. Click Connect ^> EC2 Instance Connect ^> Connect
echo 4. Paste: curl -s https://s3.amazonaws.com/social-media-gidut-54513/scripts/simple-deploy.sh ^| bash
echo.
pause
