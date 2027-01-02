import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_env.dart';
import '../../core/services/api_service.dart';
import '../../core/services/runtime_access.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/figma_onboarding_widgets.dart';
import '../../core/widgets/settle_button.dart';

class DataExportScreen extends StatefulWidget {
  const DataExportScreen({super.key});

  @override
  State<DataExportScreen> createState() => _DataExportScreenState();
}

class _DataExportScreenState extends State<DataExportScreen> {
  bool _pdfFormat = true;
  bool _jsonFormat = true;
  bool _started = false;
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _exportResult;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && AppEnv.backendEnabled) {
      _started = true;
      _loading = true;
      Future.microtask(_runExport);
    }
  }

  Future<void> _runExport() async {
    final container = tryReadContainer(context);
    if (container == null) return;
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final res = await container.read(settleApiProvider).exportAccount();
      if (!mounted) return;
      setState(() {
        _exportResult = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = "We couldn't prepare your download. Check your connection and try again.";
      });
    }
  }

  bool _sharing = false;

  Future<void> _shareExport() async {
    if (!AppEnv.backendEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Opening share sheet...')),
      );
      return;
    }
    final container = tryReadContainer(context);
    if (container == null) return;
    setState(() => _sharing = true);
    try {
      final api = container.read(settleApiProvider);
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      final files = <XFile>[];
      if (_jsonFormat) {
        final res = await api.exportAccount();
        final jsonFile = File('${dir.path}/settle-data-$stamp.json');
        await jsonFile.writeAsString(const JsonEncoder.withIndent('  ').convert(res['data'] ?? res));
        files.add(XFile(jsonFile.path, mimeType: 'application/json'));
      }
      if (_pdfFormat) {
        final bytes = await api.exportAccountPdf();
        final pdfFile = File('${dir.path}/settle-data-$stamp.pdf');
        await pdfFile.writeAsBytes(bytes, flush: true);
        files.add(XFile(pdfFile.path, mimeType: 'application/pdf'));
      }
      if (files.isEmpty) {
        throw Exception('Choose at least one format.');
      }
      if (!mounted) return;
      await Share.shareXFiles(files, text: 'My Settle data export');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("We couldn't prepare your download. ${e.toString().replaceFirst('Exception: ', '')}")),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  String get _fileSummary {
    final data = _exportResult?['data'];
    if (data == null) return 'settle-data-2026-09-28.zip · 84 KB';
    final bytes = utf8.encode(jsonEncode(data)).length;
    final kb = (bytes / 1024).ceil().clamp(1, 99999);
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    return 'settle-data-$stamp.json · $kb KB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            FigmaSubPageHeader(
              title: 'Download your data',
              onBack: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/privacy-data');
                }
              },
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Everything Settle keeps about you and your household, in two formats.',
                      style: AppTypography.body2.copyWith(
                        height: 1.45,
                        color: AppColors.dark300,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FigmaSurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        children: [
                          _buildFormatOption(
                            title: 'Easy-to-read PDF',
                            subtitle: 'Your plan, household and checklists',
                            value: _pdfFormat,
                            showBorder: true,
                            onChanged: (val) =>
                                setState(() => _pdfFormat = val ?? false),
                          ),
                          _buildFormatOption(
                            title: 'Machine-readable file (JSON)',
                            subtitle:
                                'Every field we store, plus your consent history',
                            value: _jsonFormat,
                            showBorder: false,
                            onChanged: (val) =>
                                setState(() => _jsonFormat = val ?? false),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_loading)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.softTeal,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Preparing your export…',
                              style: AppTypography.body2Bold.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (_error != null)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDEBEC),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "We couldn't prepare your download",
                              style: AppTypography.body2Bold.copyWith(
                                color: const Color(0xFF7A1A1E),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _error!,
                              style: AppTypography.caption1.copyWith(
                                color: const Color(0xFF7A1A1E),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _runExport,
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(48, 40),
                              ),
                              child: const Text('Try again'),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.successSurface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.success,
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.check_rounded,
                                size: 20,
                                color: AppColors.white50,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Your files are ready',
                                    style: AppTypography.body2Bold.copyWith(
                                      color: AppColors.success,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _fileSummary,
                                    style: AppTypography.caption1.copyWith(
                                      color: AppColors.success,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    SettleButton(
                      label: _error != null
                          ? 'Try again'
                          : _loading
                              ? 'Preparing...'
                              : _sharing
                                  ? 'Preparing files...'
                                  : 'Save or share',
                      onPressed: (_loading || _sharing)
                          ? null
                          : _error != null
                              ? _runExport
                              : _shareExport,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      "Opens your iPhone's share sheet — save to Files or send to yourself. The file is made fresh and not kept on our servers after you download it.",
                      style: AppTypography.caption1.copyWith(
                        height: 1.45,
                        color: AppColors.dark200,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormatOption({
    required String title,
    required String subtitle,
    required bool value,
    required bool showBorder,
    required ValueChanged<bool?> onChanged,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: showBorder
            ? const Border(bottom: BorderSide(color: AppColors.divider))
            : null,
      ),
      child: Row(
        children: [
          Checkbox(
            value: value,
            activeColor: AppColors.primary,
            onChanged: onChanged,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.body2Bold.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTypography.caption1.copyWith(
                    color: AppColors.dark200,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
