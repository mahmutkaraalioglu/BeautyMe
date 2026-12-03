@echo off
title BeautyMe - Flutter Mobile App
set PATH=C:\src\flutter\bin;%PATH%
cd /d "%~dp0mobile_app"
echo Running BeautyMe on connected Android Emulator...
flutter run
pause
