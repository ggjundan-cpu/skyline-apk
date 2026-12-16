import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/api_config.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_typography.dart';
import '../../widgets/sync_backgrounds.dart';
import '../../widgets/sync_widgets.dart';

class LinkGeneratorScreen extends StatefulWidget {
  const LinkGeneratorScreen({super.key});

  @override
  State<LinkGeneratorScreen> createState() => _LinkGeneratorScreenState();
}

class _LinkGeneratorScreenState extends State<LinkGeneratorScreen> {
  final _urlCtrl = TextEditingController();
  bool _loading = false;
  bool _loadingList = false;
  Map<String, dynamic>? _result;
  List<Map<String, dynamic>> _links = [];

  @override
  void initState() {
    super.initState();
    _loadList();
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  String? _token() => context.read<AuthService>().token;

  Future<void> _loadList() async {
    final token = _token();
    if (token == null || token.isEmpty) return;
    setState(() => _loadingList = true);
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/tools/link/list'),
        headers: {'x-auth-token': token},
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final list = (data['links'] as List? ?? const []).cast<Map>();
          setState(() {
            _links = list.map((e) => Map<String, dynamic>.from(e)).toList();
          });
        }
      }
    } catch (_) {
      // silent — user bisa refresh manual
    }
    if (mounted) setState(() => _loadingList = false);
  }

  Future<void> _generate() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      showSyncSnack(context, 'URL target tidak boleh kosong', error: true);
      return;
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      showSyncSnack(context, 'URL harus dimulai dengan http:// atau https://', error: true);
      return;
    }
    final token = _token();
    if (token == null || token.isEmpty) {
      showSyncSnack(context, 'Token login tidak ditemukan. Silakan login ulang.', error: true);
      return;
    }

    setState(() => _loading = true);
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/tools/link/create'),
        headers: {
          'Content-Type': 'application/json',
          'x-auth-token': token,
        },
        body: jsonEncode({'target_url': url}),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200 || data['success'] != true) {
        throw Exception(data['error']?.toString() ?? 'Gagal buat link (HTTP ${res.statusCode})');
      }
      setState(() {
        _result = {
          'short_url': data['short_url']?.toString() ?? '',
          'slug': data['slug']?.toString() ?? '',
          'target_url': url,
        };
      });
      _urlCtrl.clear();
      await _loadList();
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showSyncSnack(context, '$label disalin', success: true);
  }

  Future<void> _share(String text) async {
    try {
      await Share.share(text);
    } catch (_) {}
  }

  Future<void> _delete(String slug) async {
    final token = _token();
    if (token == null) return;
    try {
      final res = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/api/tools/link/$slug'),
        headers: {'x-auth-token': token},
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        if (mounted) showSyncSnack(context, 'Link dihapus', success: true);
        await _loadList();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.light(),
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: Text('LINK GENERATOR', style: AppTypography.brand(size: 18)),
        ),
        body: SakuraMeshBackground(
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.paddingOf(context).bottom),
            children: [
              FadeSlideIn(
                child: ElegantCard(
                  accent: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: AppColors.dashAccent.withValues(alpha: 0.12),
                            ),
                            child: const Icon(Icons.link_rounded, color: AppColors.dashAccent, size: 22),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Link Generator', style: AppTypography.menuTitle().copyWith(fontSize: 14)),
                                Text('Buat short link + QR otomatis', style: AppTypography.menuSubtitle().copyWith(fontSize: 11)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _urlCtrl,
                        style: AppTypography.menuTitle().copyWith(fontSize: 14),
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          hintText: 'https://contoh.com/halaman',
                          prefixIcon: Icon(Icons.link_rounded, size: 20),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SyncPrimaryButton(
                        label: 'GENERATE LINK',
                        icon: Icons.auto_awesome_rounded,
                        loading: _loading,
                        variant: ButtonVariant.light,
                        onPressed: _generate,
                      ),
                    ],
                  ),
                ),
              ),
              if (_result != null) ...[
                const SizedBox(height: 14),
                FadeSlideIn(
                  child: ElegantCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 18),
                            const SizedBox(width: 8),
                            Text('Link berhasil dibuat', style: AppTypography.menuTitle().copyWith(fontSize: 13)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _copyableRow(_result!['short_url'].toString(), 'Short URL'),
                        const SizedBox(height: 12),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.neoBlack, width: 2),
                            ),
                            child: QrImageView(
                              data: _result!['short_url'].toString(),
                              version: QrVersions.auto,
                              size: 220,
                              backgroundColor: Colors.white,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: AppColors.neoBlack,
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: AppColors.neoBlack,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _copy(_result!['short_url'].toString(), 'Short URL'),
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                label: const Text('Copy'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _share(_result!['short_url'].toString()),
                                icon: const Icon(Icons.share_rounded, size: 18),
                                label: const Text('Share'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Text('RIWAYAT LINK', style: AppTypography.statLabel()),
                  const Spacer(),
                  if (_loadingList)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.dashAccent),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_links.isEmpty && !_loadingList)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Belum ada link tersimpan', style: AppTypography.menuSubtitle(), textAlign: TextAlign.center),
                ),
              ..._links.map((l) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ElegantCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l['short_url'].toString(),
                                  style: AppTypography.menuTitle().copyWith(fontSize: 12, fontFamily: 'monospace'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.dashAccent),
                                onPressed: () => _copy(l['short_url'].toString(), 'Short URL'),
                                tooltip: 'Copy',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                              const SizedBox(width: 10),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                                onPressed: () => _delete(l['slug'].toString()),
                                tooltip: 'Hapus',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '→ ${l['target_url']}',
                            style: AppTypography.menuSubtitle().copyWith(fontSize: 10),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _copyableRow(String url, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.dashAccent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.dashAccent.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              url,
              style: AppTypography.menuTitle().copyWith(fontSize: 12, fontFamily: 'monospace'),
              maxLines: 2,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.dashAccent),
            onPressed: () => _copy(url, label),
            tooltip: 'Copy',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}
