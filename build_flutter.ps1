$env:ANDROID_HOME = 'C:\Users\SW\AppData\Local\Android\Sdk'
& 'D:\flutter\flutter_src\bin\flutter.bat' build apk --release --target-platform android-arm64
if ($LASTEXITCODE -eq 0) {
    Copy-Item build\app\outputs\flutter-apk\app-release.apk MWebReader.apk -Force
    Write-Host "APK: MWebReader.apk"
}
