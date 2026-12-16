import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/api_config.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_typography.dart';
import '../../widgets/sync_backgrounds.dart';
import '../../widgets/sync_widgets.dart';

class TargetViewerScreen extends StatefulWidget {
  const TargetViewerScreen({super.key});

  @override
  State<TargetViewerScreen> createState() => _TargetViewerScreenState();
}

class _TargetViewerScreenState extends State<TargetViewerScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _targets = [];
  String _baseUrl = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  String? _token() => context.read<AuthService>().token;

  Future<void> _load() async {
    final token = _token();
    if (token == null || token.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/tools/target/list'),
        headers: {'x-auth-token': token},
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final list = (data['targets'] as List? ?? const []).cast<Map>();
          setState(() {
            _targets = list.map((e) => Map<String, dynamic>.from(e)).toList();
            _baseUrl = data['base_url']?.toString() ?? ApiConfig.baseUrl;
          });
        }
      }
    } catch (_) {}
    if (mounted) {
      print('[TARGET VIEWER] _load done: loading=$_loading targets=${_targets.length} baseUrl=$_baseUrl');
      setState(() => _loading = false);
    }
  }

  String _fullUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final base = _baseUrl.isNotEmpty ? _baseUrl : ApiConfig.baseUrl;
    return base.replaceAll(RegExp(r'/+$'), '') + path;
  }

  String _formatTime(int unix) {
    final d = DateTime.fromMillisecondsSinceEpoch(unix * 1000);
    return DateFormat('dd MMM yyyy · HH:mm', 'id').format(d);
  }

  String _displayName(Map<String, dynamic> t) {
    final custom = (t['custom_name'] ?? '').toString().trim();
    if (custom.isNotEmpty) return custom;
    final ip = (t['ip'] ?? '').toString();
    return ip.isNotEmpty ? 'Target · $ip' : 'Target #${t['id']}';
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.light(),
      child: Scaffold(
        appBar: AppBar(
          title: Text('LACAK TARGET', style: AppTypography.brand(size: 18)),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () {
                setState(() => _loading = true);
                _load();
              },
            ),
          ],
        ),
        body: SakuraMeshBackground(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.dashAccent))
              : _targets.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.my_location_rounded, size: 56, color: AppColors.dashAccent.withValues(alpha: 0.4)),
                            const SizedBox(height: 12),
                            Text('Belum ada target', style: AppTypography.menuTitle()),
                            const SizedBox(height: 4),
                            Text(
                              'Share link dari Link Generator ke target, terus tunggu mereka buka link-nya.',
                              style: AppTypography.menuSubtitle(),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: AppColors.dashAccent,
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                        itemCount: _targets.length,
                        itemBuilder: (context, i) {
                          final t = _targets[i];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: FadeSlideIn(
                              delay: Duration(milliseconds: 30 * (i % 10)),
                              child: _TargetCard(
                                target: t,
                                fullUrl: _fullUrl,
                                timeLabel: _formatTime((t['created_at'] as num?)?.toInt() ?? 0),
                                displayName: _displayName(t),
                                onTap: () => _showDetail(t),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ),
    );
  }

  void _showDetail(Map<String, dynamic> t) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheet) {
            final photos = <String>[];
            for (final p in (t['photo_front'] as List? ?? const [])) photos.add(p.toString());
            for (final p in (t['photo_back'] as List? ?? const [])) photos.add(p.toString());
            final lat = t['latitude'];
            final lng = t['longitude'];
            final hasGeo = (lat is num) && (lng is num);
            return Padding(
              padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: 20 + MediaQuery.of(context).viewInsets.bottom),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(_displayName(t), style: AppTypography.brand(size: 18)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_rounded, size: 20),
                          onPressed: () async {
                            final renamed = await _showRename(t);
                            if (renamed == true) {
                              Navigator.pop(ctx);
                              _load();
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.error),
                          onPressed: () async {
                            final deleted = await _showDeleteConfirm(t);
                            if (deleted == true) {
                              Navigator.pop(ctx);
                              _load();
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (photos.isNotEmpty)
                      SizedBox(
                        height: 200,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: photos.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, i) {
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.network(
                                _fullUrl(photos[i]),
                                width: 180,
                                height: 200,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 180,
                                  height: 200,
                                  color: AppColors.dashAccent.withValues(alpha: 0.1),
                                  child: const Icon(Icons.image_not_supported_rounded),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    if (photos.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: AppColors.dashAccent.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('Tidak ada foto', style: AppTypography.menuSubtitle(), textAlign: TextAlign.center),
                      ),
                    const SizedBox(height: 16),
                    _infoRow('IP', (t['ip'] ?? '-').toString(), copyable: true),
                    if (hasGeo) _infoRow('GPS', '${lat.toString()}, ${lng.toString()}', copyable: true),
                    if (hasGeo)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: OutlinedButton.icon(
                          onPressed: () {
                            final url = 'https://www.google.com/maps?q=$lat,$lng';
                            launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                          },
                          icon: const Icon(Icons.map_rounded, size: 18),
                          label: const Text('Buka di Google Maps'),
                        ),
                      ),
                    const SizedBox(height: 8),
                    if ((t['address'] ?? '').toString().isNotEmpty)
                      _infoRow('Alamat', t['address'].toString()),
                    if ((t['device_info'] ?? '').toString().isNotEmpty)
                      _infoRow('Device', t['device_info'].toString()),
                    if ((t['user_agent'] ?? '').toString().isNotEmpty)
                      _infoRow('User Agent', t['user_agent'].toString()),
                    if ((t['link_short_url'] ?? '').toString().isNotEmpty)
                      _infoRow('Link', t['link_short_url'].toString(), copyable: true),
                    _infoRow('Waktu', _formatTime((t['created_at'] as num?)?.toInt() ?? 0)),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _infoRow(String label, String value, {bool copyable = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label, style: AppTypography.menuSubtitle().copyWith(fontSize: 11, fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: Text(value, style: AppTypography.menuSubtitle().copyWith(fontSize: 12)),
          ),
          if (copyable)
            IconButton(
              icon: const Icon(Icons.copy_rounded, size: 16, color: AppColors.dashAccent),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: value));
                showSyncSnack(context, '$label disalin', success: true);
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ],
      ),
    );
  }

  Future<bool?> _showRename(Map<String, dynamic> t) async {
    final ctrl = TextEditingController(text: (t['custom_name'] ?? '').toString());
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Target'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nama target (mis: Budi / Kantor)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
        ],
      ),
    );
    if (result == true) {
      final token = _token();
      if (token == null) return false;
      try {
        final res = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/api/tools/target/${t['id']}/rename'),
          headers: {'Content-Type': 'application/json', 'x-auth-token': token},
          body: jsonEncode({'custom_name': ctrl.text.trim()}),
        ).timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          if (mounted) showSyncSnack(context, 'Tersimpan', success: true);
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  Future<bool?> _showDeleteConfirm(Map<String, dynamic> t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus target?'),
        content: Text('Target ${_displayName(t)} beserta fotonya akan dihapus permanen.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final token = _token();
      if (token == null) return false;
      try {
        final res = await http.delete(
          Uri.parse('${ApiConfig.baseUrl}/api/tools/target/${t['id']}'),
          headers: {'x-auth-token': token},
        ).timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          if (mounted) showSyncSnack(context, 'Terhapus', success: true);
          return true;
        }
      } catch (_) {}
    }
    return false;
  }
}

