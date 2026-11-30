# 用旧 Android 工具链（AGP 8.9.1 / Kotlin 2.1.0）预编译原生能力产物，
# 供 Flutter 宿主（mobile/android）以 AAR/JAR 依赖。
# 不改 native/ 下任何源码与 build.gradle。
# 用法：.\mobile\tools\build_native_aar.ps1

$ErrorActionPreference = "Stop"

# ---- 固定路径（改机器只改这一段） ----
$Java    = "C:\Program Files\Microsoft\jdk-17.0.20.101-hotspot"
$Sdk     = "C:\Users\19470\AppData\Local\Android\Sdk"

$Mobile  = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Native  = Join-Path $Mobile "native"
$Libs    = Join-Path $Mobile "android\app\libs"

$env:JAVA_HOME = $Java
$env:ANDROID_HOME = $Sdk
$env:ANDROID_SDK_ROOT = $Sdk
# 缓存放到 E，避免 C/G 被 Gradle 撑满（与本机 flutter_dev.ps1 保持一致）
$env:GRADLE_USER_HOME = "E:\dev\gradle-home"

Push-Location $Native
try {
    & .\gradlew.bat :mika-phone:assembleRelease :mika-core:jar
    if ($LASTEXITCODE -ne 0) { throw "原生模块构建失败" }

    New-Item -ItemType Directory -Force -Path $Libs | Out-Null
    Copy-Item (Join-Path $Native "mika-phone\build\outputs\aar\mika-phone-release.aar") $Libs -Force
    Copy-Item (Join-Path $Native "mika-core\build\libs\mika-core.jar") $Libs -Force

    Get-ChildItem $Libs | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
}
finally {
    Pop-Location
}
