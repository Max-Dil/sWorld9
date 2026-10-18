@echo off
setlocal

if "%~1"=="" (
    echo Error not title commit
    echo Usage: %~nx0 "title"
    exit /b 1
)

set "COMMIT_MSG=%~1"

echo → git add .
git add .
if errorlevel 1 (
    echo Error git add
    exit /b 1
)

echo → git commit -m "%COMMIT_MSG%"
git commit -m "%COMMIT_MSG%"
if errorlevel 1 (
    echo Error git commit ^(not found add?^)
    exit /b 1
)

echo → git push origin develop
git push origin develop
if errorlevel 1 (
    echo Error git push
    exit /b 1
)

echo ✓ origin/develop
endlocal