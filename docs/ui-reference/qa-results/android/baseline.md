# Android 基线

- 分支为 `redesing-ui2`，起点为 `af4631c`。开始时源码工作树干净，`docs/ui-reference/` 是用户提供的本地参考。
- GitHub #16 为重构任务。第一阶段范围按本地 Android-first 启动与门禁文档执行。
- 使用 Flutter 3.44.6、Dart 3.12.2。SDK 和包缓存当时配置镜像。项目的 `pubspec.lock` 使用官方源。
- 像素基准为 Pixel 7 AVD，`emulator-5554`，设备类型 `sdk_gphone64_x86_64`，Android API 36，1080 × 2400，420 dpi，Flutter DPR 2.625。
- 界面测试的时钟为北京时间 2026-11-30。数据放在独立 SQLite 测试库，凭据可视状态使用测试替身。系统保护使已解锁的真实保险箱内容无法被正常截图。
- `prototype-audit.json` 来自本地 Edge 以 414 × 844 视口执行原型。覆盖四个主入口、13 个子路由和 43 个状态检查点。该文件记录浏览器原型行为。
- 开始阶段没有连接 Android 真机。用户已确认暂时没有可用真机。

