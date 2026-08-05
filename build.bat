@echo off
set ANDROID_HOME=C:\Users\SW\AppData\Local\Android\Sdk
D:\flutter\flutter_src\bin\flutter.bat build apk --release --target-platform android-arm64
if %errorlevel%==0 (
  copy /Y build\app\outputs\flutter-apk\app-release.apk MWebReader.apk >nul
  echo APK: MWebReader.apk
)
