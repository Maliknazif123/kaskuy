// Cara bayar (bendahara): gambar QRIS dan nomor rekening / e-wallet
// yang muncul di HP anggota saat menekan "Aku sudah bayar".

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../data/grup_online_repository.dart';

/// Batas ukuran gambar QRIS (byte) supaya muat di dokumen grup.
const batasQris = 250 * 1024;

class CaraBayarPage extends ConsumerStatefulWidget {
  const CaraBayarPage({super.key});

  @override
  ConsumerState<CaraBayarPage> createState() => _CaraBayarPageState();
}

class _CaraBayarPageState extends ConsumerState<CaraBayarPage> {
  final _info = TextEditingController();
  Uint8List? _qris;
  bool _siap = false;
  bool _sibuk = false;
  String? _galat;

  @override
  void initState() {
    super.initState();
    Future(() async {
      final info = await ref.read(caraBayarProvider.future);
      final qris = await ref.read(qrisProvider.future);
      if (!mounted) return;
      setState(() {
        _info.text = info ?? '';
        _qris = qris == null || qris.isEmpty ? null : base64Decode(qris);
        _siap = true;
      });
    });
  }

  @override
  void dispose() {
    _info.dispose();
    super.dispose();
  }

  Future<void> _pilihQris() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1000, maxHeight: 1400, imageQuality: 85);
      if (f == null) return;
      final isi = await f.readAsBytes();
      setState(() {
        _qris = isi.length > batasQris ? _qris : isi;
        _galat = isi.length > batasQris ? 'Gambarnya terlalu besar. Potong (crop) bagian QR-nya saja, lalu coba lagi.' : null;
      });
    } catch (e) {
      setState(() => _galat = 'Tidak bisa membuka gambar: $e');
    }
  }

  Future<void> _simpan() async {
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      await ref
          .read(grupOnlineRepositoryProvider)
          .simpanCaraBayar(info: _info.text, qris: _qris == null ? '' : base64Encode(_qris!));
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cara bayar tersimpan')));
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teks = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Cara bayar')),
      body: !_siap
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                Text(
                  'Muncul di HP anggota saat mereka menekan "Aku sudah bayar". Anggota scan QRIS atau transfer, '
                  'lalu kirim bukti. Kamu (atau admin kedua) tinggal cek dan terima.',
                  style: TextStyle(color: context.gaya.redup, height: 1.4),
                ),
                const SizedBox(height: 16),
                KartuTebal(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('QRIS', style: teks.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        'Pakai QRIS milikmu dari aplikasi bank atau e-wallet (DANA, GoPay, OVO, ShopeePay). '
                        'Screenshot QR-nya, lalu pilih di sini.',
                        style: TextStyle(fontSize: 13, color: context.gaya.redup),
                      ),
                      const SizedBox(height: 12),
                      if (_qris != null) ...[
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.memory(_qris!, height: 240, fit: BoxFit.contain),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pilihQris,
                              icon: const Icon(Icons.qr_code_2),
                              label: Text(_qris == null ? 'Pilih gambar QRIS' : 'Ganti'),
                            ),
                          ),
                          if (_qris != null) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => setState(() => _qris = null),
                                child: const Text('Hapus'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _info,
                  maxLength: 200,
                  maxLines: 3,
                  minLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Rekening / e-wallet (opsional)',
                    hintText: 'misal: BCA 1234567890 a.n. Sari\nDANA 0812 3456 7890',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(onPressed: _sibuk ? null : _simpan, child: Text(_sibuk ? 'Menyimpan...' : 'Simpan')),
                if (_galat != null) ...[
                  const SizedBox(height: 10),
                  Text(_galat!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
    );
  }
}
