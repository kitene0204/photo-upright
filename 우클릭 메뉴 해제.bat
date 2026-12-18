@echo off
chcp 65001 >nul
reg delete "HKCU\Software\Classes\Directory\shell\사진세우기" /f >nul 2>&1
reg delete "HKCU\Software\Classes\SystemFileAssociations\.jpg\shell\사진세우기" /f >nul 2>&1
reg delete "HKCU\Software\Classes\SystemFileAssociations\.jpeg\shell\사진세우기" /f >nul 2>&1
echo 우클릭 메뉴를 없앴어요.
echo.
pause
