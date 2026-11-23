# Assistance Web 与 iPhone PWA

## 兼容性评估

Web 使用同一个 `lib/main.dart`、模块注册表、GoRouter、设计系统和 SQLite 表结构。本次采用 Flutter 3.47.2 和 Dart 3.13.2，Web SQLite 依赖要求 Dart 3.12 或更新版本。

| 功能 | Web 处理 |
| --- | --- |
| 首页、导航、工具详情、主题、个人资料 | 复用 Flutter 页面及浏览器文件选择。 |
| 周期记账 | 在 Web SQLite 中记录周期、阶段和收支，复用现有统计。 |
| 生理期记录 | 在 Web SQLite 中保存记录，复用日历和统计。 |
| 密码保险箱 | 复用主密码、Argon2id 与 AES-GCM，密文保存在浏览器。Windows 分类快捷方式仅在 Windows 应用提供，可在 PWA 中从工具箱进入对应分类。 |
| 资讯查询 | 进入页面后自动显示随站点部署的榜单快照和抓取时间。可点「打开原始榜单」查看实时数据。 |
| 数据备份 | 浏览器下载 JSON，并从所选 JSON 文件的字节导入。沿用原有合并和密码保险箱校验规则。 |
| 局域网同步 | 浏览器无法运行现有的本地 HTTP 服务和套接字发现。通过设置中的 JSON 导入、导出手动迁移。 |
| 原生安装包更新 | 在网页版本信息中查看版本。站点重新部署后刷新页面，或关闭并重新打开 PWA。 |

Web SQLite 通过 WASM 和独立的数据库 Worker 将数据存入 IndexedDB。数据按站点来源隔离，主机名、协议或端口变化都会打开不同的存储。iPhone Safari 与主屏幕 Web App 的数据是否共享取决于系统版本及安装方式，请从主屏幕启动后确认。清除站点数据或浏览器回收存储可能丢失记录，请保留 JSON 备份。

### 依赖与平台 API

| 依赖 | Web 评估与实际用法 |
| --- | --- |
| `flutter`、`flutter_localizations`、`go_router`、`flutter_riverpod`、`fl_chart`、`intl`、`uuid`、`path`、`flutter_markdown` | UI、路由、状态、图表、格式化、标识、路径处理与 Markdown 可在浏览器编译。保留 Flutter 默认的哈希路由。 |
| `sqflite`、`sqflite_common_ffi` | `sqflite` 提供共用数据库 API。Android 使用原生插件，Windows 使用 SQLite FFI，Web 使用 `sqflite_common_ffi_web`。 |
| `path_provider` | 目录定位仅走原生路径。Web 数据库由 IndexedDB 管理，备份使用字节。 |
| `file_picker`、`url_launcher`、`package_info_plus` | 有 Web 实现，分别用于文件选择和下载、打开榜单、读取构建生成的版本信息。 |
| `http`、`dio` | 有浏览器客户端，受 CORS 约束。榜单请求使用 `http`，原生更新下载和代理配置仅在原生应用使用。 |
| `open_filex`、`permission_handler`、`device_info_plus` | 有浏览器实现或适配入口，项目现有的安装包打开、安装权限和 Android ABI 查询仍属于原生流程。 |
| `shelf` | HTTP 请求抽象可复用，项目的 `shelf_io`、`HttpServer` 和套接字依赖原生环境。 |
| `encrypt`、`pointycastle` | AES-GCM 和 Argon2id 走 Dart 实现，Argon2id 包含适用于 JavaScript 的实现。旧手机的解锁耗时需用真机检查。 |
| `flutter_test`、`flutter_lints` | 开发依赖，无部署时运行要求。 |

数据库的 `dart:io` 和间接 `dart:ffi` 调用由条件导入隔离。应用入口避免在浏览器触发原生更新、局域网同步和保险箱快捷方式的 `MethodChannel`。

## Windows 本地运行与构建

在仓库根目录用 PowerShell 执行：

```powershell
flutter pub get
flutter run -d chrome --web-port 8080
```

固定端口可复用本机浏览器中的开发数据。正式静态构建：

```powershell
dart scripts/refresh_web_leaderboard.dart
flutter build web --release
```

先确认刷新脚本成功，再执行构建。脚本抓取并解析公开榜单，成功后替换 `web/ai-leaderboard.json`。抓取失败会保留已有快照。如需代理，可在命令前设置当前 PowerShell 会话的 `HTTPS_PROXY`。

输出在 `build/web/`。仓库随附 `web/sqlite3.wasm` 和 `web/sqflite_sw.js`，构建会将两者复制到产物。更新 Web SQLite 相关依赖后，执行 `dart run sqflite_common_ffi_web:setup --force` 并一起更新这两个文件。SQLite Worker 用于运行数据库，网页启动没有注册离线缓存 Service Worker。 [SQLite Web 包文档](https://pub.dev/documentation/sqflite_common_ffi_web/latest/) · [Flutter Web 启动文档](https://docs.flutter.dev/platform-integration/web/bootstrapping)

## Cloudflare Pages 手动发布

1. 登录 Cloudflare，在 **Workers & Pages** 中选择 **Create application → Get started → Drag and drop your files**，创建 Direct Upload 项目。
2. 选择项目名称。拖入 `build/web/`，也可上传 ZIP。ZIP 根目录应直接含 `index.html`、`_headers`、`sqlite3.wasm`、`sqflite_sw.js` 以及其余所有构建资源。
3. 选择 **Deploy site**，用生成的 HTTPS `pages.dev` 地址打开首页和工具详情页。可使用免费方案及其自带域名。
4. 更新时重新构建，将完整产物通过同一项目的 **Create a new deployment** 上传到 **Production**。保持原 HTTPS 地址，并在新部署生效后刷新或重新打开 PWA。

目前的 Direct Upload 项目无法直接切换为 Git 集成。 [Cloudflare Pages Direct Upload 文档](https://developers.cloudflare.com/pages/get-started/direct-upload/)

## iPhone 添加到主屏幕

用 Safari 打开正式 HTTPS 地址，依次选择「分享」和「添加到主屏幕」。如果出现「作为网页 App 打开」，开启它，再点「添加」。从主屏幕上的 Assistance 图标启动。 [Apple Safari 网页 App 指南](https://support.apple.com/en-az/guide/iphone/iphea86e5236/26/ios/26)

## 手动验收清单

- Windows Chrome 和 iPhone Safari/PWA 打开首页，切换底部导航、进入所有工具详情并返回。在同一站点刷新详情链接。
- 在 iPhone 验证主屏幕图标、独立窗口、刘海和底部手势条的避让。测试横竖屏、软键盘和滚动。
- 周期记账创建和编辑周期、阶段、收支；生理期记录新增及编辑后刷新，确认数据和统计保留。
- 保险箱设置主密码、录入并解锁，刷新后重新解锁，确认能正确读取原密文。
- 导出 JSON 到浏览器下载目录，再选择该文件验证导入预览和确认。用临时测试数据验证桌面与网页之间的迁移。
- 打开资讯详情，确认自动显示榜单与抓取时间，并验证「打开原始榜单」入口。在 Android 和 Windows 检查「查询最新数据」。
- 在 Web 检查局域网同步说明和版本信息。安装一个新构建后，用同一域名确认新界面和旧数据可读。
- 在 Android 和 Windows 原生应用检查首页、旧数据库读取、备份、局域网同步、更新入口和 Windows 保险箱分类快捷方式。
