@echo off
chcp 65001 >nul
rem 폴더를 마우스 오른쪽 단추로 눌렀을 때 "사진 세우기" 메뉴를 추가합니다. (현재 사용자만, 관리자 권한 필요 없음)
set "BAT=%~dp0사진 세우기.bat"
if not exist "%BAT%" (
  echo 사진 세우기.bat 을 찾을 수 없어요. 이 파일을 사진 세우기 폴더 안에서 실행해 주세요.
  pause
  exit /b 1
)
reg add "HKCU\Software\Classes\Directory\shell\사진세우기" /ve /d "사진 세우기" /f >nul
reg add "HKCU\Software\Classes\Directory\shell\사진세우기" /v Icon /d "%~dp0icon.ico" /f >nul
reg add "HKCU\Software\Classes\Directory\shell\사진세우기\command" /ve /d "\"%BAT%\" \"%%1\"" /f >nul
reg add "HKCU\Software\Classes\SystemFileAssociations\.jpg\shell\사진세우기" /ve /d "사진 세우기" /f >nul
reg add "HKCU\Software\Classes\SystemFileAssociations\.jpg\shell\사진세우기" /v Icon /d "%~dp0icon.ico" /f >nul
reg add "HKCU\Software\Classes\SystemFileAssociations\.jpg\shell\사진세우기\command" /ve /d "\"%BAT%\" \"%%1\"" /f >nul
reg add "HKCU\Software\Classes\SystemFileAssociations\.jpeg\shell\사진세우기" /ve /d "사진 세우기" /f >nul
reg add "HKCU\Software\Classes\SystemFileAssociations\.jpeg\shell\사진세우기" /v Icon /d "%~dp0icon.ico" /f >nul
reg add "HKCU\Software\Classes\SystemFileAssociations\.jpeg\shell\사진세우기\command" /ve /d "\"%BAT%\" \"%%1\"" /f >nul
echo.
echo 등록했어요. 이제 폴더를 마우스 오른쪽 단추로 누르면 "사진 세우기"가 보여요.
echo (윈도우 11에서는 "더 많은 옵션 표시"를 누르면 나와요.)
echo 사진 세우기 폴더를 다른 곳으로 옮기면 이 파일을 다시 실행해 주세요.
echo.
pause
