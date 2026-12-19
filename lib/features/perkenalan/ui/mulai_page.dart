// Layar pertama untuk pengguna baru: isi info grup dan daftar anggota.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/chip_status.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../../anggota/data/anggota_repository.dart';
import '../../cadangan/ui/pulihkan_online.dart';
import '../../arisan/data/arisan_repository.dart';
import '../../arisan/domain/arisan.dart';
import '../../arisan/domain/jadwal.dart';
import '../../gabung/ui/gabung_page.dart';
import '../../grup/ui/pilih_grup.dart';
import '../../iuran/domain/periode.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../../pengaturan/ui/form_grup.dart';
import '../../transaksi/data/transaksi_repository.dart';
import 'cara_pakai_page.dart';

class MulaiPage extends ConsumerStatefulWidget {
  const MulaiPage({super.key});

  @override
  ConsumerState<MulaiPage> createState() => _MulaiPageState();
}

class _MulaiPageState extends ConsumerState<MulaiPage> {
  final _form = GlobalKey<FormState>();
  late final bool _arisan = ref.read(grupArisanProvider);
  late final _isian = IsianGrup(null, _arisan);
  final _nama = TextEditingController();
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    // Pertama kali buka aplikasi: tampilkan tutorial singkat dulu.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final sudah = await ref.read(pengaturanIndukProvider).baca(kunciTutorial);
      if (sudah == null && mounted) await bukaCaraPakai(context);
    });
  }

  @override
  void dispose() {
    _isian.dispose();
    _nama.dispose();
    super.dispose();
  }

  Future<void> _mulai() async {
    if (!_form.currentState!.validate() || _menyimpan) return;
    setState(() => _menyimpan = true);
    final grup = _isian.hasil();
    final sejak = kunciPeriode(ref.read(jamProvider)(), grup.periode);
    final repo = ref.read(anggotaRepositoryProvider);
    for (final n in _nama.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty)) {
      await repo.tambah(n.length > 40 ? n.substring(0, 40) : n, sejak: sejak);
    }
    // Info grup disimpan terakhir: begitu tersimpan, aplikasi pindah ke beranda.
    await ref.read(pengaturanRepositoryProvider).simpanGrup(grup);
  }

  Future<void> _contoh() async {
    setState(() => _menyimpan = true);
    final db = ref.read(dbAktifProvider);
    final kini = ref.read(jamProvider)();
    await (_arisan ? isiContohArisan(db, kini) : isiDataContoh(db, kini));
  }

  @override
  Widget build(BuildContext context) {
    final teks = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Image.asset('assets/ikon/logo.png', width: 40, height: 40, semanticLabel: 'Logo Kaskuy'),
                        const SizedBox(width: 8),
                        Flexible(
                          child: ChipStatus(
                            _arisan ? 'KASKUY · ARISAN' : 'KASKUY',
                            latar: _arisan ? warnaUngu : warnaLime,
                            warnaTeks: warnaHitam,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => bukaPilihGrup(context),
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Grup lain'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(_arisan ? 'Arisan tanpa ribet.' : 'Kas grup tanpa drama.', style: teks.displaySmall),
              const SizedBox(height: 6),
              Text(
                _arisan ? 'Catat setoran, kocok live bareng keluarga.' : 'Isi sebentar, langsung bisa nagih.',
                style: TextStyle(color: context.gaya.redup, fontSize: 16),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => bukaCaraPakai(context),
                  icon: const Icon(Icons.play_circle_outline),
                  label: const Text('Lihat cara pakai (1 menit)'),
                ),
              ),
              const SizedBox(height: 20),
              KartuTebal(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FormGrup(isian: _isian, arisan: _arisan),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nama,
                      minLines: 4,
                      maxLines: 8,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama anggota (satu per baris)',
                        hintText: 'Nadia\nRaka\nBima',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: warnaLime, foregroundColor: warnaHitam),
                      onPressed: _menyimpan ? null : _mulai,
                      child: const Text('Mulai pakai'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              KartuTebal(
                warna: warnaUngu,
                onTap: _menyimpan
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GabungPage())),
                child: const Row(
                  children: [
                    Icon(Icons.group_add_outlined, color: warnaHitam),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Aku anggota, mau gabung grup',
                            style: TextStyle(color: warnaHitam, fontWeight: FontWeight.w700),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Pakai link atau kode dari bendahara',
                            style: TextStyle(color: warnaHitam, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: warnaHitam),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton(onPressed: _menyimpan ? null : _contoh, child: const Text('Coba dulu pakai data contoh')),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: _menyimpan ? null : () => bukaPulihkanOnline(context, ref),
                icon: const Icon(Icons.phonelink_setup),
                label: const Text('Pindah HP? Pulihkan data'),
              ),
              const SizedBox(height: 10),
              Text(
                'Kalau kamu bendahara, isi form di atas. Data tersimpan di HP ini. Data contoh bisa dihapus kapan aja di menu Lainnya.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: context.gaya.redup),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mengisi grup contoh supaya aplikasi bisa langsung dicoba.
/// Empat minggu terakhir lunas semua, minggu ini baru 3 dari 6 yang bayar.
Future<void> isiDataContoh(AppDatabase db, DateTime sekarang) async {
  final anggotaRepo = AnggotaRepository(db);
  final transaksiRepo = TransaksiRepository(db);
  const jenis = JenisPeriode.mingguan;
  final kini = kunciPeriode(sekarang, jenis);
  final mulai = geserPeriode(kini, jenis, -3);
  final nama = ['Nadia', 'Raka', 'Bima', 'Salsa', 'Dimas', 'Kirana'];
  // Sebagian anggota sudah merakit avatar, sisanya masih huruf depan.
  const avatar = [
    'v1:1.6.5.0.6.1.0.0.0.2',
    'v1:2.1.0.1.1.0.1.2.1.1',
    null,
    'v1:0.4.4.3.2.4.3.1.5.0',
    'v1:3.5.6.4.0.2.0.0.2.1',
    null,
  ];
  final anggota = <AnggotaData>[];
  for (final (i, n) in nama.indexed) {
    final id = await anggotaRepo.tambah(n, sejak: mulai, avatar: avatar[i]);
    anggota.add(await (db.select(db.anggota)..where((a) => a.id.equals(id))).getSingle());
  }
  for (var w = 3; w >= 0; w--) {
    final k = geserPeriode(kini, jenis, -w);
    for (var i = 0; i < anggota.length; i++) {
      if (w == 0 && i > 2) continue;
      final hari = awalPeriode(k).add(Duration(days: i % 4));
      await transaksiRepo.bayarIuran(
        anggota: anggota[i],
        kunci: k,
        jenis: jenis,
        nominal: 20000,
        sekarang: hari.isAfter(sekarang) ? sekarang : hari,
      );
    }
  }
  await transaksiRepo.tambah(
    jenis: JenisTransaksi.pengeluaran,
    nominal: 35000,
    catatan: 'Beli spidol + penghapus',
    tanggal: sekarang,
  );
  await transaksiRepo.tambah(
    jenis: JenisTransaksi.pengeluaran,
    nominal: 90000,
    catatan: 'Fotokopi modul',
    tanggal: sekarang.subtract(const Duration(days: 5)),
  );
  // Dua anggota sudah dapat arisan di putaran pertama.
  final arisan = ArisanRepository(db);
  await arisan.simpanPemenang(
    anggotaId: anggota[1].id,
    putaran: 1,
    nominal: 120000,
    tanggal: awalPeriode(geserPeriode(kini, jenis, -2)),
  );
  await arisan.simpanPemenang(
    anggotaId: anggota[4].id,
    putaran: 1,
    nominal: 120000,
    tanggal: awalPeriode(geserPeriode(kini, jenis, -1)),
  );
  await PengaturanRepository(db).simpanGrup(
    const InfoGrup(
      nama: 'Kas XII IPA 2',
      iuran: 20000,
      periode: jenis,
      namaTarget: 'Study tour',
      target: 4000000,
      saldoAwal: 1800000,
    ),
  );
}

/// Contoh grup arisan keluarga: setoran bulanan, ada yang dobel dan patungan.
Future<void> isiContohArisan(AppDatabase db, DateTime sekarang) async {
  final anggotaRepo = AnggotaRepository(db);
  final transaksiRepo = TransaksiRepository(db);
  const jenis = JenisPeriode.bulanan;
  const setoran = 500000;
  final kini = kunciPeriode(sekarang, jenis);
  final mulai = geserPeriode(kini, jenis, -2);
  // (nama, bagian, avatar): Om Hadi dobel, Mbak Rina & Dodi patungan.
  const data = [
    ('Bu Sri', 2, 'v1:1.6.5.0.6.1.0.0.0.2'),
    ('Om Hadi', 4, 'v1:3.5.6.4.0.2.0.0.2.1'),
    ('Tante Lia', 2, 'v1:0.4.4.3.2.4.3.1.5.0'),
    ('Mas Bayu', 2, 'v1:2.1.0.1.1.0.1.2.1.1'),
    ('Mbak Rina', 1, null),
    ('Dodi', 1, null),
    ('Pakde Joko', 2, null),
  ];
  final anggota = <AnggotaData>[];
  for (final (n, bagian, avatar) in data) {
    final id = await anggotaRepo.tambah(n, sejak: mulai, avatar: avatar);
    await anggotaRepo.ubahBagian(id, bagian);
    anggota.add(await (db.select(db.anggota)..where((a) => a.id.equals(id))).getSingle());
  }
  for (var w = 2; w >= 0; w--) {
    final k = geserPeriode(kini, jenis, -w);
    for (final (i, a) in anggota.indexed) {
      if (w == 0 && (i == 3 || i == 6)) continue; // dua orang belum setor bulan ini
      final hari = awalPeriode(k).add(Duration(days: i % 5));
      await transaksiRepo.bayarIuran(
        anggota: a,
        kunci: k,
        jenis: jenis,
        nominal: iuranAnggota(setoran, a.bagian),
        sekarang: hari.isAfter(sekarang) ? sekarang : hari,
      );
    }
  }
  final nomor = jumlahNomor(anggota);
  final arisan = ArisanRepository(db);
  // Dua bulan lalu Bu Sri dapat, bulan lalu Om Hadi (nomor pertamanya).
  for (final (i, w) in [(0, 2), (1, 1)]) {
    final tanggal = awalPeriode(geserPeriode(kini, jenis, -w)).add(const Duration(days: 4));
    await arisan.simpanPemenang(anggotaId: anggota[i].id, putaran: 1, nominal: setoran * nomor, tanggal: tanggal);
    await transaksiRepo.tambah(
      jenis: JenisTransaksi.pengeluaran,
      nominal: setoran * nomor,
      catatan: 'Arisan putaran 1: ${anggota[i].nama}',
      tanggal: tanggal,
    );
  }
  await PengaturanRepository(db).simpan(kunciJadwalKocok, '5');
  await PengaturanRepository(db)
      .simpanGrup(const InfoGrup(nama: 'Arisan Keluarga Besar', iuran: setoran, periode: jenis));
}
