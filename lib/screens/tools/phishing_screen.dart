import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/api_config.dart';
import '../../services/auth_service.dart';
import '../../widgets/sync_widgets.dart';

const Color _kCyan = Color(0xFF00E5FF);
const Color _kGreen = Color(0xFF10E981);
const Color _kPink = Color(0xFFFF2A7A);
const Color _kDarkBg = Color(0xFF050810);
const Color _kCardBg = Color(0xFF14192D);

class PhishingScreen extends StatefulWidget {
  const PhishingScreen({super.key});
  @override
  State<PhishingScreen> createState() => _PhishingScreenState();
}

class _PhishingScreenState extends State<PhishingScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kDarkBg,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: const Row(
                children: [
                  Icon(Icons.phishing_rounded, color: _kCyan, size: 26),
                  SizedBox(width: 10),
                  Text(
                    'Link Phishing',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabCtrl,
              labelColor: _kCyan,
              unselectedLabelColor: Colors.white54,
              indicatorColor: _kCyan,
              labelStyle: const TextStyle(
                  fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.0),
              tabs: const [
                Tab(text: 'LINK TANAM'),
                Tab(text: 'LINK BANK'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: const [
                  _LinkTanamTab(),
                  _LinkBankTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// LINK TANAM TAB
// ==========================================
class _LinkTanamTab extends StatefulWidget {
  const _LinkTanamTab();
  @override
  State<_LinkTanamTab> createState() => _LinkTanamTabState();
}

class _LinkTanamTabState extends State<_LinkTanamTab> {
  String _platform = 'tiktok';
  bool _loading = false;
  String? _resultUrl;

  String? _token() => context.read<AuthService>().token;

  Future<void> _generate() async {
    final token = _token();
    if (token == null || token.isEmpty) {
      showSyncSnack(context, 'Token login tidak ditemukan', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/tools/phishing/create'),
            headers: {
              'Content-Type': 'application/json',
              'x-auth-token': token,
            },
            body: jsonEncode({'bank_type': _platform}),
          )
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200 || data['success'] != true) {
        throw Exception(data['error']?.toString() ?? 'Gagal buat link');
      }
      setState(() => _resultUrl = (data['data']?['url'] ?? '').toString());
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy() async {
    if (_resultUrl == null) return;
    await Clipboard.setData(ClipboardData(text: _resultUrl!));
    if (mounted) showSyncSnack(context, 'Link disalin', success: true);
  }

  Future<void> _share() async {
    if (_resultUrl == null) return;
    await Share.share(_resultUrl!);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _kCardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('PILIH PLATFORM',
                    style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                        child: _platformBtn('tiktok', 'TikTok',
                            Icons.music_note_rounded)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: _platformBtn(
                            'ig', 'Instagram', Icons.camera_alt_rounded)),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kCyan,
                      foregroundColor: _kDarkBg,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _loading ? null : _generate,
                    icon: _loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: _kDarkBg))
                        : const Icon(Icons.link_rounded, size: 18),
                    label: Text(
                        _loading
                            ? 'Memproses...'
                            : 'Generate Link ${_platform == 'tiktok' ? 'TikTok' : 'Instagram'}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            letterSpacing: 0.8)),
                  ),
                ),
              ],
            ),
          ),
          if (_resultUrl != null) ...[
            const SizedBox(height: 16),
            _resultCard(_resultUrl!),
          ],
        ],
      ),
    );
  }

  Widget _platformBtn(String value, String label, IconData icon) {
    final active = _platform == value;
    return GestureDetector(
      onTap: () => setState(() => _platform = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: active ? _kCyan.withOpacity(0.15) : Colors.transparent,
          border:
              Border.all(color: active ? _kCyan : Colors.white24, width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: active ? _kCyan : Colors.white54, size: 22),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                    color: active ? _kCyan : Colors.white54,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.5)),
          ],
        ),
      ),
    );
  }

  Widget _resultCard(String url) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kGreen.withOpacity(0.5), width: 2),
      ),
      child: Column(
        children: [
          const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: _kGreen, size: 20),
              SizedBox(width: 8),
              Text('LINK BERHASIL DIBUAT',
                  style: TextStyle(
                      color: _kGreen,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 1.0)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kCyan.withOpacity(0.3)),
            ),
            child: SelectableText(url,
                style: const TextStyle(
                    color: _kCyan, fontSize: 11, fontFamily: 'monospace')),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kCyan,
                    side: const BorderSide(color: _kCyan),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _copy,
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('COPY',
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.8)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _share,
                  icon: const Icon(Icons.share_rounded, size: 16),
                  label: const Text('SHARE',
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.8)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ==========================================
// LINK BANK TAB
// ==========================================
class _LinkBankTab extends StatefulWidget {
  const _LinkBankTab();
  @override
  State<_LinkBankTab> createState() => _LinkBankTabState();
}

class _LinkBankTabState extends State<_LinkBankTab> {
  String _bank = 'dana_v2';
  final _senderCtrl = TextEditingController();
  final _receiverCtrl = TextEditingController();
  final _receiverCustomCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _amountCtrl = TextEditingController(text: '50000');
  final _claimsCtrl = TextEditingController(text: '60');
  String _receiverMode = 'default';
  bool _loading = false;
  String? _resultUrl;

  String? _token() => context.read<AuthService>().token;

  @override
  void dispose() {
    _senderCtrl.dispose();
    _receiverCtrl.dispose();
    _receiverCustomCtrl.dispose();
    _accountCtrl.dispose();
    _amountCtrl.dispose();
    _claimsCtrl.dispose();
    super.dispose();
  }

