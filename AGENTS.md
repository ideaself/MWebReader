# AGENTS.md

Flutter Android-only app（MWebReader，包名 `m_web_reader` / `com.mwebreader.app`）。GitHub 仓库 `ideaself/MWebReader`，master 分支。UI 为中文，应用显示名 MWebReader。

## 环境（Windows，非常规路径，别猜）

- Flutter：`D:\flutter\flutter_src\bin\flutter.bat`（不在 PATH；镜像走 mirrors.cloud.tencent.com）
- Android SDK：`D:\DevCache\Android\Sdk`（见 `android/local.properties` 的 `sdk.dir`，构建实际以它为准）
- adb：`D:\DevCache\Android\Sdk\platform-tools\adb.exe`（不在 PATH）
- `build.bat` / `build_flutter.ps1` 里的 `ANDROID_HOME=C:\Users\SW\AppData\Local\Android\Sdk` 是错的旧路径，但无害（local.properties 优先），不要"修复"它

## 构建 / 验证

- 唯一可靠验证 = 构建 + adb 安装到手机。测试目录只有一个冒烟测试；`flutter analyze` 有大量存量警告/错误（`tmp_tools/old_reader.dart` 是已 gitignore 的死代码，lib 里有 unused/deprecated 项），改动后只对比"新增问题"
- 构建：`build.bat` 或 `build_flutter.ps1` = `flutter build apk --release --target-platform android-arm64`（**必须** arm64-only，fat 包 53MB 不必要）
- **Flutter Gradle 插件强制输出名 `app-release.apk`**，gradle 里改 `outputFileName` 无效；脚本构建后拷贝为根目录 `MWebReader.apk`（已被 `*.apk` gitignore）
- 装机：`adb install -r build\app\outputs\flutter-apk\app-release.apk`（release 签名后覆盖安装需先卸载旧版）
- 发版：改 `pubspec.yaml` 的 `version:`（About 页经 package_info_plus 自动同步，无需改代码）→ 推 `git tag vX.Y.Z && git push origin vX.Y.Z` → **GitHub Actions 自动构建并上传 Release**（`.github/workflows/release.yml`，可手动触发）；本地构建用 `gh release create` 的话注意产物在 `build\app\outputs\flutter-apk\app-release.apk`（CI 重命名为 MWebReader.apk）
- 签名：本地 `android/key.properties`（gitignored，keystore 在 `D:\DevCache\Android\keystore\`）+ GitHub Secrets（MWEBREADER_*）双通道；gradle 无 key.properties 时回退 debug 签名
- 提交信息用中文（与 git log 风格一致）

## 架构要点

- `lib/pages/reader_page.dart` 是核心：WebView 阅读器，注入 JS 实现查词/整句翻译/长按/滚动位置保存/捏合缩放
- **缩放实现很脆弱，是本仓库最重要的历史教训**：缩放用 `document.documentElement.style.zoom`，并给所有 `position: fixed` 弹层设补偿 `zoom: 1/z`（按 1× 渲染，位置与坐标计算才正确）。唯一例外是 ≥97%×97% 视口的全屏覆盖层（背板/wrapper，`isCover`）——补偿会让 inset:0 容器缩小到盖不住屏；其内部真正的弹窗主体由 `tuneCover` 找最大可见非覆盖元素单独补 `1/z`。判定每个元素只做两次（插入时 + 600ms 稳定复检，覆盖入场动画），之后冻结结论防反复横跳。覆盖范围：初始化时对 body 做有上限的 DFS 全扫 + MutationObserver `{childList:true, subtree:true}` 监听动态弹层——**必须 subtree**，只看 body 直接子节点会漏掉 portal 容器挂载的弹窗（漏掉的按主缩放渲染、过大超出右缘，1.10.0 及之前的顽疾）；扫描护栏 MAX_SCAN=400、`__zoomScanned__` 去重。调试开关 `_kZoomDebugLogs`（reader_page.dart），开启时判定经 ReaderChannel 上报，logcat 过滤 `zoomDebug`。**禁止改回 `transform: scale`**——任何非 none 的 transform 会把 fixed 弹层钉在 body 左上角；纯 CSS zoom 会让 `getBoundingClientRect` 膨胀、JS 测量的动画坐标错乱。**也禁止回到"选择性补偿/居中大弹层跟随主缩放"方案**（7350d30→1.10.0 实测：知乎评论弹窗与"查看全部回复"错位/过大/被裁，用户明确否决）。缩放范围 0.3–5.0，按站点持久化
- 电脑模式 = 桌面 UA + 每站点开关（StorageService）；弹层一律按 1× 渲染（比缩放后的内容小，属预期取舍）
- 设置页备份导出文件名前缀 `mwebreader_backup_<timestamp>.json`；导入后首页在从设置页返回时刷新收藏/历史/生词（home_page.dart 里 await push 后 reload）
- 数据层：`lib/services/storage_service.dart` 封装 shared_preferences；本地词典走 jsmdict + 本地 loopback HTTP 服务
- `android/app/src/main/kotlin/com/mwebreader/app/MainActivity.kt`；`android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` 已入库，flutter build 会重新生成

## 命名约定

- 仓库原名为 yuejie / web_reader_app，已全部改名，不要重新引入旧名（`netread`、`阅界`、`web_reader_app`）
- 系列品牌：M 前缀（MDict、MWebReader）；Dart 包名 snake_case，applicationId 无下划线
