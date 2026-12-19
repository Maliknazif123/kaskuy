// Kartu satu pengajuan "Aku sudah bayar": dipakai bendahara dan admin kedua.

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/format/rupiah.dart';
import '../../../core/format/tanggal.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/avatar_anggota.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../domain/pengajuan.dart';

class KartuPengajuan extends StatelessWidget {
  const KartuPengajuan({
    super.key,
    required this.p,
    required this.nama,
    required this.labelPeriode,
    required this.sibuk,
    required this.onTerima,
    required this.onTolak,
    this.warna,
    this.avatar,
    this.catatanBawah,
  });

  final Pengajuan p;
  final String nama;
  final String labelPeriode;
  final bool sibuk;

  /// Null = tombol Terima mati (misalnya anggotanya sudah dihapus).
  final VoidCallback? onTerima;
  final VoidCallback onTolak;
  final int? warna;
  final String? avatar;
  final String? catatanBawah;

  void _lihatBukti(BuildContext context) => showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: InteractiveViewer(child: Image.memory(base64Decode(p.bukti))),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return KartuTebal(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AvatarAnggota(nama: nama, warna: Color(warna ?? 0xFFDDDDDD), avatar: avatar, ukuran: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nama, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(
                      'Iuran $labelPeriode · dikirim ${tanggalPendek(p.dibuat.toLocal())}',
                      style: TextStyle(color: context.gaya.redup, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Text(rupiah(p.nominal), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ],
          ),
          if (p.catatan.isNotEmpty) ...[const SizedBox(height: 8), Text('“${p.catatan}”')],
          if (p.bukti.isNotEmpty) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => _lihatBukti(context),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(base64Decode(p.bukti), height: 160, fit: BoxFit.cover),
              ),
            ),
          ],
          if (catatanBawah != null) ...[
            const SizedBox(height: 8),
            Text(catatanBawah!, style: TextStyle(color: context.gaya.redup)),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: sibuk ? null : onTolak, child: const Text('Tolak'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(onPressed: sibuk ? null : onTerima, child: Text(sibuk ? '...' : 'Terima')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Dialog alasan menolak. Null kalau batal.
Future<String?> tanyaAlasanTolak(BuildContext context, String nama) async {
  final alasan = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Tolak pembayaran $nama?'),
      content: TextField(
        controller: alasan,
        maxLength: 100,
        decoration: const InputDecoration(labelText: 'Alasan (opsional)', hintText: 'misal: transfer belum masuk'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Tolak')),
      ],
    ),
  );
  final teks = alasan.text;
  alasan.dispose();
  return ok == true ? teks : null;
}
