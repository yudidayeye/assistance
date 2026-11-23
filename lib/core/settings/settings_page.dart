import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'settings_service.dart';
import '../storage/database_service.dart';
import '../theme/theme_extension.dart';
import '../theme/theme_provider.dart';
import 'import_export_service.dart';
import 'update_dialog.dart';
import 'update_service.dart';
import '../../shared/widgets/app_snack_bar.dart';
import '../../modules/period_book/services/period_book_service.dart';
import '../../modules/period_tracker/services/period_service.dart';
import '../../modules/vault/services/vault_service.dart';
import '../../modules/vault/services/vault_session.dart';
import '../../shared/widgets/app_scaffold.dart';
import '../../shared/widgets/settings_list_item.dart';
import '../../shared/widgets/section_card.dart';
import '../../shared/foundation/app_typography.dart';
import '../../shared/foundation/app_spacing.dart';

/// 全局设置页面 — 简洁扁平风格
///
/// 用形状和留白定义层级，而非阴影。
/// 大圆角卡片、柔和色彩、清晰的信息层级，
/// 强调信息存在感而非可点击感，营造安静舒适的浏览体验。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.updateService});

  final UpdateService? updateService;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final DatabaseService _db = DatabaseService.instance;
  final ImportExportService _importExport = ImportExportService.instance;
  late final UpdateService _updateService =
      widget.updateService ?? UpdateService.instance;

  String _currentVersion = '';
  PackageInfo? _packageInfo;
  bool _isCheckingUpdate = false;
  UpdateInfo? _updateInfo;
  final ValueNotifier<int> _updateRevision = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _loadVersion();
    if (!kIsWeb) _checkUpdate();
  }

  @override
  void dispose() {
    _updateRevision.dispose();
    super.dispose();
  }

  /// 加载当前版本号（本地读取，不请求网络）
  Future<void> _loadVersion() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _currentVersion = packageInfo.version;
          _packageInfo = packageInfo;
        });
      }
    } catch (e) {
      // 忽略，版本号将在检查更新时填充
    }
  }

  Future<void> _showVersionInfo() async {
    PackageInfo? info = _packageInfo;
    if (info == null) {
      try {
        info = await PackageInfo.fromPlatform()
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        if (mounted) {
          AppSnackBar.show(context, '无法读取版本信息，请重启应用后重试',
              type: AppSnackBarType.error);
        }
        return;
      }
    }
    if (!mounted) return;
    final appTheme = Theme.of(context).appTheme;
    await showDialog<void>(
      context: context,
      barrierColor: appTheme.surfaceOverlay,
      builder: (ctx) => ValueListenableBuilder<int>(
        valueListenable: _updateRevision,
        builder: (_, __, ___) {
          final update = _updateInfo;
          final build = kIsWeb
              ? info!.buildNumber
              : update?.currentBuildNumber ??
                  UpdateService.normalizeBuildNumber(info!.buildNumber,
                      Platform.isAndroid ? 'android' : 'windows');
          return AlertDialog(
            title: const Text('当前版本信息'),
            icon: Icon(Icons.info_outline_rounded, color: appTheme.primary),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.55),
              child: SingleChildScrollView(
                  child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                      '${info!.appName}\n版本：${info.version}\n构建号：${build ?? info.buildNumber}'),
                  if (update?.latestVersion != null) ...[
                    AppSpacing.h12,
                    Text('最新安装包：${update!.latestLabel}'),
                    if (update.packageUpdatedAt != null)
                      Text(
                          '更新时间：${update.packageUpdatedAt!.toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ')}'),
                  ],
                  AppSpacing.h12,
                  Text(kIsWeb
                      ? '网页版随站点更新，刷新页面即可加载新版本'
                      : _isCheckingUpdate
                          ? '正在检查更新…'
                          : update?.statusMessage ?? '尚未检查更新'),
                  if (update?.releaseNotes?.isNotEmpty == true) ...[
                    AppSpacing.h12,
                    const Text('更新说明'),
                    Text(update!.releaseNotes!),
                  ],
                ],
              )),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
              if (update?.hasUpdate == true)
                TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showUpdateDialog(appTheme);
                    },
                    child: const Text('查看更新')),
              if (!kIsWeb)
                TextButton(
                    onPressed: _isCheckingUpdate ? null : () => _checkUpdate(),
                    child: const Text('检查更新')),
            ],
          );
        },
      ),
    );
  }

  /// 检查更新
  Future<void> _checkUpdate({bool manual = false}) async {
    if (kIsWeb || !mounted || _isCheckingUpdate) return;
    setState(() {
      _isCheckingUpdate = true;
      _updateInfo = null;
    });
    _updateRevision.value++;

    UpdateInfo info;
    try {
      info = await _updateService.checkForUpdate();
    } catch (_) {
      info = UpdateInfo(
        hasUpdate: false,
        currentVersion: _currentVersion,
        error: '检查更新失败，请稍后重试',
      );
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
    if (!mounted) return;
    setState(() {
      _updateInfo = info;
      if (info.currentVersion.isNotEmpty) {
        _currentVersion = info.currentVersion;
      }
    });
    _updateRevision.value++;
    if (manual) {
      final message = info.statusMessage;
      AppSnackBar.show(
        context,
        message,
        type: info.error == null ? AppSnackBarType.info : AppSnackBarType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appTheme = Theme.of(context).appTheme;

    return AppScrollScaffold(
      slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: appTheme.cream,
          elevation: 0,
          centerTitle: false,
          titleSpacing: 0,
          automaticallyImplyLeading: true,
          title: Text(
            '设置',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.headerTitle.copyWith(color: appTheme.earth),
          ),
        ),
        SliverToBoxAdapter(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 主题设置 ──
              const SectionLabel(title: '主题设置'),
              SectionCard(child: _buildThemeSelector(appTheme)),

              const SizedBox(height: 10),

              // ── 数据 ──
              const SectionLabel(title: '数据'),
              SectionCard(
                child: Column(children: [
                  SettingsListItem(
                    icon: Icons.download_outlined,
                    title: '导入数据',
                    onTap: _handleImport,
                  ),
                  _buildSeparator(appTheme),
                  SettingsListItem(
                    icon: Icons.upload_outlined,
                    title: '导出数据',
                    onTap: _handleExport,
                  ),
                  _buildSeparator(appTheme),
                  SettingsListItem(
                    icon: Icons.sync_rounded,
                    title: '数据同步',
                    onTap: () => context.push('/sync'),
                  ),
                  _buildSeparator(appTheme),
                  SettingsListItem(
                    icon: Icons.delete_outline_rounded,
                    title: '清除业务数据',
                    onTap: _confirmClearBusinessData,
                    isDestructive: true,
                  ),
                ]),
              ),

              const SizedBox(height: 10),

              // ── 功能 ──
              const SectionLabel(title: '功能'),
              SectionCard(
                child: Column(children: [
                  SettingsListItem(
                    icon: Icons.notifications_outlined,
                    title: '通知管理',
                    onTap: () {},
                  ),
                  _buildSeparator(appTheme),
                  SettingsListItem(
                    icon: Icons.help_outline_rounded,
                    title: '帮助与反馈',
                    onTap: () {},
                  ),
                ]),
              ),

              const SizedBox(height: 10),

              // ── 关于 ──
              const SectionLabel(title: '关于'),
              SectionCard(
                child: Column(children: [
                  _buildVersionItem(appTheme),
                  _buildSeparator(appTheme),
                  const SettingsListItem(
                    icon: Icons.lock_outline_rounded,
                    title: '隐私声明',
                    subtitle: '所有数据仅存储在本地',
                  ),
                  _buildSeparator(appTheme),
                  const SettingsListItem(
                    icon: Icons.shield_outlined,
                    title: '免责声明',
                    subtitle: '生理期预测仅供参考',
                  ),
                ]),
              ),

              const SizedBox(height: 60),
            ],
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // 主题选择器 — 扁平纯色圆圈
  // ═══════════════════════════════════════════════════════════════
  Widget _buildThemeSelector(AppThemeExtension appTheme) {
    final currentTheme = ThemeProvider.instance.currentTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: AppThemeType.values.map((type) {
          final isSelected = currentTheme == type;
          return GestureDetector(
            onTap: () async {
              await ThemeProvider.instance.setTheme(type);
              setState(() {});
            },
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: type.color,
                  shape: BoxShape.circle,
                  border: isSelected
                      ? Border.all(color: Colors.white, width: 2)
                      : Border.all(
                          color: type.color.withValues(alpha: 0), width: 0),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: type.color.withValues(alpha: 0.15),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                child: isSelected
                    ? Center(
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: type.color.withValues(alpha: 0.2),
                              width: 2,
                            ),
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 6),
              Text(type.label,
                  style: AppTypography.caption.copyWith(
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w400,
                      color:
                          isSelected ? appTheme.earth : appTheme.earthMedium)),
            ]),
          );
        }).toList(),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // 版本信息项 — 带检查更新功能
  // ═══════════════════════════════════════════════════════════════
  Widget _buildVersionItem(AppThemeExtension appTheme) {
    final hasUpdate = _updateInfo?.hasUpdate ?? false;
    final latestVersion = _updateInfo?.latestVersion;

    return SettingsListItem(
      icon: Icons.info_outline_rounded,
      title: '版本',
      subtitle: _currentVersion.isEmpty ? '版本读取中' : 'V$_currentVersion',
      onTap: _showVersionInfo,
      showChevron: false,
      trailing: kIsWeb
          ? null
          : SizedBox(
              width: 120,
              height: 44,
              child: Align(
                alignment: Alignment.centerRight,
                child: _isCheckingUpdate
                    ? Tooltip(
                        message: '正在检查更新…',
                        child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: appTheme.primary)))
                    : TextButton(
                        onPressed: hasUpdate
                            ? () => _showUpdateDialog(appTheme)
                            : () => _checkUpdate(manual: true),
                        child: Text(
                            hasUpdate
                                ? (_updateInfo!.isPackageUpdate
                                    ? '安装包更新'
                                    : '更新 V$latestVersion')
                                : '检查更新',
                            style: AppTypography.caption
                                .copyWith(color: appTheme.primary)),
                      ),
              ),
            ),
    );
  }

  /// 显示更新弹窗
  ///
  /// Android 且能匹配到本机架构的 APK 时，走应用内下载 + 安装的 [UpdateDialog]；
  /// 否则（iOS / 无匹配产物）降级为原有外链跳转 Release 页面的弹窗。
  Future<void> _showUpdateDialog(AppThemeExtension appTheme) async {
    final info = _updateInfo;
    if (info == null || !info.hasUpdate) return;

    // 尝试匹配本机架构对应的 APK
    ReleaseAsset? asset;
    if (Platform.isAndroid) {
      final abis = await _updateService.getSupportedAbis();
      asset = UpdateService.selectAsset(info.assets, abis);
    } else if (Platform.isWindows) {
      // Windows 桌面版：匹配 .exe 安装包
      asset = UpdateService.selectWindowsAsset(info.assets);
    }

    if (!mounted) return;
    if (asset != null) {
      // 应用内更新：展示更新内容 + 下载进度 + 自动安装
      await UpdateDialog.show(context, info: info, asset: asset);
    } else {
      // 降级：跳转 GitHub Release 页面手动下载
      _showFallbackUpdateDialog(appTheme, info);
    }
  }

  /// 降级更新弹窗：跳转外部浏览器打开 Release 页面（iOS 或无匹配 APK）
  void _showFallbackUpdateDialog(AppThemeExtension appTheme, UpdateInfo info) {
    showDialog(
      context: context,
      barrierColor: appTheme.surfaceOverlay,
      builder: (ctx) => AlertDialog(
        backgroundColor: appTheme.cream,
        icon: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: appTheme.sage.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(appTheme.radiusMd),
          ),
          child:
              Icon(Icons.system_update_rounded, color: appTheme.sage, size: 26),
        ),
        title: Text(
          info.isPackageUpdate ? '发现安装包更新' : '发现新版本',
          style: AppTypography.displayMd.copyWith(color: appTheme.earth),
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${info.currentLabel} → ${info.latestLabel}',
              style: AppTypography.bodyMd.copyWith(
                fontWeight: FontWeight.w600,
                color: appTheme.sage,
              ),
              textAlign: TextAlign.center,
            ),
            if (info.releaseNotes != null && info.releaseNotes!.isNotEmpty) ...[
              AppSpacing.h16,
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: appTheme.cardBackground,
                  borderRadius: BorderRadius.circular(appTheme.radiusMd),
                ),
                child: Text(
                  info.releaseNotes!.length > 200
                      ? '${info.releaseNotes!.substring(0, 200)}...'
                      : info.releaseNotes!,
                  style: AppTypography.caption.copyWith(
                    color: appTheme.earthMedium,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('稍后再说', style: TextStyle(color: appTheme.earthMedium)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (info.releaseUrl != null) {
                await _updateService.openReleasePage(info.releaseUrl!);
              }
            },
            child: Text('前往更新', style: TextStyle(color: appTheme.sage)),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // 内部柔和分割线
  // ═══════════════════════════════════════════════════════════════
  Widget _buildSeparator(AppThemeExtension appTheme) {
    return Padding(
      padding: const EdgeInsets.only(left: 66),
      child: Divider(
          height: 0,
          thickness: 0.5,
          color: appTheme.earthMedium.withValues(alpha: 0.07)),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // 数据导入导出
  // ═══════════════════════════════════════════════════════════════

  Future<void> _handleExport() async {
    // 生成默认文件名
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final defaultFileName = 'my_assistant_backup_$stamp.json';

    _showSnackBar('正在准备导出数据...');

    // 1. 先生成 JSON bytes
    final bytes = await _importExport.generateExportBytes();
    if (!mounted) return;

    // 2. 弹出文件保存对话框（使用 SAF，自动处理权限）
    final filePath = await FilePicker.saveFile(
      dialogTitle: '选择导出保存位置',
      fileName: defaultFileName,
      bytes: bytes,
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (!kIsWeb && filePath == null) return; // 用户取消

    _showSnackBar(kIsWeb ? '已交由浏览器下载，请查看下载记录' : '已导出到：$filePath');
  }

  Future<void> _handleImport() async {
    // 1. 弹出文件选择器，限定 .json
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      allowMultiple: false,
      withData: kIsWeb,
    );
    if (!mounted || picked == null || picked.files.isEmpty) return;

    final file = picked.files.single;
    final bytes = kIsWeb ? file.bytes : null;
    final filePath = kIsWeb ? null : file.path;
    if (bytes == null && filePath == null) {
      _showErrorDialog('导入失败', '无法读取所选文件');
      return;
    }

    // 2. 预览校验
    final preview = bytes == null
        ? _importExport.previewImportFromPath(filePath!)
        : _importExport.previewImportFromBytes(bytes);
    if (!preview.isReady) {
      _showErrorDialog('导入失败', preview.error ?? '文件格式无效');
      return;
    }

    // 3. 确认弹窗
    final confirmed = await _showImportConfirmDialog(
      settingsCount: preview.settingsCount,
      periodRecordsCount: preview.periodRecordsCount,
      bookPeriodsCount: preview.bookPeriodsCount,
      bookStagesCount: preview.bookStagesCount,
      bookAdditionsCount: preview.bookAdditionsCount,
      bookExpensesCount: preview.bookExpensesCount,
      bookLargeAdditionsCount: preview.bookLargeAdditionsCount,
      bookLargeExpensesCount: preview.bookLargeExpensesCount,
    );
    if (!mounted || confirmed != true) return;

    _showSnackBar('正在导入数据...');
    final result = bytes == null
        ? await _importExport.executeImport(preview.filePath!)
        : await _importExport.executeImportFromBytes(bytes);
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (result.isSuccess) {
      _showSnackBar(
          '导入成功：${result.settingsCount}项设置、${result.periodRecordsCount}条生理期记录、'
          '${result.bookPeriodsCount}个周期、${result.bookStagesCount}个阶段、'
          '${result.bookAdditionsCount}条追加、${result.bookExpensesCount}条支出、'
          '${result.bookLargeAdditionsCount}条大额追加、${result.bookLargeExpensesCount}条大额支出');
      if (result.vaultImportSkipped) {
        _showErrorDialog(
          '密码保险箱数据未导入',
          '该备份的加密密钥与当前保险箱不一致（可能来自另一个主密码，或保险箱被重新初始化过）。\n\n'
              '为避免密码无法解密，本次未导入保险箱数据，其余数据已正常导入。\n'
              '如需恢复该备份的保险箱数据，请先在设置中「清除业务数据」，再重新导入。',
        );
      }
      // 导入可能改变模块启用/固定状态，重载并通知，让底部导航/工具箱立即反映
      await SettingsController.instance.reload();
      setState(() {});
    } else {
      _showErrorDialog('导入失败', result.error ?? '未知错误');
    }
  }

  Future<bool?> _showImportConfirmDialog({
    required int settingsCount,
    required int periodRecordsCount,
    required int bookPeriodsCount,
    required int bookStagesCount,
    required int bookAdditionsCount,
    required int bookExpensesCount,
    required int bookLargeAdditionsCount,
    required int bookLargeExpensesCount,
  }) {
    final appTheme = Theme.of(context).appTheme;
    return showDialog<bool>(
      context: context,
      barrierColor: appTheme.surfaceOverlay,
      builder: (ctx) => AlertDialog(
        backgroundColor: appTheme.cream,
        icon: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: appTheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(appTheme.radiusMd),
          ),
          child:
              Icon(Icons.download_rounded, color: appTheme.primary, size: 26),
        ),
        title: Text(
          '确认导入数据？',
          style: AppTypography.displayMd.copyWith(
            color: appTheme.earth,
          ),
          textAlign: TextAlign.center,
        ),
        content: Text(
          '将导入 $settingsCount 项设置、$periodRecordsCount 条生理期记录'
          '、$bookPeriodsCount 个周期、$bookStagesCount 个阶段'
          '、$bookAdditionsCount 条追加、$bookExpensesCount 条支出'
          '、$bookLargeAdditionsCount 条大额追加、$bookLargeExpensesCount 条大额支出。\n'
          '新增内容将合并保留，已有设置和重复记录保持不变。',
          style: AppTypography.bodyMd
              .copyWith(color: appTheme.earthMedium, height: 1.5),
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消', style: TextStyle(color: appTheme.earthMedium)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('确认导入', style: TextStyle(color: appTheme.primary)),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String title, String message) {
    final appTheme = Theme.of(context).appTheme;
    showDialog(
      context: context,
      barrierColor: appTheme.surfaceOverlay,
      builder: (ctx) => AlertDialog(
        backgroundColor: appTheme.cream,
        icon: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: appTheme.rose.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(appTheme.radiusMd),
          ),
          child:
              Icon(Icons.error_outline_rounded, color: appTheme.rose, size: 26),
        ),
        title: Text(title,
            style: AppTypography.displayMd.copyWith(color: appTheme.earth),
            textAlign: TextAlign.center),
        content: Text(message,
            style: AppTypography.bodyMd
                .copyWith(color: appTheme.earthMedium, height: 1.5),
            textAlign: TextAlign.center),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('确定', style: TextStyle(color: appTheme.primary)),
          ),
        ],
      ),
    );
  }

  void _confirmClearBusinessData() {
    final appTheme = Theme.of(context).appTheme;
    showDialog(
      context: context,
      barrierColor: appTheme.surfaceOverlay,
      builder: (ctx) => AlertDialog(
        backgroundColor: appTheme.cream,
        icon: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: appTheme.rose.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(appTheme.radiusMd),
          ),
          child:
              Icon(Icons.warning_amber_rounded, color: appTheme.rose, size: 26),
        ),
        title: Text(
          '确认清除所有业务数据？',
          style: AppTypography.displayMd.copyWith(color: appTheme.earth),
          textAlign: TextAlign.center,
        ),
        content: Text(
          '此操作将删除所有周期记账和生理期记录，但保留设置和主题偏好。',
          style: AppTypography.bodyMd
              .copyWith(color: appTheme.earthMedium, height: 1.5),
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('取消', style: TextStyle(color: appTheme.earthMedium)),
          ),
          TextButton(
            onPressed: () async {
              await _db.clearAllBusinessData();
              if (!context.mounted) return;
              Navigator.pop(ctx);
              // 通知各模块刷新首页卡片
              PeriodBookService.instance.notifyChanged();
              PeriodService.instance.notifyChanged();
              VaultService.instance.notifyChanged();
              // 清除保险箱会话密钥
              VaultSession.instance.lock();
              _showSnackBar('业务数据已清除');
            },
            child: Text('确认清除', style: TextStyle(color: appTheme.rose)),
          ),
        ],
      ),
    );
  }

  void _showSnackBar(String message) {
    AppSnackBar.show(context, message);
  }
}
