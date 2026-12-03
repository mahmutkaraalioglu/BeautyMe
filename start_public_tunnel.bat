@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo =====================================================================
echo   CosmeticXAI - Ucretsiz Guvenli Internet Tuneli (Cloudflare HTTPS)
echo =====================================================================
echo.
echo [Guvenlik] Sunucu yalnizca 127.0.0.1:8000 uzerinde yerel calisir;
echo            modem portu acilmaz, ev IP adresiniz gizlenir,
echo            Swagger /docs kapatilir ve hiz siniri (rate-limit) aktif olur.
echo.

set "CF_BIN=cloudflared"
where cloudflared >nul 2>nul
if errorlevel 1 (
    if exist "C:\Program Files (x86)\cloudflared\cloudflared.exe" (
        set "CF_BIN=C:\Program Files (x86)\cloudflared\cloudflared.exe"
    ) else if exist "C:\Program Files\cloudflared\cloudflared.exe" (
        set "CF_BIN=C:\Program Files\cloudflared\cloudflared.exe"
    ) else (
        echo [HATA] cloudflared bulunamadi!
        echo Kurmak icin PowerShell'de calistirin: winget install --id Cloudflare.cloudflared
        pause
        exit /b 1
    )
)

echo [1/2] Guvenli CosmeticXAI Backend arka planda baslatiliyor...
start /min "CosmeticXAI Secure Backend" /D "%~dp0backend" cmd /k "set COSMETICXAI_PUBLIC_MODE=1 && venv\Scripts\uvicorn.exe api.main:app --host 127.0.0.1 --port 8000"

timeout /t 4 /nobreak >nul

echo [2/2] Cloudflare HTTPS Tuneli aciliyor...
echo.
echo =====================================================================
echo   DIKKAT: Telefona http://127.0.0.1:8000 YAZMAYIN (o sadece PC icindir)!
echo   Asagida kutu icinde cikacak  https://xxxx.trycloudflare.com  linkini
echo   telefonunuzda (iPhone Safari / Android Chrome) acin!
echo =====================================================================
echo.
"%CF_BIN%" tunnel --protocol http2 --url http://127.0.0.1:8000
pause
