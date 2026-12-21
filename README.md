<div align="center">

<img src="./assets/themes/xuan/assets/logo.png" alt="Robyne" width="128" height="128">

# Robyne

一个用 Flutter 写的音乐播放器。Windows 和 Android 都能跑，插件化接音源。

[English](./README.en.md)

</div>

## 免责声明

本项目仅用于学习 AI coding 技术，不包含任何音乐音源插件，也不提供、存储或分发任何受版权保护的音频内容。音乐资源全部来自用户自行导入的第三方插件，与本项目无关。

用户因使用本项目（包括导入任何插件、获取或播放任何内容）而产生的任何侵权或其他法律问题，由用户自行承担，项目作者不承担任何责任。请在你的所在地法律允许的范围内使用。

欢迎在 [Issues](../../issues) 中提交 bug 反馈和功能优化建议，一起把项目做得更好。

## 它能干什么

Robyne 自己不带任何音源。它提供的是一套插件机制：你导入 JS 插件，它负责跑起来、搜索、拿播放地址、放歌。音乐资源来自插件，插件由你自己管。

- 兼容 MusicFree 风格的 JS 音源插件，支持本地文件、文件夹、URL 三种导入方式
- 搜索、播放队列、播放模式、断点续播
- 歌词（支持偏移微调）和多窗口桌面歌词
- 本地音乐库、歌单、在线歌单收藏
- 下载和音频格式转换
- 可导入的皮肤系统，官方 UI 本身就是一份皮肤
- Windows 桌面增强：托盘、全局快捷键、胶囊窗模式

## 跑起来

需要 Flutter 3.41+（SDK `^3.11.1`）。Windows 端还要 Visual Studio 的 C++ 工具链，因为 QuickJS 原生部分要编译。

```bash
flutter pub get
flutter run -d windows    # 或 -d android
```

Windows 正式包：

```bash
flutter build windows
```

Android 如果在国内网络环境下构建卡住，设置 Flutter 镜像再试：

```bash
set FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

## 加音源

打开「插件」页，选本地文件／文件夹／URL 导入，插件会出现在列表里。导入后到「搜索」页开搜就行。

插件可能要求你填 Cookie、音质之类的用户变量，在插件详情页填。标记为敏感的变量会被 UI 遮蔽。需要注意骗子插件始终是可能的，只装你信得过的。

## 换皮肤

皮肤就是一个带 `theme.json` 的目录，或者打包成 `.rtheme`（本质是个 zip）。最小可用版本只有两个字段：

```json
{
  "id": "mytheme",
  "name": "我的第一个皮肤"
}
```

**皮肤是纯数据，不含可执行代码**，所以一个皮肤没有能力损害你的设备。缺的字段自动回退到内置默认值，你不会因为少写一个字段就白屏。

想正经写皮肤看 [docs/THEME_AUTHORING.md](./docs/THEME_AUTHORING.md)，内置的 [`assets/themes/`](./assets/themes/) 也是很好的参考。

## 项目结构

按 Clean Architecture 分层，每个 feature 一个目录：

```
lib/
  app/          应用外壳、路由、桌面窗口控制
  core/theme/   皮肤引擎（token、材质、导入导出）
  features/     discover library player lyrics playlists
                 plugin search settings downloads tray
native/sqlite3/  Android 用的 SQLite 源码
```

技术栈：Flutter + Riverpod + media_kit（播放）+ drift/SQLite（本地存储）+ QuickJS（插件运行时）。

## 测试

```bash
flutter test
```

约 550 个用例，覆盖 UI、业务需求、皮肤解析和安全边界。

## 构建产物

```bash
flutter build windows --release   # build/windows/x64/runner/Release/
flutter build apk --release       # build/app/outputs/flutter-apk/app-release.apk
flutter build macos --release     # build/macos/Build/Products/Release/
```

Windows 的产物是一个目录（exe + DLL + `data/`），必须整个目录才能运行。发布时
它既会打成 zip（绿色版），也会做成安装包：

```powershell
./tool/build_windows_installer.ps1   # build/windows/installer/Robyne-Setup-<version>.exe
```

构建安装包需要 Inno Setup 6：`winget install --id JRSoftware.InnoSetup -e`。
安装包双击即可装好，默认装到 `%LOCALAPPDATA%\Programs\Robyne`（不需要管理员），
创建开始菜单快捷方式并在「设置 → 应用」里登记卸载项；歌单、插件等数据在
`%APPDATA%\com.robyne\robyne`，卸载不会删除。

打 tag 会自动构建 Windows、Android 和 macOS 并发布到 GitHub Releases：

```bash
git tag v1.0.0 && git push origin v1.0.0
```

### macOS 未经测试

仓库里有 `macos/` 平台目录，CI 每次都会编译它，但**目前没有人在 Mac 上真
正运行过 Robyne**。编译通过只能说明平台目录和依赖对得上，不能说明播放、
托盘、插件这些真的能用。

macOS 的产物（`robyne-macos-unsigned-*.zip`）**照常发布**，为的是让有 Mac
的人不必从源码构建就能试跑，但它是**未签名、未公证**的，打开会遇到系统拦
截。release notes 里写明了解除拦截的步骤。

#### 怎么绕过 macOS 的拦截

因为这个包既没签名也没公证，macOS 会拒绝它启动。按下面顺序试：

1. 打开「系统设置 → 隐私与安全性」，滚到「安全性」一栏，出现提示后点
   **「仍要打开」**。（macOS 13 Ventura 及以后是这里；旧版本可以试试右键
   应用图标选「打开」，但新系统上这个入口不一定还在。）
2. 如果系统提示**「已损坏，无法打开，您应该将它移到废纸篓」**且不给任何打开
   选项 —— 那是 quarantine 属性导致的，跟包本身没损坏无关。在终端执行：

   ```bash
   xattr -cr /Applications/robyne.app
   ```

   注意把路径换成你实际放置 `robyne.app` 的位置。

如果你试了，欢迎提 issue 说明哪些功能能用、哪些不能——那是把 macOS 变成正式
支持平台的第一步。

正式支持还需要 Apple Developer Program（年费）做签名和公证，否则用户首次
打开就要走上面这些旁路步骤。详见
[docs/RELEASING.md](./docs/RELEASING.md)。

### Android 签名

发布版由 CI 用项目自己的密钥签名，下载安装即可。

Fork 后自己发版的话，CI 拿不到本仓库的密钥，会回退到 debug key 并告警——
那样打出的 APK 能装但不适合分发。配置方式见
[docs/RELEASING.md](./docs/RELEASING.md)。

## TODO
- [ ] 头尾跳过一段时间功能
- [ ] 导入其他平台歌单

## 状态

能日常使用，但仍在开发中。有些社区插件因为用了未支持的 API 会跑不起来，详见 [docs/plugin_compatibility_matrix.md](./docs/plugin_compatibility_matrix.md)。

## 许可

见 [LICENSE](./LICENSE)。第三方依赖按各自许可执行，仓库里已 vendored 的部分（SQLite、QuickJS、JS vendor）按其原始许可来。
