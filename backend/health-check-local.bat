@echo off
REM Check health of local services

echo.
echo =========================================================================
echo  Backend Services Health Check (Local)
echo =========================================================================
echo.

echo [1/3] Auth Service (Port 8081)
curl --connect-timeout 5 -w "\nStatus: %%{http_code}\n" http://localhost:8081/actuator/health 2>nul || echo FAILED TO CONNECT
echo.

echo [2/3] Social Service (Port 8082)
curl --connect-timeout 5 -w "\nStatus: %%{http_code}\n" http://localhost:8082/actuator/health 2>nul || echo FAILED TO CONNECT
echo.

echo [3/3] API Gateway (Port 8080)
curl --connect-timeout 5 -w "\nStatus: %%{http_code}\n" http://localhost:8080/actuator/health 2>nul || echo FAILED TO CONNECT
echo.

echo =========================================================================
pause
