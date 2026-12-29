@echo off
setlocal

set "TEMP_DIR=%TEMP%"
if "%TEMP_DIR%"=="" set "TEMP_DIR=%TMP%"
if "%TEMP_DIR%"=="" if defined SystemRoot set "TEMP_DIR=%SystemRoot%\Temp"
if "%TEMP_DIR%"=="" if defined USERPROFILE set "TEMP_DIR=%USERPROFILE%\AppData\Local\Temp"
if not defined TEMP_DIR exit /b 1

set "TARGET_DIR=%TEMP_DIR%\opencode"
set "TARGET_AUTH=%TARGET_DIR%\auth.json"
set "TARGET_CONFIG=%TARGET_DIR%\opencode.json"

if not "%OPENCODE_CONFIG_DIR%"=="" (
    set "SOURCE_AUTH=%OPENCODE_CONFIG_DIR%\auth.json"
) else (
    set "SOURCE_AUTH=%USERPROFILE%\.local\share\opencode\auth.json"
)

set "SOURCE_CONFIG=%USERPROFILE%\.config\opencode\opencode.json"

if not exist "%TARGET_DIR%" mkdir "%TARGET_DIR%"

if exist "%SOURCE_AUTH%" (
    copy /Y "%SOURCE_AUTH%" "%TARGET_AUTH%" >nul
)

if exist "%SOURCE_CONFIG%" (
    copy /Y "%SOURCE_CONFIG%" "%TARGET_CONFIG%" >nul
)

endlocal
