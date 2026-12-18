import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/api_config.dart';
import '../../services/auth_service.dart';
import '../../services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_typography.dart';
import '../../widgets/sync_backgrounds.dart';
import '../../widgets/sync_widgets.dart';

class ApkBuilderScreen extends StatefulWidget {
  const ApkBuilderScreen({super.key});
  @override
  State<ApkBuilderScreen> createState() => _ApkBuilderScreenState();
}

class _ApkBuilderScreenState extends State<ApkBuilderScreen> {
  final _nameCtrl = TextEditingController();
  final _uidCtrl = TextEditingController();
  final _picker = ImagePicker();
  XFile? _iconFile;
  bool _submitting = false;
  bool _loading = true;
  bool _didAutoFill = false;
  int _limit = 0;
  int _used = 0;
  int _remaining = 0;
  List<Map<String, dynamic>> _builds = [];
  String? _activeBuildId;
  String _activeBuildStatus = '';
  String? _activeError;

  @override
  void initState() {
    super.initState();
    _loadList();
    _startPolling();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didAutoFill) {
      final uid = context.read<AuthService>().user?.uid ?? '';
      if (uid.isNotEmpty) {
        _uidCtrl.text = jsonEncode({'uid': uid});
        _didAutoFill = true;
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _uidCtrl.dispose();
    super.dispose();
  }

  void _startPolling() {
    Future.delayed(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (_activeBuildId != null && _activeBuildStatus != 'success' && _activeBuildStatus != 'failed') {
        _pollStatus(_activeBuildId!);
      }
      _startPolling();
    });
  }

  Future<Map<String, String>> _authHeaders() async {
    final token = context.read<AuthService>().token ?? '';
    final deviceId = await StorageService().getOrCreateDeviceId();
    return {'x-auth-token': token, 'x-device-id': deviceId};
  }

