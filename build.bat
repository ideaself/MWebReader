@echo off
set ANDROID_HOME=D:\DevCache\Android\Sdk
call D:\flutter\flutter_src\bin\flutter.bat build apk --release --target-platform android-arm64
if %errorlevel%==0 (
  copy /Y build\app\outputs\flutter-apk\app-release.apk MWebReader.apk >nul
  echo APK: MWebReader.apk
)
