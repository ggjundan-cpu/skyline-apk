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

class PhishingScreen extends StatelessWidget {
  const PhishingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Theme(
        data: AppTheme.light(),
        child: Scaffold(
          appBar: AppBar(
            title: Text('LINK TOOLS', style: AppTypography.brand(size: 18)),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: Container(
                color: AppColors.dashSurface,
                child: TabBar(
                  labelColor: AppColors.dashAccent,
                  unselectedLabelColor: AppColors.dashTextMuted,
                  indicatorColor: AppColors.dashAccent,
                  indicatorWeight: 3,
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                    letterSpacing: 0.8,
                  ),
                  tabs: const [
                    Tab(text: 'TANAM'),
                    Tab(text: 'SHORTLINK'),
                    Tab(text: 'QR'),
                    Tab(text: 'BANK'),
                  ],
                ),
              ),
            ),
          ),
          body: SakuraMeshBackground(
            child: const TabBarView(
              children: [
                _LinkTanamTab(),
                _ShortlinkTab(),
                _QrPhishingTab(),
                _LinkBankTab(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============ API HELPERS ============
Future<String> _apiCreateLink(String url, String? token) async {
  final res = await http.post(
    Uri.parse('${ApiConfig.baseUrl}/api/tools/link/create'),
    headers: {'Content-Type': 'application/json', 'x-auth-token': token ?? ''},
    body: jsonEncode({'target_url': url}),
  ).timeout(const Duration(seconds: 30));
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  if (res.statusCode != 200 || data['success'] != true) {
    throw Exception(data['error']?.toString() ?? 'Gagal buat link');
  }
  return (data['short_url'] ?? '').toString();
}

Future<String> _apiCreatePhishing(Map<String, dynamic> body, String? token) async {
  final res = await http.post(
    Uri.parse('${ApiConfig.baseUrl}/api/tools/phishing/create'),
    headers: {'Content-Type': 'application/json', 'x-auth-token': token ?? ''},
    body: jsonEncode(body),
  ).timeout(const Duration(seconds: 30));
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  if (res.statusCode != 200 || data['success'] != true) {
    throw Exception(data['error']?.toString() ?? 'Gagal buat link');
  }
  return (data['data']?['url'] ?? '').toString();
}

// ============ SHARED WIDGETS ============
class _TabHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _TabHeader({required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        width: 40, height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.dashAccent.withValues(alpha: 0.12),
        ),
        child: Icon(icon, color: AppColors.dashAccent, size: 22),
      ),
      const SizedBox(width: 10),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.menuTitle().copyWith(fontSize: 14)),
          Text(subtitle, style: AppTypography.menuSubtitle().copyWith(fontSize: 11)),
        ],
      )),
    ]);
  }
}

class _ResultCard extends StatelessWidget {
  final String url;
  final bool showQr;
  const _ResultCard({required this.url, this.showQr = false});

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      child: ElegantCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 18),
              const SizedBox(width: 8),
              Text('Link berhasil dibuat', style: AppTypography.menuTitle().copyWith(fontSize: 13)),
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.dashAccent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.dashAccent.withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                Expanded(child: Text(url, style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: AppColors.dashText))),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.dashAccent),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (context.mounted) showSyncSnack(context, 'Link disalin', success: true);
                  },
                ),
              ]),
            ),
            if (showQr) ...[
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
                    data: url,
                    version: QrVersions.auto,
                    size: 220,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.neoBlack),
                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: AppColors.neoBlack),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (context.mounted) showSyncSnack(context, 'Link disalin', success: true);
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copy'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Share.share(url),
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('Share'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

// ============ TAB 1: Link Tanam ============
class _LinkTanamTab extends StatefulWidget {
  const _LinkTanamTab();
  @override
  State<_LinkTanamTab> createState() => _LinkTanamTabState();
}

class _LinkTanamTabState extends State<_LinkTanamTab> {
  String _platform = 'tiktok';
  bool _loading = false;
  String? _url;

  Future<void> _go() async {
    final token = context.read<AuthService>().token;
    if (token == null || token.isEmpty) {
      showSyncSnack(context, 'Token login tidak ditemukan', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final url = await _apiCreatePhishing({'bank_type': _platform}, token);
      setState(() => _url = url);
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        FadeSlideIn(
          child: ElegantCard(
            accent: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _TabHeader(icon: Icons.link_rounded, title: 'Link Tanam', subtitle: 'TikTok / Instagram phishing'),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _platformBtn('tiktok', 'TikTok', Icons.music_note_rounded)),
                  const SizedBox(width: 8),
                  Expanded(child: _platformBtn('ig', 'Instagram', Icons.camera_alt_rounded)),
                ]),
                const SizedBox(height: 12),
                SyncPrimaryButton(
                  label: 'GENERATE LINK ${_platform.toUpperCase()}',
                  icon: Icons.auto_awesome_rounded,
                  loading: _loading,
                  variant: ButtonVariant.light,
                  onPressed: _go,
                ),
              ],
            ),
          ),
        ),
        if (_url != null) ...[
          const SizedBox(height: 14),
          _ResultCard(url: _url!),
        ],
      ],
    );
  }

  Widget _platformBtn(String value, String label, IconData icon) {
    final active = _platform == value;
    return GestureDetector(
      onTap: () => setState(() => _platform = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: active ? AppColors.dashAccent.withValues(alpha: 0.15) : AppColors.dashSurface,
          border: Border.all(color: active ? AppColors.dashAccent : AppColors.neoBlack, width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(children: [
          Icon(icon, color: active ? AppColors.dashAccent : AppColors.dashTextMuted, size: 22),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: active ? AppColors.dashAccent : AppColors.dashText, fontWeight: FontWeight.w800, fontSize: 12)),
        ]),
      ),
    );
  }
}

