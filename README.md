# 사진 세우기

누운 JPG 사진을 다시 압축하지 않고 세우는 프로그램입니다. 자세한 설명은 `사용법.txt`를 보세요.

## 다른 컴퓨터에서 받기

1. 위의 초록색 **Code** 버튼 → **Download ZIP**
2. 압축을 풀어 기존 `사진 세우기 (완성본)` 폴더에 덮어쓰기

## 폰 사진 세우기 (`폰 사진 세우기` 폴더)

USB로 연결한 안드로이드 폰의 누운 세로 사진을 세워서 폰에 다시 넣습니다.

1. 폰에서 USB 디버깅을 켜고 USB로 연결합니다. (adb 필요: Google Platform Tools)
2. `폰 사진 세우기.bat`을 실행하고 폴더 번호를 고릅니다.
3. 원본은 `내 사진\폰 사진 세우기 백업`에 먼저 백업됩니다.

PC용과 달리 가장자리를 자르지 않고 사진 뒤 덧붙임 자료도 유지합니다. 저장 오류가 나는 사진은 건너뛰고 원본을 그대로 둡니다.

`jpegtran.exe`, `jpeg62.dll`은 libjpeg-turbo 3.2.1 (https://github.com/libjpeg-turbo/libjpeg-turbo, BSD 계열 라이선스)의 파일입니다.
This software is based in part on the work of the Independent JPEG Group.
