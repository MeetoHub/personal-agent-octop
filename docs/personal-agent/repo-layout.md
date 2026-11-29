# 仓库目录结构与构建入口

> 写于 2026-11-29。手机端（Flutter + 原生能力模块）已并入本仓库 `mobile/`，
> 原 `个人智能体开发/app` 独立仓库降为历史备份，不再作为开发入口。

---

## 一、顶层结构

```
octop/                        本仓库（fork：MeetoHub/personal-agent-octop）
├── src/                      后端 Python 包（Octop 本体 + 个人智能体改造）
├── dashboard/                管理端（Vite + React + TypeScript）
├── desktop/                  桌面端（Electron，含 NSIS 打包）
├── plugins/                  插件与市场专家
├── deploy/ · fnos/           部署与 fnOS 原生包
├── docs/                     文档（personal-agent/ 下是本项目设计与流程）
│   └── personal-agent/
│       └── repo-layout.md    ← 本文件
├── scripts/ · tests/         脚本与测试
└── mobile/                   ★ 手机端（Flutter 工程 + 原生模块源码 + 构建脚本）
```

## 二、`mobile/` 内部

```
mobile/
├── lib/                      Dart 源码（页面、状态、API、主题、组件）
├── test/                     Dart 测试
├── assets/                   图标、插画、SVG（含 1.7 MB 的 mascot PNG）
├── android/                  Flutter 的 Android 壳（Gradle 9.3.1 / AGP 9.3.1 / KGP 2.4.20）
│   ├── app/src/main/kotlin/com/octop/mobile/   平台通道（Native、媒体、悬浮窗、健康等）
│   ├── app/src/main/res/                      资源与清单
│   └── app/libs/            ← 构建期生成，不入库：mika-phone-release.aar、mika-core.jar
├── native/                   原生能力模块（独立 Gradle 构建，AGP 8.9.1 / Kotlin 2.1.0）
│   ├── mika-core/            Kotlin/JVM：ADB、Shizuku、内置 shell、配对
│   ├── mika-phone/           Android library：无障碍、投屏 PiP、屏幕地图、配对流程
│   ├── gradlew · gradle/     wrapper（jar 入库，可直接构建）
│   ├── settings.gradle.kts   只含 :mika-core、:mika-phone（原 :app 已移除）
│   └── gradle.properties     含 android.overridePathCheck=true（路径含中文必需）
├── tools/
│   ├── flutter_dev.ps1       日常开发入口（run/build/analyze/test/log/shot…）
│   └── build_native_aar.ps1  重建 mika AAR/JAR 并拷到 android/app/libs
├── pubspec.yaml · pubspec.lock
└── README.md
```

### 哪些是源码，哪些是产物

| 类型 | 路径 | 是否入库 |
|---|---|---|
| Dart 源码 | `lib/`、`test/` | 是 |
| Android 壳源码 | `android/app/src/`、`android/*.gradle.kts` | 是 |
| 资源 | `assets/`、`android/app/src/main/res/` | 是（mascot PNG 1.7 MB 是大头） |
| 锁文件 | `pubspec.lock` | 是（可复现构建需要） |
| 原生模块源码 | `native/mika-core/`、`native/mika-phone/` | 是 |
| Flutter 构建产物 | `build/`、`.dart_tool/`、`.flutter-plugins-dependencies` | 否（`.gitignore`） |
| 原生预编译产物 | `android/app/libs/*.aar`、`*.jar` | 否（`mobile/.gitignore`） |
| Gradle / Kotlin 缓存 | `android/.gradle/`、`android/.kotlin/`、`native/*/build/` | 否 |
| Gradle wrapper（Flutter 侧） | `android/gradlew`、`gradle-wrapper.jar` | 否（Flutter 工具链会重新生成） |
| Gradle wrapper（native 侧） | `native/gradlew`、`native/gradle/wrapper/gradle-wrapper.jar` | 是 |

