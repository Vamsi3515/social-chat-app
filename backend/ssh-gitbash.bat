@echo off
REM Try SSH with Git Bash (usually more reliable on Windows)

echo Trying SSH with Git Bash...
echo.

"C:\Program Files\Git\bin\bash.exe" -c "ssh -i '/c/Users/gidut/Downloads/social-media-key.pem' ec2-user@3.215.183.220"
