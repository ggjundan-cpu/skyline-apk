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

  Map<String, String> _parseAddress(String raw) {
    final out = <String, String>{
      'desa': '-', 'kecamatan': '-', 'kota': '-',
      'provinsi': '-', 'kodepos': '-', 'negara': 'Indonesia',
    };
    if (raw.trim().isEmpty) return out;
    try {
      final p = jsonDecode(raw) as Map<String, dynamic>;
      String pick(dynamic v) {
        final s = (v ?? '').toString().trim();
        return s.isEmpty ? '-' : s;
      }
      // Legacy format (desa/kecamatan/kota/provinsi/kodepos/negara)
      if (p['desa'] != null || p['kecamatan'] != null || p['kota'] != null || p['provinsi'] != null) {
        out['desa'] = pick(p['desa']);
        out['kecamatan'] = pick(p['kecamatan']);
        out['kota'] = pick(p['kota']);
        out['provinsi'] = pick(p['provinsi']);
        out['kodepos'] = pick(p['kodepos']);
        out['negara'] = pick(p['negara']);
        return out;
      }
      // BigDataCloud format
      out['desa'] = pick(p['locality']);
      out['kecamatan'] = pick(p['city']);
      out['kota'] = pick(p['city']);
      out['provinsi'] = pick(p['principalSubdivision']);
      out['kodepos'] = pick(p['postcode']);
      out['negara'] = pick(p['countryName']);
      final li = p['localityInfo'];
      final adm = (li is Map) ? li['administrative'] : null;
      if (adm is List) {
        for (final item in adm) {
          if (item is! Map) continue;
          final name = (item['name'] ?? '').toString().trim();
          final desc = (item['description'] ?? '').toString().toLowerCase();
          final level = item['adminLevel'];
          if (name.isEmpty) continue;
          if (level == 4) out['provinsi'] = name;
          if (level == 5) out['kota'] = name;
          if (desc.contains('kecamatan')) out['kecamatan'] = name;
          if (desc.contains('desa') || desc.contains('kelurahan')) out['desa'] = name;
        }
      }
      if (out['kecamatan'] == '-' && out['desa'] != '-') out['kecamatan'] = out['desa']!;
    } catch (_) {}
    return out;
  }

  List<Widget> _buildAddressRows(String raw, dynamic lat, dynamic lng) {
    final a = _parseAddress(raw);
    final rows = <Widget>[
      _infoRow('Desa/Kelurahan', a['desa'] ?? '-'),
      _infoRow('Kecamatan', a['kecamatan'] ?? '-'),
      _infoRow('Kabupaten/Kota', a['kota'] ?? '-'),
      _infoRow('Provinsi', a['provinsi'] ?? '-'),
      _infoRow('Kode Pos', a['kodepos'] ?? '-'),
      _infoRow('Negara', a['negara'] ?? '-'),
    ];
    final latS = (lat ?? '').toString().trim();
    final lngS = (lng ?? '').toString().trim();
    if (latS.isNotEmpty && lngS.isNotEmpty && latS != 'null' && lngS != 'null') {
      rows.add(_infoRow('Koordinat', '$latS, $lngS'));
    }
    return rows;
  }

  String _formatDeviceInfo(String raw) {
    if (raw.isEmpty) return '';
    try {
      final p = jsonDecode(raw) as Map<String, dynamic>;
      final out = <String>[];
      if (p['ram'] != null) out.add('RAM: ${p['ram']}');
      if (p['cpu'] != null) out.add('CPU: ${p['cpu']}');
      if (p['baterai'] != null) out.add('Baterai: ${p['baterai']}');
      return out.isEmpty ? raw : out.join('\n');
    } catch (_) { return raw; }
  }

  Widget _photoTile(List<String> photos, int i) {
    return GestureDetector(
      onTap: () => _openViewer(photos, i),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          _fullUrl(photos[i]),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: AppColors.dashAccent.withValues(alpha: 0.1),
            child: const Icon(Icons.image_not_supported_rounded),
          ),
        ),
      ),
    );
  }

  void _openViewer(List<String> photos, int index) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => _PhotoViewerModal(
        photos: photos,
        fullUrl: _fullUrl,
        initialIndex: index,
      ),
    ));
  }

  String _formatTime(int unix) {
    final d = DateTime.fromMillisecondsSinceEpoch(unix * 1000);
    return DateFormat('dd MMM yyyy · HH:mm').format(d);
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
            final frontPhotos = <String>[];
            final backPhotos = <String>[];
            for (final p in (t['photo_front'] as List? ?? const [])) frontPhotos.add(p.toString());
            for (final p in (t['photo_back'] as List? ?? const [])) backPhotos.add(p.toString());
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
                    if (frontPhotos.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(children: [
                        const Icon(Icons.camera_alt_rounded, size: 16),
                        const SizedBox(width: 6),
                        Text('Kamera Depan (${frontPhotos.length})',
                            style: AppTypography.menuTitle().copyWith(fontSize: 13)),
                      ]),
                      const SizedBox(height: 8),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          childAspectRatio: 1,
                        ),
                        itemCount: frontPhotos.length,
                        itemBuilder: (_, i) => _photoTile(frontPhotos, i),
                      ),
                    ],
                    if (backPhotos.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(children: [
                        const Icon(Icons.camera_rear_rounded, size: 16),
                        const SizedBox(width: 6),
                        Text('Kamera Belakang (${backPhotos.length})',
                            style: AppTypography.menuTitle().copyWith(fontSize: 13)),
                      ]),
                      const SizedBox(height: 8),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets.zero,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          childAspectRatio: 1,
                        ),
                        itemCount: backPhotos.length,
                        itemBuilder: (_, i) => _photoTile(backPhotos, i),
                      ),
                    ],
                                        if (frontPhotos.isEmpty && backPhotos.isEmpty)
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
                                          ..._buildAddressRows(
                        (t['address'] ?? '').toString(),
                        t['latitude'],
                        t['longitude'],
                      ),
                    if ((t['device_info'] ?? '').toString().isNotEmpty)
                      _infoRow('Device', _formatDeviceInfo(t['device_info'].toString())),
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
    final frontPhotos = <String>[];
    final backPhotos = <String>[];
    try {
      for (final p in (target['photo_front'] as List? ?? const [])) frontPhotos.add(p.toString());
      for (final p in (target['photo_back'] as List? ?? const [])) backPhotos.add(p.toString());
    } catch (e) {
      print('[TARGET CARD] photos parse error: $e');
    }
    final thumb = frontPhotos.isNotEmpty ? frontPhotos.first
                : (backPhotos.isNotEmpty ? backPhotos.first : null);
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


