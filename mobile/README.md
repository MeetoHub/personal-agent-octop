# mobile —— Octop 个人智能体手机端

Flutter 工程，是手机端的唯一真源。原生能力（ADB/Shizuku、无障碍投屏、配对）
由 `native/` 下的 mika-core、mika-phone 编译成 AAR/JAR 后接入。

目录结构与构建命令见 [`docs/personal-agent/repo-layout.md`](../docs/personal-agent/repo-layout.md)。

## 最快上手

```powershell
.\mobile\tools\flutter_dev.ps1 native   # 首次或改了 native/ 之后：重建 AAR/JAR
.\mobile\tools\flutter_dev.ps1 run      # 编译并装到已连接的手机
```

也可以直接用 Flutter 官方命令：

```bash
cd mobile
flutter pub get
flutter run
```
