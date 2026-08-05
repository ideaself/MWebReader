# MWebReader

M 系列 · 专注英文网页阅读与翻译学习

## 简介

一款用 Flutter 打造的网页阅读器，专为阅读英文网页设计：内置浏览器阅读、单击查词、长按翻译、生词本，边读边学。

## 功能

- 收藏网页（分组管理）
- 浏览历史记录
- 单击单词查词典
- 长按句子翻译
- 整页翻译（中英对照）
- 字号 / 行距调节
- 桌面网站切换
- 夜间模式
- 阅读进度记忆
- 阅读时长统计
- 生词本
- 本地 MDX 词典支持
- 数据导入导出

## 服务

- 在线词典：dictionaryapi.dev、Bing
- 翻译服务：MyMemory、Google Translate、DeepSeek
- 本地词典：MDX / MDD 格式

## 技术栈

- Flutter（Material 3）
- webview_flutter 内嵌浏览器
- share_plus、file_picker、path_provider

## 构建

Windows 环境：

```
build.bat        # 或
.\build_flutter.ps1
```

产物 `MWebReader.apk`（release，arm64-only，独立签名密钥）。

也可以直接：

```
flutter build apk --release --target-platform android-arm64
```

签名：有 `android/key.properties`（本地）或 GitHub Secrets（CI）时用 release 密钥，否则回退 debug 签名。

发版：改 `pubspec.yaml` 的 `version:` → 推 `vX.Y.Z` tag → GitHub Actions 自动构建并上传 Release。

## 系列

M 系列应用：MDict（词典）、MWebReader（网页阅读）。
