@echo off
echo ========================================
echo Checking Backend Services Health
echo ========================================
echo.

echo [1/3] Checking Auth Service (Port 8081)...
curl --connect-timeout 10 --max-time 15 http://3.215.183.220:8081/actuator/health
echo.
echo.

echo [2/3] Checking Social Service (Port 8082)...
curl --connect-timeout 10 --max-time 15 http://3.215.183.220:8082/actuator/health
echo.
echo.

echo [3/3] Checking API Gateway (Port 8080)...
curl --connect-timeout 10 --max-time 15 http://3.215.183.220:8080/actuator/health
echo.
echo.

echo ========================================
echo Health Check Complete
echo ========================================
pause
