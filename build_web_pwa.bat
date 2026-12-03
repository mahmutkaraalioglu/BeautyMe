@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo =====================================================================
echo   CosmeticXAI - Web / iOS PWA Derleme (Flutter Web to backend/web_dist)
echo =====================================================================
echo.

cd mobile_app
call C:\src\flutter\bin\flutter.bat build web --release
if errorlevel 1 (
    echo [HATA] Flutter Web derlemesi basarisiz oldu.
    pause
    exit /b 1
)
cd ..

if exist "backend\web_dist" rmdir /s /q "backend\web_dist"
xcopy /E /I /Y "mobile_app\build\web" "backend\web_dist" >nul
if errorlevel 1 (
    echo [HATA] backend\web_dist kopyalanamadi.
    pause
    exit /b 1
)

echo.
echo [BASARILI] Web / iOS PWA hazir: backend\web_dist\
echo Artik start_public_tunnel.bat calistirdiginizda iPhone Safari'den
echo dogrudan https://xxxx.trycloudflare.com adresi acilabilir!
echo.
pause