入库体积：`mobile/` 共 305 个文件、约 4.5 MB（其中 Flutter 部分 178 文件 3.4 MB，
原生模块 127 文件 1.2 MB）。

## 三、各部分构建 / 运行

### 后端（Python）

```bash
uv sync                 # 或 make install
make dev                # 同时起后端 + 前端开发服务器
# 单独：
make dev-backend        # 后端热重载
make test               # 全量测试；make test-fast 跳过慢测
```

### 管理端（dashboard）

```bash
cd dashboard
npm install
npm run dev             # http://localhost:5173
npm run build           # tsc -b && vite build
```

### 手机端（Flutter）

```powershell
# 一键链（Windows 本机，推荐）
.\mobile\tools\flutter_dev.ps1 run      # 编译 debug APK + 安装 + 启动
.\mobile\tools\flutter_dev.ps1 build    # 只编译
.\mobile\tools\flutter_dev.ps1 log      # 跟踪日志
.\mobile\tools\flutter_dev.ps1 analyze  # 静态检查
.\mobile\tools\flutter_dev.ps1 test     # Dart 测试
```

```bash
# 等价的原生命令
cd mobile
flutter pub get
flutter build apk --debug
flutter run
```

前置条件：

- Flutter 3.50.1（Gradle ≥ 9.3.1、AGP ≥ 9.1.1、KGP ≥ 2.4.10），`android/local.properties` 里的 `flutter.sdk` 需指向本机 SDK。
- JDK 17；`android/local.properties` 的 `sdk.dir` 指向 Android SDK。
- 国内网络：`FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`、`PUB_HOSTED_URL=https://pub.flutter-io.cn`；
  Gradle 仓库已把阿里云镜像排在最前（`android/settings.gradle.kts`）。
- 仓库路径含中文时，native 侧必须保留 `android.overridePathCheck=true`。

### 原生模块（mika-core / mika-phone）

只在**改了 `mobile/native/` 下源码**时才需要重跑：

```powershell
.\mobile\tools\build_native_aar.ps1
```

它等价于：

```bash
cd mobile/native
./gradlew :mika-phone:assembleRelease :mika-core:jar
cp mika-phone/build/outputs/aar/mika-phone-release.aar ../android/app/libs/
cp mika-core/build/libs/mika-core.jar                  ../android/app/libs/
```

产物不进仓库，所以**干净 clone 后第一次构建必须先跑一次**（`flutter_dev.ps1 run`
发现产物缺失会自动先调它）。

### 桌面端

```bash
cd desktop && npm install && npm run dev
```

## 四、日常开发流程

1. 拉分支：`git switch -c feat/xxx`（基线是 `main`；手机端迭代用 `chore/merge-mobile` 合入后以 `main` 为准）。
2. 改 Dart/Android 壳：直接 `.\mobile\tools\flutter_dev.ps1 run`，热重载用 `flutter run` 的 `r`。
3. 改原生能力（`mobile/native/`）：先 `.\mobile\tools\build_native_aar.ps1`，再 `run`。
4. 提交前：`.\mobile\tools\flutter_dev.ps1 analyze` + `test`；后端改动跑 `make test-affected`。
5. 提交信息沿用仓库风格（`feat(mobile):` / `fix(mobile):` / `chore(mobile):`）。
6. 不要提交 `build/`、`.dart_tool/`、`android/app/libs/*.aar|jar`、`local.properties`。

## 五、与旧仓库的关系

- 手机端源码原本在独立仓库 `个人智能体开发/app`（分支 `feature/flutter`，
  最后工作快照在 `wip/flutter-preserve`）。2026-11-29 用
  `git filter-repo --subdirectory-filter flutter_app` 保留历史后并入本仓库 `mobile/`。
- 并入时只带了受版本管理的源文件；`app` 仓库里的旧 Compose 应用壳、`nas/`、
  根 Gradle 工程与文档没有并入（Flutter 已取代它们）。
- `个人智能体开发/app` 停止开发，仅作备份；**改手机端一律改本仓库 `mobile/`**。