  bool get _isDanaV2 => _bank == 'dana_v2';

  Future<void> _generate() async {
    final token = _token();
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
      body['receiver_name'] = _receiverMode == 'custom'
          ? _receiverCustomCtrl.text.trim()
          : 'Kamu';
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
      final res = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/tools/phishing/create'),
            headers: {
              'Content-Type': 'application/json',
              'x-auth-token': token,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode != 200 || data['success'] != true) {
        throw Exception(data['error']?.toString() ?? 'Gagal buat link');
      }
      setState(() => _resultUrl = (data['data']?['url'] ?? '').toString());
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Gagal: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy() async {
    if (_resultUrl == null) return;
    await Clipboard.setData(ClipboardData(text: _resultUrl!));
    if (mounted) showSyncSnack(context, 'Link disalin', success: true);
  }

  Future<void> _share() async {
    if (_resultUrl == null) return;
    await Share.share(_resultUrl!);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _kCardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('BANK / E-WALLET',
                    style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: _bank,
                  dropdownColor: _kCardBg,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700),
                  decoration: _inputDeco(),
                  items: const [
                    DropdownMenuItem(
                        value: 'dana_v2',
                        child: Text('DANA Kaget (v2)')),
                    DropdownMenuItem(
                        value: 'dana', child: Text('DANA v1')),
                    DropdownMenuItem(value: 'bca', child: Text('BCA')),
                    DropdownMenuItem(value: 'bri', child: Text('BRI')),
                  ],
                  onChanged: (v) => setState(() {
                    _bank = v ?? 'dana_v2';
                    _resultUrl = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (_isDanaV2) _danaV2Form() else _bankForm(),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kCyan,
                      foregroundColor: _kDarkBg,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _loading ? null : _generate,
                    icon: _loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: _kDarkBg))
                        : const Icon(Icons.link_rounded, size: 18),
                    label: Text(
                        _loading
                            ? 'Memproses...'
                            : 'Generate Link ${_bank.toUpperCase()}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            letterSpacing: 0.8)),
                  ),
                ),
              ],
            ),
          ),
          if (_resultUrl != null) ...[
            const SizedBox(height: 16),
            _resultCard(_resultUrl!),
          ],
        ],
      ),
    );
  }

  Widget _danaV2Form() {
    return Column(
      children: [
        _labeled(
            'Nama Pengirim (Fake)', _senderCtrl, hint: 'contoh: BUDI SANTOSO'),
        const SizedBox(height: 12),
        _labeled('Nominal Hadiah (Rp)', _amountCtrl,
            hint: '50000', number: true),
        const SizedBox(height: 12),
        _labeled('Maksimal Klaim', _claimsCtrl, hint: '60', number: true),
        const SizedBox(height: 12),
        const Text('PENERIMA',
            style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _modeBtn('default', 'Default (Kamu)')),
            const SizedBox(width: 8),
            Expanded(child: _modeBtn('custom', 'Custom')),
          ],
        ),
        if (_receiverMode == 'custom') ...[
          const SizedBox(height: 12),
          _labeled('Nama Penerima Custom', _receiverCustomCtrl,
              hint: 'contoh: Kamu'),
        ],
      ],
    );
  }

  Widget _bankForm() {
    return Column(
      children: [
        _labeled('Nama Pemilik Rekening (Fake)', _receiverCtrl,
            hint: 'contoh: BUDI'),
        const SizedBox(height: 12),
        _labeled('Nomor Rekening Tujuan', _accountCtrl,
            hint: '1234567890', number: true),
        const SizedBox(height: 12),
        _labeled('Nominal (Rp)', _amountCtrl, hint: '50000', number: true),
      ],
    );
  }

  Widget _modeBtn(String value, String label) {
    final active = _receiverMode == value;
    return GestureDetector(
      onTap: () => setState(() => _receiverMode = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? _kCyan.withOpacity(0.15) : Colors.transparent,
          border:
              Border.all(color: active ? _kCyan : Colors.white24, width: 2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Text(label,
              style: TextStyle(
                  color: active ? _kCyan : Colors.white54,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 0.5)),
        ),
      ),
    );
  }

  InputDecoration _inputDeco() {
    return InputDecoration(
      filled: true,
      fillColor: Colors.black.withOpacity(0.4),
      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.15)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.15)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _kCyan, width: 2),
      ),
    );
  }

  Widget _labeled(String label, TextEditingController ctrl,
      {String? hint, bool number = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(),
            style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0)),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          keyboardType: number ? TextInputType.number : TextInputType.text,
          style: const TextStyle(
              color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
          decoration: _inputDeco().copyWith(hintText: hint),
        ),
      ],
    );
  }

  Widget _resultCard(String url) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kGreen.withOpacity(0.5), width: 2),
      ),
      child: Column(
        children: [
          const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: _kGreen, size: 20),
              SizedBox(width: 8),
              Text('LINK BERHASIL DIBUAT',
                  style: TextStyle(
                      color: _kGreen,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 1.0)),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: QrImageView(
                data: url,
                version: QrVersions.auto,
                size: 160,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kCyan.withOpacity(0.3)),
            ),
            child: SelectableText(url,
                style: const TextStyle(
                    color: _kCyan, fontSize: 11, fontFamily: 'monospace')),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kCyan,
                    side: const BorderSide(color: _kCyan),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _copy,
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('COPY',
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.8)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _share,
                  icon: const Icon(Icons.share_rounded, size: 16),
                  label: const Text('SHARE',
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.8)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
