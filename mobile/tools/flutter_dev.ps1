# Flutter 版手机端一键开发链（Windows 本机）
# 工程根目录 = mobile/（本脚本的上一级），可整仓移动，无需改路径
# 用法：
#   .\mobile\tools\flutter_dev.ps1 phone           列出已连接手机
#   .\mobile\tools\flutter_dev.ps1 pair <IP:端口> <配对码>
#   .\mobile\tools\flutter_dev.ps1 build           编译 debug APK
#   .\mobile\tools\flutter_dev.ps1 run             编译 + 装到手机 + 启动（最常用）
#   .\mobile\tools\flutter_dev.ps1 native          只重建原生 AAR/JAR
#   .\mobile\tools\flutter_dev.ps1 shot <文件名>    截屏到 mobile\shots\
#   .\mobile\tools\flutter_dev.ps1 log             跟踪 App 日志
#   .\mobile\tools\flutter_dev.ps1 analyze         静态检查
#   .\mobile\tools\flutter_dev.ps1 test            跑 Dart 测试
#   .\mobile\tools\flutter_dev.ps1 clean           清理构建产物

param(
    [Parameter(Position = 0)][string]$Action = "run",
    [Parameter(Position = 1)][string]$Arg1,
    [Parameter(Position = 2)][string]$Arg2
)

$ErrorActionPreference = "Stop"

# ---- 固定路径（改机器只改这一段） ----
$Flutter = "E:\dev\flutter\bin\flutter.bat"
$Sdk     = "C:\Users\19470\AppData\Local\Android\Sdk"
$Adb     = "$Sdk\platform-tools\adb.exe"
$Java    = "C:\Program Files\Microsoft\jdk-17.0.20.101-hotspot"
$Scrcpy  = "C:\dev\tools\scrcpy-win64-v2.4\scrcpy.exe"

# ---- 随仓库走的路径（不用改） ----
$Project = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Pkg     = "com.octop.mobile.debug"
$Act     = "com.octop.mobile.MainActivity"
$Apk     = "$Project\build\app\outputs\flutter-apk\app-debug.apk"

# 缓存全部放 E，避免 C/G 被 Flutter 与 Gradle 撑满
$env:JAVA_HOME = $Java
$env:ANDROID_HOME = $Sdk
$env:ANDROID_SDK_ROOT = $Sdk
$env:PUB_CACHE = "E:\dev\pub-cache"
$env:GRADLE_USER_HOME = "E:\dev\gradle-home"
$env:FLUTTER_STORAGE_BASE_URL = "https://storage.flutter-io.cn"
$env:PUB_HOSTED_URL = "https://pub.flutter-io.cn"

function Get-Device {
    $lines = @(& $Adb devices | Select-Object -Skip 1 | Where-Object { $_ -match "device$" })
    if ($lines.Count -eq 0) { throw "没有已连接的手机。先在手机上开无线调试，然后 .\mobile\tools\flutter_dev.ps1 pair <IP:端口> <配对码>" }
    return (($lines[0] -split "\s+")[0])
}

function Invoke-Build {
    $libs = Join-Path $Project "android\app\libs"
    $aar = Join-Path $libs "mika-phone-release.aar"
    $jar = Join-Path $libs "mika-core.jar"
    if (-not (Test-Path $aar) -or -not (Test-Path $jar)) {
        Write-Host "原生产物缺失，先构建 mika-phone AAR / mika-core JAR..." -ForegroundColor Yellow
        & (Join-Path $PSScriptRoot "build_native_aar.ps1")
    }
    Push-Location $Project
    try { & $Flutter build apk --debug }
    finally { Pop-Location }
}

switch ($Action) {

    "phone" { & $Adb devices -l }

    "pair" {
        if (-not $Arg1 -or -not $Arg2) { throw "用法: .\mobile\tools\flutter_dev.ps1 pair 192.168.1.126:35929 123456" }
        & $Adb pair $Arg1 $Arg2
        Start-Sleep -Seconds 2
        $svc = (& $Adb mdns services) | Where-Object { $_ -match "_adb-tls-connect" } | ForEach-Object { ($_ -split "\s+")[0] }
        if ($svc) { & $Adb connect $svc }
        & $Adb devices -l
    }

    "build" { Invoke-Build }

    "native" { & (Join-Path $PSScriptRoot "build_native_aar.ps1") }

    "run" {
        Invoke-Build
        $d = Get-Device
        & $Adb -s $d install -r $Apk
        & $Adb -s $d shell am start -n "$Pkg/$Act"
        Write-Host "已启动。日志: .\mobile\tools\flutter_dev.ps1 log" -ForegroundColor Green
    }

    "screen" {
        $d = Get-Device
        & $Scrcpy --serial $d --max-size 1024 --no-audio --window-title "Octop Flutter"
    }

    "shot" {
        $name = if ($Arg1) { $Arg1 } else { "shot-$(Get-Date -Format HHmmss)" }
        $dir = Join-Path $Project "shots"
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $d = Get-Device
        & $Adb -s $d exec-out screencap -p > (Join-Path $dir "$name.png")
        Write-Host (Join-Path $dir "$name.png")
    }

    "log" {
        $d = Get-Device
        & $Adb -s $d logcat -v time --pid=$(& $Adb -s $d shell pidof $Pkg)
    }

    "analyze" {
        Push-Location $Project
        try { & $Flutter analyze }
        finally { Pop-Location }
    }

    "test" {
        Push-Location $Project
        try { & $Flutter test }
        finally { Pop-Location }
    }

    "clean" {
        Push-Location $Project
        try { & $Flutter clean }
        finally { Pop-Location }
    }

    "doctor" { & $Flutter doctor -v }

    "uninstall" {
        $d = Get-Device
        & $Adb -s $d uninstall $Pkg
    }

    default {
        Write-Host "未知动作: $Action。可用: phone / pair / build / run / screen / shot / log / analyze / test / clean / doctor / uninstall"
    }
}
