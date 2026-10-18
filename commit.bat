@echo off
setlocal

if "%~1"=="" (
    echo Ошибка: не указано описание коммита
    echo Использование: %~nx0 "описание коммита"
    exit /b 1
)

set "COMMIT_MSG=%~1"

echo → git add .
git add .
if errorlevel 1 (
    echo Ошибка при выполнении git add
    exit /b 1
)

echo → git commit -m "%COMMIT_MSG%"
git commit -m "%COMMIT_MSG%"
if errorlevel 1 (
    echo Ошибка при выполнении git commit ^(возможно, нет изменений^)
    exit /b 1
)

echo → git push origin develop
git push origin develop
if errorlevel 1 (
    echo Ошибка при выполнении git push
    exit /b 1
)

echo ✓ Готово! Изменения запушены в origin/develop
endlocal