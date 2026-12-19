// "Pindah HP? Pulihkan data": tempel kode pemulihan, data grup ditarik dari backup online.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/online/firebase_rest.dart';
import '../../../core/providers.dart';
import '../../grup/ui/pilih_grup.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../data/cadangan_online.dart';

Future<void> bukaPulihkanOnline(BuildContext context, WidgetRef ref) async {
  final isian = TextEditingController();
  final teks = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Pulihkan dari backup online'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tempel kode pemulihan yang dulu kamu simpan (biasanya di chat WA ke diri sendiri). '
            'Data grup di HP ini akan diganti dengan data dari backup.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: isian,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Kode pemulihan', hintText: 'KASKUY-PULIH...'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(c, isian.text), child: const Text('Pulihkan')),
      ],
    ),
  );
  isian.dispose();
  if (teks == null || !context.mounted) return;
  final pesan = ScaffoldMessenger.of(context);
  void tampil(String t) => pesan
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  final isi = bacaKodePemulihan(teks);
  if (isi == null || (isi.slot != slotKas && isi.slot != slotArisan)) {
    tampil('Kode pemulihan tidak dikenali. Pastikan kodenya lengkap, mulai dari KASKUY-PULIH.');
    return;
  }
  tampil('Memulihkan data...');
  try {
    await denganSemuaGrup(ref, (grup) async {
      await pulihkanDariOnline(db: grup[isi.slot]!, klien: ref.read(httpClientProvider), refresh: isi.refresh, kode: isi.kode);
    });
    // Langsung buka grup yang dipulihkan.
    await ref.read(pengaturanIndukProvider).simpan(kunciSlotAktif, isi.slot);
    tampil('Data berhasil dipulihkan 🎉');
  } on GagalOnline catch (e) {
    tampil(e.pesan);
  } catch (e) {
    tampil('Gagal memulihkan: $e');
  }
}