class _PhotoViewerModal extends StatefulWidget {
  const _PhotoViewerModal({
    required this.photos,
    required this.fullUrl,
    required this.initialIndex,
  });

  final List<String> photos;
  final String Function(String) fullUrl;
  final int initialIndex;

  @override
  State<_PhotoViewerModal> createState() => _PhotoViewerModalState();
}

class _PhotoViewerModalState extends State<_PhotoViewerModal> {
  late int _current;
  late PageController _pageCtrl;
  bool _showGrid = false;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex;
    _pageCtrl = PageController(initialPage: _current);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goPrev() {
    if (_current > 0) {
      _pageCtrl.previousPage(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  void _goNext() {
    if (_current < widget.photos.length - 1) {
      _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  void _jumpTo(int i) {
    _pageCtrl.dispose();
    setState(() {
      _current = i;
      _showGrid = false;
      _pageCtrl = PageController(initialPage: i);
    });
  }

  Widget _navBtn(String label, {VoidCallback? onTap, Color bg = AppColors.neoBlack, Color fg = AppColors.neoWhite}) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: AppColors.neoBlack, width: 2),
            boxShadow: onTap == null ? null : NeoShadow.hardSm(),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: onTap == null ? fg.withValues(alpha: 0.4) : fg,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photos.length;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _showGrid ? _buildGrid(total) : _buildViewer(total),
      ),
    );
  }

  Widget _buildViewer(int total) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            '${_current + 1} / $total',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.neoCyan,
              letterSpacing: 1.5,
            ),
          ),
        ),
        Expanded(
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: total,
            onPageChanged: (i) => setState(() => _current = i),
            itemBuilder: (context, i) {
              return InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Center(
                  child: Image.network(
                    widget.fullUrl(widget.photos[i]),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.broken_image_rounded,
                      color: Colors.white54,
                      size: 64,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _navBtn('PREV', onTap: _current > 0 ? _goPrev : null),
              const SizedBox(width: 8),
              _navBtn('NEXT', onTap: _current < total - 1 ? _goNext : null, bg: AppColors.neoCyan, fg: AppColors.neoBlack),
              const SizedBox(width: 8),
              _navBtn('SEMUA FOTO', onTap: () => setState(() => _showGrid = true)),
              const SizedBox(width: 8),
              _navBtn('TUTUP', onTap: () => Navigator.pop(context), bg: AppColors.error, fg: AppColors.neoWhite),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(int total) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SEMUA FOTO ($total)',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.neoCyan,
                  letterSpacing: 1,
                ),
              ),
              _navBtn('KEMBALI', onTap: () => setState(() => _showGrid = false), bg: AppColors.neoCyan, fg: AppColors.neoBlack),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: total,
            itemBuilder: (context, i) {
              final active = i == _current;
              return GestureDetector(
                onTap: () => _jumpTo(i),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: active ? AppColors.neoCyan : Colors.white24,
                      width: active ? 2 : 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.network(
                      widget.fullUrl(widget.photos[i]),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: Colors.white10,
                        child: const Icon(Icons.broken_image_rounded, size: 20, color: Colors.white38),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
