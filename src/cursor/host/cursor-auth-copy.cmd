@echo off
setlocal

set "TEMP_DIR=%TEMP%"
if "%TEMP_DIR%"=="" set "TEMP_DIR=%TMP%"
if "%TEMP_DIR%"=="" if defined SystemRoot set "TEMP_DIR=%SystemRoot%\Temp"
if "%TEMP_DIR%"=="" if defined USERPROFILE set "TEMP_DIR=%USERPROFILE%\AppData\Local\Temp"
if not defined TEMP_DIR exit /b 1

set "TARGET_DIR=%TEMP_DIR%\cursor"
set "TARGET_AUTH=%TARGET_DIR%\auth.json"

set "SOURCE_AUTH=%USERPROFILE%\.config\cursor\auth.json"

if not exist "%TARGET_DIR%" mkdir "%TARGET_DIR%"

if exist "%SOURCE_AUTH%" (
    copy /Y "%SOURCE_AUTH%" "%TARGET_AUTH%" >nul
)

endlocal
