@echo off
setlocal
pushd "%~dp0" || exit /b 1
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; $zip='release\Homgard-ZH-1.0.9-v1.2.zip'; if ((Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash -ne (Get-Content -LiteralPath 'release\SHA256SUMS.txt' -Raw).Substring(0,64)) {throw 'ZIP checksum mismatch'}; Expand-Archive -LiteralPath $zip -DestinationPath 'play' -Force"
if errorlevel 1 (
    popd
    pause
    exit /b 1
)
start "" "%CD%\play\Homgard-ZH.exe"
popd