class _TargetCard extends StatelessWidget {
  const _TargetCard({
    required this.target,
    required this.fullUrl,
    required this.timeLabel,
    required this.displayName,
    required this.onTap,
  });

  final Map<String, dynamic> target;
  final String Function(String) fullUrl;
  final String timeLabel;
  final String displayName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final photos = <String>[];
    try {
      for (final p in (target['photo_front'] as List? ?? const [])) photos.add(p.toString());
      for (final p in (target['photo_back'] as List? ?? const [])) photos.add(p.toString());
    } catch (e) {
      print('[TARGET CARD] photos parse error: $e');
    }
    final thumb = photos.isNotEmpty ? photos.first : null;
    final lat = target['latitude'];
    final lng = target['longitude'];
    final hasGeo = (lat is num) && (lng is num);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Ink(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ElegantCard.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.neoBlack, width: 2),
            boxShadow: NeoShadow.hard(dx: 2, dy: 2),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: thumb != null
                    ? Image.network(
                        fullUrl(thumb),
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _placeholder(),
                      )
                    : _placeholder(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName, style: AppTypography.menuTitle().copyWith(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Text(
                      hasGeo ? '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}' : (target['ip'] ?? '-').toString(),
                      style: AppTypography.menuSubtitle().copyWith(fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(timeLabel, style: AppTypography.menuSubtitle().copyWith(fontSize: 10, color: AppColors.dashTextMuted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.neoBlack),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: AppColors.dashAccent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.person_rounded, color: AppColors.dashAccent, size: 28),
    );
  }
}
