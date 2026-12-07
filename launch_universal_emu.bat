@echo off
title Universal Emu
set PATH=C:\Users\wande\flutter\bin;%USERPROFILE%\.cargo\bin;%PATH%
cd /d "C:\Users\wande\.gemini\antigravity\scratch\universal-emu\app"
echo Iniciando Universal Emu...
flutter run -d chrome
pause
