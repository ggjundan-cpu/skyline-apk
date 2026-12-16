import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../config/api_config.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';
import '../widgets/sync_backgrounds.dart';
import '../widgets/sync_widgets.dart';

class HelperScreen extends StatefulWidget {
  const HelperScreen({super.key});

  @override
  State<HelperScreen> createState() => _HelperScreenState();
}

class _HelperScreenState extends State<HelperScreen> {
  final _api = ApiClient();
  final _usernameCtrl = TextEditingController();
  bool _loading = false;
  bool _uploading = false;
  Map<String, dynamic>? _qrisData;
  Timer? _pollTimer;
  Timer? _tickTimer;
  int _timeLeft = 300;
  File? _proofFile;
  String _status = 'idle';
  bool _sheetOpen = false;
  StateSetter? _sheetSetState;

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    _usernameCtrl.dispose();
    super.dispose();
  }

  void _refreshSheet() {
    if (!mounted) return;
    final setter = _sheetSetState;
    if (setter != null) {
      try { setter(() {}); } catch (_) {}
    }
  }

  Future<void> _pickProof() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked != null && mounted) {
      setState(() => _proofFile = File(picked.path));
      _refreshSheet();
    }
  }

  Future<void> _start() async {
    final username = _usernameCtrl.text.trim();
    if (username.length < 3) {
      showSyncSnack(context, 'Username minimal 3 karakter', error: true);
      return;
    }

    setState(() => _loading = true);
    try {
      final data = await _api.postJson('/api/helper/create', body: {'username': username});
      if (data['success'] != true) {
        throw ApiException(data['error']?.toString() ?? 'Gagal membuat invoice');
      }

      setState(() {
        _qrisData = data;
        _status = (data['status'] ?? 'waiting_proof').toString();
        _timeLeft = (data['expires_in'] as num?)?.toInt() ?? 300;
        _proofFile = null;
      });

      _pollTimer?.cancel();
      _tickTimer?.cancel();
      _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) => _check());
      _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_timeLeft > 0) {
          _timeLeft--;
          _refreshSheet();
        }
      });

      if (mounted) _showSheet();
    } on ApiException catch (e) {
      if (mounted) showSyncSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Error: $e', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _uploadProof() async {
    final id = _qrisData?['invoice_id']?.toString();
    if (id == null) return;
    if (_proofFile == null) {
      showSyncSnack(context, 'Wajib pilih bukti transfer dulu', error: true);
      return;
    }

    setState(() => _uploading = true);
    _refreshSheet();
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/api/helper/upload-proof');
      final req = http.MultipartRequest('POST', uri);
      req.fields['invoice_id'] = id;
      req.files.add(await http.MultipartFile.fromPath('proof', _proofFile!.path));

      final streamed = await req.send().timeout(const Duration(seconds: 30));
      final resp = await http.Response.fromStream(streamed);

      Map<String, dynamic> data = {};
      try { data = jsonDecode(resp.body) as Map<String, dynamic>; } catch (_) {}

      if (resp.statusCode != 200 || data['success'] != true) {
        throw ApiException(data['error']?.toString() ?? 'Gagal upload bukti (HTTP ${resp.statusCode})');
      }

      setState(() => _status = 'pending');
      if (mounted) showSyncSnack(context, 'Bukti terkirim. Menunggu ACC owner.', success: true);
      _pollTimer ??= Timer.periodic(const Duration(seconds: 10), (_) => _check());
    } on ApiException catch (e) {
      if (mounted) showSyncSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) showSyncSnack(context, 'Error upload: $e', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
      _refreshSheet();
    }
  }

  Future<void> _check({bool showPending = false}) async {
    final id = _qrisData?['invoice_id']?.toString();
    if (id == null) return;

    try {
      final data = await _api.getJson('/api/helper/status/$id');
      final status = (data['status'] ?? '').toString();
      if (mounted) setState(() => _status = status);
      _refreshSheet();

      if (status == 'paid') {
        await _api.postJson('/api/helper/complete', body: {
          'invoice_id': id,
          'username': _usernameCtrl.text.trim(),
        });
        _pollTimer?.cancel();
        _tickTimer?.cancel();
        if (mounted) {
          if (_sheetOpen) {
            Navigator.of(context).pop();
            _sheetOpen = false;
          }
          showSyncSnack(context, 'Cache berhasil di-reset. Silakan login ulang.', success: true);
        }
      } else if (status == 'rejected') {
        _pollTimer?.cancel();
        _tickTimer?.cancel();
        if (mounted) {
          if (_sheetOpen) {
            Navigator.of(context).pop();
            _sheetOpen = false;
          }
          showSyncSnack(context, 'Permintaan reset ditolak owner.', error: true);
        }
      } else if (status == 'expired') {
        _pollTimer?.cancel();
        _tickTimer?.cancel();
        if (mounted) {
          if (_sheetOpen) {
            Navigator.of(context).pop();
            _sheetOpen = false;
          }
          showSyncSnack(context, 'Sesi pembayaran expired. Mulai ulang.', error: true);
        }
      } else if (showPending) {
        if (status == 'pending') {
          if (mounted) showSyncSnack(context, 'Masih menunggu ACC owner.');
        } else if (status == 'waiting_proof') {
          if (mounted) showSyncSnack(context, 'Silakan upload bukti TF dulu.');
        } else if (status == 'not_found') {
          if (mounted) showSyncSnack(context, 'Invoice tidak ditemukan', error: true);
        }
      }
    } catch (e) {
      if (showPending && mounted) {
        showSyncSnack(context, 'Gagal cek status: $e', error: true);
      }
    }
  }

  void _showSheet() {
    if (_sheetOpen) return;
    _sheetOpen = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            _sheetSetState = setSheetState;
            final amount = (_qrisData?['amount'] as num?)?.toInt() ?? 5000;
            final isWaitingProof = _status == 'waiting_proof';
            final isPending = _status == 'pending';

            return Padding(
              padding: EdgeInsets.only(left: 24, right: 24, top: 20, bottom: 24 + MediaQuery.of(context).viewInsets.bottom),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Bayar Reset', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      'Rp ${NumberFormat.decimalPattern('id').format(amount)}',
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.accent2),
                    ),
                    const SizedBox(height: 12),
                    if ((_qrisData?['qr_image']?.toString() ?? '').startsWith('http'))
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          _qrisData!['qr_image'].toString(),
                          height: 220,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Text('QR tidak dapat dimuat'),
                        ),
                      ),
                    if (_qrisData?['manual'] == true) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Scan QR DANZSTORE, lalu upload bukti TF.',
                        style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text('Timer: $_timeLeft detik', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    const SizedBox(height: 14),
                    if (isWaitingProof) ...[
                      const Divider(),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Bukti Transfer', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Upload screenshot bukti TF ke DANZSTORE',
                        style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 10),
                      if (_proofFile != null) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(
                            _proofFile!,
                            height: 180,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _pickProof();
                          setSheetState(() {});
                        },
                        icon: const Icon(Icons.upload_file),
                        label: Text(_proofFile == null ? 'Pilih Bukti TF' : 'Ganti Bukti TF'),
                      ),
                      const SizedBox(height: 12),
                      SyncPrimaryButton(
                        label: _uploading ? 'Mengirim...' : 'KIRIM BUKTI & LANJUTKAN',
                        loading: _uploading,
                        onPressed: () async {
                          if (_uploading) return;
                          await _uploadProof();
                          setSheetState(() {});
                        },
                      ),
                    ],
                    if (isPending) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'Bukti terkirim. Menunggu ACC owner.',
                        style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      SyncPrimaryButton(
                        label: 'CEK PEMBAYARAN',
                        onPressed: () async {
                          await _check(showPending: true);
                          setSheetState(() {});
                        },
                      ),
                    ],
                    if (isWaitingProof) ...[
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: () async {
                          await _check(showPending: true);
                          setSheetState(() {});
                        },
                        child: const Text('CEK STATUS'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      _sheetOpen = false;
      _sheetSetState = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.light(),
      child: Scaffold(
        appBar: AppBar(title: Text('PULIHKAN', style: AppTypography.brand(size: 20))),
        body: SakuraMeshBackground(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              FadeSlideIn(
                child: SyncCard(
                  child: const SectionTitle('Reset Cache Device', subtitle: 'Untuk akun yang terdaftar di perangkat lain'),
                ),
              ),
              const SizedBox(height: 20),
              FadeSlideIn(
                delay: const Duration(milliseconds: 80),
                child: TextField(
                  controller: _usernameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FadeSlideIn(
                delay: const Duration(milliseconds: 140),
                child: SyncPrimaryButton(
                  label: 'MULAI RESET',
                  loading: _loading,
                  icon: Icons.build_circle_outlined,
                  onPressed: _start,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
