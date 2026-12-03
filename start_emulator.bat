@echo off
title CosmeticXAI - Android Emulator (Webcam Enabled)
"%LOCALAPPDATA%\Android\Sdk\emulator\emulator.exe" -avd Pixel_3a_API_34_extension_level_7_x86_64 -no-snapshot-load -camera-back webcam0 -camera-front none