  Future<void> _loadList() async {
    if (mounted) setState(() => _loading = true);
    try {
      final headers = await _authHeaders();
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/tools/apk-builder/list'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          setState(() {
            _limit = (data['limit'] as num?)?.toInt() ?? 0;
            _used = (data['used'] as num?)?.toInt() ?? 0;
            _remaining = (data['remaining'] as num?)?.toInt() ?? 0;
            _builds = List<Map<String, dynamic>>.from((data['builds'] as List? ?? []).cast<Map>());
            if (_activeBuildId == null) {
              for (final b in _builds) {
                if (b['status'] == 'pending') {
                  _activeBuildId = b['build_id'] as String?;
                  _activeBuildStatus = 'pending';
                  break;
                }
              }
            }
          });
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pickIcon() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      if (picked != null) setState(() => _iconFile = picked);
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Gagal pilih gambar: $e', error: true);
    }
  }

  Future<void> _submit() async {
    final token = context.read<AuthService>().token;
    if (token == null || token.isEmpty) {
      showSyncSnack(context, 'Login dulu', error: true);
      return;
    }
    final appName = _nameCtrl.text.trim();
    if (appName.isEmpty) {
      showSyncSnack(context, 'Nama aplikasi wajib diisi', error: true);
      return;
    }
    final uidJson = _uidCtrl.text.trim();
    if (uidJson.isEmpty) {
      showSyncSnack(context, 'UID JSON wajib', error: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final headers = await _authHeaders();
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('${ApiConfig.baseUrl}/api/tools/apk-builder/create'),
      );
      req.headers.addAll(headers);
      req.fields['app_name'] = appName;
      req.fields['uid_json'] = uidJson;
      if (_iconFile != null) {
        final bytes = await _iconFile!.readAsBytes();
        req.files.add(http.MultipartFile.fromBytes('icon', bytes, filename: _iconFile!.name));
      }
      final streamed = await req.send().timeout(const Duration(seconds: 45));
      final resp = await http.Response.fromStream(streamed);
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          setState(() {
            _activeBuildId = data['build_id'] as String?;
            _activeBuildStatus = 'pending';
            _activeError = null;
            _iconFile = null;
          });
          if (mounted) showSyncSnack(context, 'Build dimulai — tunggu ~5-8 menit', success: true);
          _loadList();
        } else {
          if (mounted) showSyncSnack(context, data['error']?.toString() ?? 'Gagal mulai build', error: true);
        }
      } else {
        String msg = 'Gagal submit (HTTP ${resp.statusCode})';
        try {
          final j = jsonDecode(resp.body) as Map<String, dynamic>;
          if (j['error'] != null) msg = j['error'].toString();
        } catch (_) {}
        if (mounted) showSyncSnack(context, msg, error: true);
      }
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Error: $e', error: true);
    }
    if (mounted) setState(() => _submitting = false);
  }

  Future<void> _pollStatus(String buildId) async {
    final headers = await _authHeaders();
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/tools/apk-builder/status/$buildId'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final d = data['data'] as Map<String, dynamic>;
          final st = d['status']?.toString() ?? '';
          if (st != _activeBuildStatus) {
            setState(() {
              _activeBuildStatus = st;
              _activeError = d['error']?.toString();
            });
            if (st == 'success') {
              if (mounted) showSyncSnack(context, 'Build sukses! Siap download', success: true);
              _loadList();
            } else if (st == 'failed') {
              if (mounted) showSyncSnack(context, 'Build gagal: ${d['error'] ?? 'unknown'}', error: true);
              _loadList();
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _downloadApk(String buildId) async {
    final token = context.read<AuthService>().token;
    if (token == null) return;
    final deviceId = await StorageService().getOrCreateDeviceId();
    final url = '${ApiConfig.baseUrl}/api/tools/apk-builder/download/$buildId?token=$token&deviceId=$deviceId';
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) showSyncSnack(context, 'Gagal buka link download', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.light(),
      child: Scaffold(
        appBar: AppBar(
          title: Text('BUILDER APK', style: AppTypography.brand(size: 18)),
          actions: [
            IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadList),
          ],
        ),
        body: SakuraMeshBackground(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.dashAccent))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [
                    _buildFormCard(),
                    const SizedBox(height: 16),
                    _buildHistoryHeader(),
                    const SizedBox(height: 8),
                    if (_builds.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text('Belum ada build', style: AppTypography.menuSubtitle()),
                        ),
                      )
                    else
                      ..._builds.map(_buildHistoryCard),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildFormCard() {
    final limitText = _limit >= 999999 ? 'Unlimited' : '$_used / $_limit';
    return ElegantCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.build_rounded, color: AppColors.dashAccent),
              const SizedBox(width: 8),
              Text('BUILD APK', style: AppTypography.menuTitle().copyWith(fontSize: 15)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.dashAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.neoBlack, width: 1.5),
                ),
                child: Text('Limit $limitText', style: AppTypography.menuSubtitle().copyWith(fontSize: 10)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: _pickIcon,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dashAccent.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.neoBlack, width: 2),
              ),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.neoBlack, width: 2),
                    ),
                    child: _iconFile == null
                        ? const Icon(Icons.add_photo_alternate_rounded, color: AppColors.dashAccent, size: 30)
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(File(_iconFile!.path), fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(Icons.image_rounded, color: AppColors.dashAccent),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ICON APK', style: AppTypography.menuTitle().copyWith(fontSize: 12)),
                        const SizedBox(height: 2),
                        Text(
                          _iconFile?.name ?? 'Tap untuk pilih gambar (max 5MB)',
                          style: AppTypography.menuSubtitle().copyWith(fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text('NAMA APLIKASI', style: AppTypography.menuTitle().copyWith(fontSize: 12)),
          const SizedBox(height: 6),
          TextField(
            controller: _nameCtrl,
            maxLength: 60,
            decoration: InputDecoration(
              hintText: 'Nama yang muncul di HP target',
              counterText: '',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          ),
          const SizedBox(height: 14),
          Text('UID JSON (AUTO-INJECT)', style: AppTypography.menuTitle().copyWith(fontSize: 12)),
          const SizedBox(height: 6),
          TextField(
            controller: _uidCtrl,
            maxLines: 4,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: InputDecoration(
              hintText: '{"uid":"..."}',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
          const SizedBox(height: 16),
          SyncPrimaryButton(
            label: _submitting ? 'MEMPROSES...' : 'BUILD SEKARANG',
            onPressed: _submitting ? null : _submit,
          ),
          if (_activeBuildId != null && _activeBuildStatus == 'pending') ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dashAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.neoBlack, width: 1.5),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.dashAccent)),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Building... $_activeBuildId', style: AppTypography.menuSubtitle().copyWith(fontSize: 11))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryHeader() {
    return Row(
      children: [
        Text('RIWAYAT BUILD', style: AppTypography.menuTitle().copyWith(fontSize: 13)),
        const Spacer(),
        Text('${_builds.length} total', style: AppTypography.menuSubtitle().copyWith(fontSize: 11)),
      ],
    );
  }

  Widget _buildHistoryCard(Map<String, dynamic> b) {
    final st = (b['status'] ?? '').toString();
    final Color stColor = st == 'success'
        ? Colors.green
        : st == 'failed'
            ? Colors.red
            : AppColors.dashAccent;
    final String stLabel = st == 'success'
        ? 'SUKSES'
        : st == 'failed'
            ? 'GAGAL'
            : 'PROSES';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ElegantCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    (b['app_name'] ?? '-').toString(),
                    style: AppTypography.menuTitle().copyWith(fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: stColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.neoBlack, width: 1.5),
                  ),
                  child: Text(stLabel, style: AppTypography.menuSubtitle().copyWith(fontSize: 9, color: stColor, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('ID: ${b['build_id']}', style: AppTypography.menuSubtitle().copyWith(fontSize: 10)),
            if (st == 'failed' && (b['error'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Error: ${b['error']}',
                  style: AppTypography.menuSubtitle().copyWith(fontSize: 10, color: Colors.red),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (st == 'success') ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _downloadApk(b['build_id'].toString()),
                  icon: const Icon(Icons.download_rounded, size: 18, color: AppColors.dashAccent),
                  label: Text('Download APK', style: AppTypography.menuTitle().copyWith(fontSize: 12, color: AppColors.dashAccent)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.neoBlack, width: 2),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
