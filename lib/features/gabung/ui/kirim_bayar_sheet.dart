// "Aku sudah bayar": pilih periode, nominal, foto bukti, lalu kirim ke bendahara.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/bagikan.dart';
import '../../../core/format/rupiah.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../data/gabung_repository.dart';
import '../data/grup_saya.dart';

/// Batas ukuran foto bukti (byte) supaya muat di satu dokumen Firestore.
const batasBukti = 330 * 1024;

Future<void> bukaKirimBayar(BuildContext context, DataGrupSaya data) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => KirimBayarSheet(data: data),
);

class KirimBayarSheet extends ConsumerStatefulWidget {
  const KirimBayarSheet({super.key, required this.data});
  final DataGrupSaya data;

  @override
  ConsumerState<KirimBayarSheet> createState() => _KirimBayarSheetState();
}

class _KirimBayarSheetState extends ConsumerState<KirimBayarSheet> {
  late final _pilihan = widget.data.periodeBisaDiajukan;
  late int? _periode = _pilihan.isEmpty ? null : _pilihan.last;
  late final _nominal = TextEditingController(
    text: angka(widget.data.ringkasan.iuran * (widget.data.saya?.bagian ?? 2) ~/ 2),
  );
  final _catatan = TextEditingController();
  List<int>? _foto;
  bool _sibuk = false;
  String? _galat;

  @override
  void dispose() {
    _nominal.dispose();
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _ambilFoto(ImageSource sumber) async {
    try {
      final f = await ImagePicker().pickImage(source: sumber, maxWidth: 900, maxHeight: 1400, imageQuality: 60);
      if (f == null) return;
      final isi = await f.readAsBytes();
      setState(() {
        _foto = isi.length > batasBukti ? null : isi;
        _galat = isi.length > batasBukti ? 'Fotonya terlalu besar. Coba screenshot bukti transfernya saja.' : null;
      });
    } catch (e) {
      setState(() => _galat = 'Tidak bisa membuka foto: $e');
    }
  }

  Future<void> _kirim() async {
    final r = widget.data.ringkasan;
    final nominal = bacaNominal(_nominal.text);
    if (_periode == null || nominal == null || nominal <= 0) {
      setState(() => _galat = 'Pilih periode dan isi nominalnya.');
      return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      await ref
          .read(gabungRepositoryProvider)
          .kirimBayar(
            widget.data.kode,
            anggotaId: widget.data.akun!.anggotaId!,
            periode: r.kunciPeriode[_periode!],
            nominal: nominal,
            catatan: _catatan.text,
            bukti: _foto == null ? '' : base64Encode(_foto!),
            sekarang: ref.read(jamProvider)(),
          );
      await ref.read(grupSayaProvider.notifier).segarkan();
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Terkirim! Tinggal tunggu bendahara konfirmasi.')),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.data.ringkasan;
    final teks = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Aku sudah bayar', style: teks.headlineSmall),
            const SizedBox(height: 4),
            const Text('Bendahara akan cek lalu konfirmasi. Status kamu berubah jadi lunas setelah diterima.'),
            if (widget.data.adaQris || widget.data.bayarInfo.isNotEmpty) ...[
              const SizedBox(height: 16),
              CaraBayarAnggota(data: widget.data),
            ],
            const SizedBox(height: 16),
            if (_pilihan.isEmpty)
              const Text('Semua iuran kamu sudah lunas atau sedang menunggu konfirmasi. Mantap!')
            else ...[
              Text('Iuran ${r.satuan}', style: teks.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final i in _pilihan)
                    ChoiceChip(
                      label: Text(r.labelPeriode[i]),
                      selected: _periode == i,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _periode = i),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nominal,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _catatan,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Catatan (opsional)', hintText: 'misal: transfer BCA / titip ke Raka'),
              ),
              Text('Foto bukti (opsional)', style: teks.titleSmall),
              const SizedBox(height: 8),
              if (_foto != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(_fotoBytes, height: 160, fit: BoxFit.cover),
                ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _ambilFoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Kamera'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _ambilFoto(ImageSource.gallery),
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Galeri'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _sibuk ? null : _kirim, child: Text(_sibuk ? 'Mengirim...' : 'Kirim ke bendahara')),
            ],
            if (_galat != null) ...[
              const SizedBox(height: 10),
              Text(_galat!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
    );
  }

  Uint8List get _fotoBytes => Uint8List.fromList(_foto!);
}

/// QRIS dan rekening/e-wallet bendahara. Gambar QRIS baru diunduh saat dibuka.
class CaraBayarAnggota extends ConsumerStatefulWidget {
  const CaraBayarAnggota({super.key, required this.data});
  final DataGrupSaya data;

  @override
  ConsumerState<CaraBayarAnggota> createState() => _CaraBayarAnggotaState();
}

class _CaraBayarAnggotaState extends ConsumerState<CaraBayarAnggota> {
  late final Future<Uint8List?> _qris = widget.data.adaQris
      ? ref.read(gabungRepositoryProvider).ambilQris(widget.data.kode).then((b) => b.isEmpty ? null : base64Decode(b))
      : Future.value(null);

  @override
  Widget build(BuildContext context) {
    final info = widget.data.bayarInfo;
    return KartuTebal(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Bayar ke bendahara', style: Theme.of(context).textTheme.titleMedium),
          if (widget.data.adaQris)
            FutureBuilder(
              future: _qris,
              builder: (context, s) {
                if (s.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                }
                final gambar = s.data;
                if (gambar == null) return const Padding(padding: EdgeInsets.only(top: 8), child: Text('QRIS gagal dimuat.'));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.all(8),
                        child: Image.memory(gambar, height: 260, fit: BoxFit.contain, semanticLabel: 'QRIS bendahara'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Scan pakai aplikasi bank/e-wallet di HP lain, atau simpan gambarnya lalu pilih "upload QR dari galeri".',
                      style: TextStyle(fontSize: 12, color: context.gaya.redup),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => bagikan(
                        context,
                        berkas: [XFile.fromData(gambar, mimeType: 'image/jpeg', name: 'qris-kaskuy.jpg')],
                        namaBerkas: const ['qris-kaskuy.jpg'],
                      ),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Simpan / bagikan QRIS'),
                    ),
                  ],
                );
              },
            ),
          if (info.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: SelectableText(info, style: const TextStyle(height: 1.4, fontWeight: FontWeight.w600))),
                IconButton(
                  tooltip: 'Salin',
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: info));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Disalin')));
                    }
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
