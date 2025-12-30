@echo off
REM Apply updated schema to RDS database
echo ============================================
echo Applying Updated Schema to RDS
echo ============================================

REM Database credentials
set DB_HOST=social-media-db.ca30yaou8j00.us-east-1.rds.amazonaws.com
set DB_PORT=3306
set DB_USER=admin
set DB_PASS=SecurePass123!
set DB_NAME=social_app

echo.
echo Connecting to RDS at: %DB_HOST%
echo Database: %DB_NAME%
echo.

REM Check if mysql command is available
where mysql >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo ERROR: MySQL client not found!
    echo.
    echo Please install MySQL client or use one of these alternatives:
    echo 1. Install MySQL Workbench: https://dev.mysql.com/downloads/workbench/
    echo 2. Use AWS Console to run the schema
    echo 3. Use DBeaver: https://dbeaver.io/download/
    echo.
    pause
    exit /b 1
)

echo Applying schema.sql to RDS...
mysql -h %DB_HOST% -P %DB_PORT% -u %DB_USER% -p%DB_PASS% < schema.sql

if %ERRORLEVEL% EQU 0 (
    echo.
    echo ============================================
    echo SUCCESS: Schema applied successfully!
    echo ============================================
) else (
    echo.
    echo ============================================
    echo ERROR: Schema application failed!
    echo ============================================
    pause
    exit /b 1
)

echo.
pause
