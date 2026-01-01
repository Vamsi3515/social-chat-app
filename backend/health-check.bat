@echo off
REM Simple script to check health of all services

set EC2_HOST=3.215.183.220

echo.
echo =========================================================================
echo  Backend Services Health Check
echo =========================================================================
echo.

echo [1/3] Auth Service (Port 8081)
curl --connect-timeout 5 -w "\nStatus: %%{http_code}\n" http://%EC2_HOST%:8081/actuator/health 2>nul || echo FAILED TO CONNECT
echo.

echo [2/3] Social Service (Port 8082)
curl --connect-timeout 5 -w "\nStatus: %%{http_code}\n" http://%EC2_HOST%:8082/actuator/health 2>nul || echo FAILED TO CONNECT
echo.

echo [3/3] API Gateway (Port 8080)
curl --connect-timeout 5 -w "\nStatus: %%{http_code}\n" http://%EC2_HOST%:8080/actuator/health 2>nul || echo FAILED TO CONNECT
echo.

echo =========================================================================
pause
