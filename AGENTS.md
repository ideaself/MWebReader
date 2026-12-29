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
- **缩放实现很脆弱，是本仓库最重要的历史教训**。1.10.2 用真机（adb + WebView 远程调试 + CDP）实测后重写了弹层处理，先记住这些**实测事实**（旧文档里"补偿会让 inset:0 容器缩小到盖不住屏"是错的）：
  - 缩放用 `document.documentElement.style.zoom = z`；CSS px 的渲染尺寸 = `CSS px × z`，`getBoundingClientRect()` 返回的就是这个渲染值。
  - rect 空间 = **可见客户区**，1:1（实测手机 385×730 CSS px）；而 `window.innerWidth/innerHeight` 是**布局视口**，本 WebView 上 ≈ `设备宽 × z`（z=0.52→629×1192，z=1→1210×2292，z≥1.27 钳到 1541×2918），远大于可见客户区。
  - `position: fixed` 的盒子按**布局视口**铺开，全屏背板/容器因此比屏幕大得多；给这种元素加 `zoom: 1/z` **不会**让它的盒子缩小（盒尺寸由包含块决定），但会让整层内容放大 1/z 倍。
- 弹层处理规则（`_setupZoomListener` 注入的 JS）：
  - **占满布局视口的浮层**（`isViewportFilling`：宽在视口 97%~103%、高 ≥97%）= 背板/全屏容器 → **不补偿**，改为**锚定到可见客户区**：`left/top=0`、`width=clientWidth/z`、`height=clientHeight/z`（`!important`，原值存 `__zoomAnchorSaved__`）。该层盒=屏幕后，内容按主缩放重排进屏幕：字号与正文一致、完整可见可滚动。知乎评论弹窗（`div.css-zbtg51`，fixed、z-index 203）即此类。
  - **宽度上限不能省**：只判下限会把"放大后比视口还宽"的定宽弹窗（688px 弹窗在 z=2.5 时 rect 宽 1720）误判成背板 → 不补偿、按主缩放渲染 → 字体特大 + 右侧被裁。这正是 1.10.1 及更早的病根。
  - **其余 fixed 浮层**（小型弹层/媒体查看器）保留 `zoom: 1/z` 补偿（按 1× 渲染）。
  - **禁止再引入 `tuneCover` 式"在全屏层里挑一个最大元素补 1/z"**：只补一部分会让同一弹窗出现"一半 1×、一半主缩放"的混排（实测知乎评论弹窗：正文 1.92×铺满、其余 0.52×，即"字体特大 + 显示不全"）。
  - 每个元素判两次（插入时 + 600ms 稳定复检，覆盖入场动画/异步内容）后冻结结论；不可见元素（`isViewportFilling` 返回 null）先不判，等复检。
  - 覆盖范围：初始化时对 body 做有上限的 DFS 全扫 + MutationObserver `{childList:true, subtree:true}`——**必须 subtree**，只看 body 直接子节点会漏掉 portal 容器里的弹窗；护栏 MAX_SCAN=400、`__zoomScanned__` 去重；另监听 `resize` 重算锚定。
  - **禁止改回 `transform: scale`**——任何非 none 的 transform 会把 fixed 弹层钉在 body 左上角做参照。
- 真机调试（改缩放/弹层时强烈建议，别靠猜 DOM 结构）：`_kZoomDebugLogs`（reader_page.dart）开启时判定经 ReaderChannel 上报，logcat 过滤 `zoomDebug`；`flutter build apk --release --target-platform android-arm64 --dart-define=WEBVIEW_DEBUG=true` 打开 WebView 远程调试（`_kWebViewDebug`），再 `adb forward tcp:9222 localabstract:webview_devtools_remote_<pidof com.mwebreader.app>` 用 CDP 的 `Runtime.evaluate`/`Page.captureScreenshot` 量真实弹层的 rect/font-size 并截图比对。
- 缩放范围 0.3–5.0，按站点持久化
- 电脑模式 = 桌面 UA + 每站点开关（StorageService）；弹层按主缩放/1× 混合渲染见上（不再"一律 1×"）
- 知乎新版 TShape 左侧导航栏：去左栏与横向锁定在 `lib/services/zhihu_layout_script.dart`（`kZhihuLayoutFixScript`），仅在 `*.zhihu.com` 注入（`onPageStarted`/`onPageFinished`/`onUrlChange`）。正文列宽必须用 `document.documentElement.clientWidth / zoom`（可见客户区），不能用 `100vw` 或 `innerWidth`（后者是布局视口，远大于可见区）
- 设置页备份导出文件名前缀 `mwebreader_backup_<timestamp>.json`；导入后首页在从设置页返回时刷新收藏/历史/生词（home_page.dart 里 await push 后 reload）
- 数据层：`lib/services/storage_service.dart` 封装 shared_preferences；本地词典走 jsmdict + 本地 loopback HTTP 服务
- WebView Cookie 持久化：`webview_flutter_android` 原生层不暴露也不调用 `CookieManager.flush()`，App 退后台/被杀会丢未落盘的登录 Cookie。`MainActivity.kt` 通过 MethodChannel `mwebreader/cookies`（`flush`）并在 `onPause/onStop/onDestroy` 强制落盘；`reader_page.dart` 在 `onPageFinished`、生命周期暂停、dispose 及每 15s 定时调用。不要删这段，否则知乎等站点换包重装后会频繁掉登录
- `android/app/src/main/kotlin/com/mwebreader/app/MainActivity.kt`；`android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` 已入库，flutter build 会重新生成

## 命名约定

- 仓库原名为 yuejie / web_reader_app，已全部改名，不要重新引入旧名（`netread`、`阅界`、`web_reader_app`）
- 系列品牌：M 前缀（MDict、MWebReader）；Dart 包名 snake_case，applicationId 无下划线