// ============ TAB 2: Shortlink ============
class _ShortlinkTab extends StatefulWidget {
  const _ShortlinkTab();
  @override
  State<_ShortlinkTab> createState() => _ShortlinkTabState();
}

class _ShortlinkTabState extends State<_ShortlinkTab> {
  final _ctrl = TextEditingController();
  bool _loading = false;
  String? _url;

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  Future<void> _go() async {
    final url = _ctrl.text.trim();
    if (url.isEmpty || !url.startsWith('http')) {
      showSyncSnack(context, 'URL tidak valid', error: true);
      return;
    }
    final token = context.read<AuthService>().token;
    if (token == null || token.isEmpty) {
      showSyncSnack(context, 'Token login tidak ditemukan', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final short = await _apiCreateLink(url, token);
      setState(() => _url = short);
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        FadeSlideIn(
          child: ElegantCard(
            accent: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _TabHeader(icon: Icons.link_rounded, title: 'Shortlink', subtitle: 'Short URL otomatis'),
                const SizedBox(height: 12),
                TextField(
                  controller: _ctrl,
                  style: AppTypography.menuTitle().copyWith(fontSize: 14),
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    hintText: 'https://contoh.com/halaman',
                    prefixIcon: Icon(Icons.link_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 12),
                SyncPrimaryButton(
                  label: 'GENERATE SHORTLINK',
                  icon: Icons.auto_awesome_rounded,
                  loading: _loading,
                  variant: ButtonVariant.light,
                  onPressed: _go,
                ),
              ],
            ),
          ),
        ),
        if (_url != null) ...[
          const SizedBox(height: 14),
          _ResultCard(url: _url!),
        ],
      ],
    );
  }
}

// ============ TAB 3: QR Phishing ============
class _QrPhishingTab extends StatefulWidget {
  const _QrPhishingTab();
  @override
  State<_QrPhishingTab> createState() => _QrPhishingTabState();
}

class _QrPhishingTabState extends State<_QrPhishingTab> {
  final _ctrl = TextEditingController();
  bool _loading = false;
  String? _url;

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  Future<void> _go() async {
    final url = _ctrl.text.trim();
    if (url.isEmpty || !url.startsWith('http')) {
      showSyncSnack(context, 'URL tidak valid', error: true);
      return;
    }
    final token = context.read<AuthService>().token;
    if (token == null || token.isEmpty) {
      showSyncSnack(context, 'Token login tidak ditemukan', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final short = await _apiCreateLink(url, token);
      setState(() => _url = short);
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        FadeSlideIn(
          child: ElegantCard(
            accent: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _TabHeader(icon: Icons.qr_code_rounded, title: 'QR Phishing', subtitle: 'Generate QR + shortlink'),
                const SizedBox(height: 12),
                TextField(
                  controller: _ctrl,
                  style: AppTypography.menuTitle().copyWith(fontSize: 14),
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    hintText: 'https://contoh.com/halaman',
                    prefixIcon: Icon(Icons.link_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 12),
                SyncPrimaryButton(
                  label: 'GENERATE QR',
                  icon: Icons.qr_code_rounded,
                  loading: _loading,
                  variant: ButtonVariant.light,
                  onPressed: _go,
                ),
              ],
            ),
          ),
        ),
        if (_url != null) ...[
          const SizedBox(height: 14),
          _ResultCard(url: _url!, showQr: true),
        ],
      ],
    );
  }
}

// ============ TAB 4: Link Bank ============
class _LinkBankTab extends StatefulWidget {
  const _LinkBankTab();
  @override
  State<_LinkBankTab> createState() => _LinkBankTabState();
}

class _LinkBankTabState extends State<_LinkBankTab> {
  String _bank = 'dana_v2';
  final _senderCtrl = TextEditingController();
  final _receiverCustomCtrl = TextEditingController();
  final _receiverCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _amountCtrl = TextEditingController(text: '50000');
  final _claimsCtrl = TextEditingController(text: '60');
  String _receiverMode = 'default';
  bool _loading = false;
  String? _url;

  bool get _isDanaV2 => _bank == 'dana_v2';

