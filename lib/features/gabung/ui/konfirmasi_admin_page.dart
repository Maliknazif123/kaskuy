// Konfirmasi bayar oleh admin kedua (dari HP anggota).
// Yang diterima di sini nanti dicatat otomatis oleh HP bendahara saat sinkron.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/kosong.dart';
import '../../grup_online/domain/pengajuan.dart';
import '../../grup_online/ui/kartu_pengajuan.dart';
import '../data/gabung_repository.dart';
import '../data/grup_saya.dart';

class KonfirmasiAdminPage extends ConsumerStatefulWidget {
  const KonfirmasiAdminPage({super.key, required this.data});
  final DataGrupSaya data;

  @override
  ConsumerState<KonfirmasiAdminPage> createState() => _KonfirmasiAdminPageState();
}

class _KonfirmasiAdminPageState extends ConsumerState<KonfirmasiAdminPage> {
  List<Pengajuan>? _daftar;
  String? _galat;
  final _proses = <String>{};

  String get _oleh => widget.data.saya?.nama ?? widget.data.akun?.nama ?? 'Admin kedua';

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    try {
      final hasil = await ref.read(gabungRepositoryProvider).pengajuanMenunggu(widget.data.kode);
      if (mounted) {
        setState(() {
          _daftar = hasil;
          _galat = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    }
  }

  Future<void> _aksi(Pengajuan p, Future<void> Function() kerja, String pesan) async {
    setState(() => _proses.add(p.id));
    try {
      await kerja();
      if (!mounted) return;
      setState(() => _daftar = [...?_daftar]..removeWhere((x) => x.id == p.id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _proses.remove(p.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.data.ringkasan;
    final repo = ref.read(gabungRepositoryProvider);
    String label(String kunci) {
      final i = r.kunciPeriode.indexOf(kunci);
      return i < 0 ? kunci : r.labelPeriode[i];
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Konfirmasi bayar')),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            Text(
              'Kamu admin kedua. Cek buktinya, lalu terima atau tolak. Yang kamu terima otomatis dicatat '
              'di HP bendahara saat aplikasinya dibuka. Bayaranmu sendiri dicek bendahara.',
              style: TextStyle(color: context.gaya.redup, height: 1.4),
            ),
            const SizedBox(height: 14),
            if (_galat != null)
              Text(_galat!, style: TextStyle(color: Theme.of(context).colorScheme.error))
            else if (_daftar == null)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (_daftar!.isEmpty)
              const Kosong(ikon: Icons.task_alt, pesan: 'Semua sudah dicek. Tarik ke bawah untuk cek lagi.'),
            for (final p in _daftar ?? const <Pengajuan>[])
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Builder(
                  builder: (context) {
                    final a = r.cariAnggota(p.anggotaId);
                    final nama = a?.nama ?? 'Anggota';
                    return KartuPengajuan(
                      p: p,
                      nama: nama,
                      warna: a?.warna,
                      avatar: a?.avatar,
                      labelPeriode: label(p.periode),
                      sibuk: _proses.contains(p.id),
                      onTolak: () async {
                        final alasan = await tanyaAlasanTolak(context, nama);
                        if (alasan == null) return;
                        await _aksi(
                          p,
                          () => repo.tolakSebagaiAdmin(widget.data.kode, p.id, alasan: alasan, oleh: _oleh),
                          'Pembayaran $nama ditolak',
                        );
                      },
                      onTerima: () => _aksi(
                        p,
                        () => repo.setujuiSebagaiAdmin(widget.data.kode, p.id, oleh: _oleh),
                        'Pembayaran $nama diterima ✓',
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
