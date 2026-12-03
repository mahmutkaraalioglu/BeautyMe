@echo off
title CosmeticXAI - Flutter Mobile App
set PATH=C:\src\flutter\bin;%PATH%
cd /d "%~dp0mobile_app"
echo Running CosmeticXAI on connected Android Emulator...
flutter run
pause