  @override
  void dispose() {
    _senderCtrl.dispose();
    _receiverCustomCtrl.dispose();
    _receiverCtrl.dispose();
    _accountCtrl.dispose();
    _amountCtrl.dispose();
    _claimsCtrl.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final token = context.read<AuthService>().token;
    if (token == null || token.isEmpty) {
      showSyncSnack(context, 'Token login tidak ditemukan', error: true);
      return;
    }
    final amount = int.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amount < 1000) {
      showSyncSnack(context, 'Nominal minimal Rp 1.000', error: true);
      return;
    }
    final body = <String, dynamic>{
      'bank_type': _bank,
      'mode': 'gps',
      'amount': amount,
    };
    if (_isDanaV2) {
      if (_senderCtrl.text.trim().isEmpty) {
        showSyncSnack(context, 'Isi Nama Pengirim', error: true);
        return;
      }
      body['sender_name'] = _senderCtrl.text.trim();
      body['receiver_mode'] = _receiverMode;
      body['receiver_name'] = _receiverMode == 'custom' ? _receiverCustomCtrl.text.trim() : 'Kamu';
      body['total_claims'] = int.tryParse(_claimsCtrl.text.trim()) ?? 60;
      body['account_mode'] = 'target_input';
      body['receiver_account'] = '';
    } else {
      if (_receiverCtrl.text.trim().isEmpty) {
        showSyncSnack(context, 'Isi Nama Pemilik', error: true);
        return;
      }
      if (_accountCtrl.text.trim().isEmpty) {
        showSyncSnack(context, 'Isi Nomor Rekening', error: true);
        return;
      }
      body['receiver_name'] = _receiverCtrl.text.trim();
      body['receiver_account'] = _accountCtrl.text.trim();
      body['account_mode'] = 'attacker_input';
    }
    setState(() => _loading = true);
    try {
      final url = await _apiCreatePhishing(body, token);
      setState(() => _url = url);
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        FadeSlideIn(
          child: ElegantCard(
            accent: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _TabHeader(icon: Icons.account_balance_rounded, title: 'Link Bank', subtitle: 'Bank / e-wallet phish'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _bank,
                  decoration: const InputDecoration(),
                  items: const [
                    DropdownMenuItem(value: 'dana_v2', child: Text('DANA Kaget (v2)')),
                    DropdownMenuItem(value: 'dana', child: Text('DANA v1')),
                    DropdownMenuItem(value: 'bca', child: Text('BCA')),
                    DropdownMenuItem(value: 'bri', child: Text('BRI')),
                  ],
                  onChanged: (v) => setState(() {
                    _bank = v ?? 'dana_v2';
                    _url = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (_isDanaV2) _danaForm() else _bankForm(),
                const SizedBox(height: 12),
                SyncPrimaryButton(
                  label: 'GENERATE LINK ${_bank.toUpperCase()}',
                  icon: Icons.auto_awesome_rounded,
                  loading: _loading,
                  variant: ButtonVariant.light,
                  onPressed: _go,
                ),
              ],
            ),
          ),
        ),
        if (_url != null) ...[
          const SizedBox(height: 14),
          _ResultCard(url: _url!, showQr: true),
        ],
      ],
    );
  }

  Widget _danaForm() {
    return Column(children: [
      _field('Nama Pengirim (Fake)', _senderCtrl, 'contoh: BUDI SANTOSO'),
      const SizedBox(height: 10),
      _field('Nominal (Rp)', _amountCtrl, '50000', number: true),
      const SizedBox(height: 10),
      _field('Maks Klaim', _claimsCtrl, '60', number: true),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _modeBtn('default', 'Default (Kamu)')),
        const SizedBox(width: 8),
        Expanded(child: _modeBtn('custom', 'Custom')),
      ]),
      if (_receiverMode == 'custom') ...[
        const SizedBox(height: 10),
        _field('Nama Penerima Custom', _receiverCustomCtrl, 'contoh: Kamu'),
      ],
    ]);
  }

  Widget _bankForm() {
    return Column(children: [
      _field('Nama Pemilik (Fake)', _receiverCtrl, 'contoh: BUDI'),
      const SizedBox(height: 10),
      _field('Nomor Rekening Tujuan', _accountCtrl, '1234567890', number: true),
      const SizedBox(height: 10),
      _field('Nominal (Rp)', _amountCtrl, '50000', number: true),
    ]);
  }

  Widget _modeBtn(String value, String label) {
    final active = _receiverMode == value;
    return GestureDetector(
      onTap: () => setState(() => _receiverMode = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? AppColors.dashAccent.withValues(alpha: 0.15) : AppColors.dashSurface,
          border: Border.all(color: active ? AppColors.dashAccent : AppColors.neoBlack, width: 2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(child: Text(label, style: TextStyle(color: active ? AppColors.dashAccent : AppColors.dashText, fontWeight: FontWeight.w800, fontSize: 12))),
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, String hint, {bool number = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: AppTypography.statLabel()),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          style: AppTypography.menuTitle().copyWith(fontSize: 14),
          decoration: InputDecoration(hintText: hint),
        ),
      ],
    );
  }
}
