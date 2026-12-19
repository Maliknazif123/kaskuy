// Grup online (bendahara): aktifkan, kirim undangan ke WA, lihat siapa yang sudah gabung.

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/bagikan.dart';
import '../../../core/database/app_database.dart';
import '../../../core/format/tanggal.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/avatar_anggota.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../../../core/online/firebase_rest.dart';
import '../../../core/providers.dart';
import '../../anggota/data/anggota_repository.dart';
import '../../cadangan/data/cadangan_online.dart';
import '../../pengaturan/data/pengaturan_repository.dart';
import '../data/grup_online_repository.dart';
import '../data/sinkron_grup.dart';
import '../domain/ringkasan_online.dart';
import 'cara_bayar_page.dart';
import 'konfirmasi_page.dart';

class GrupOnlinePage extends ConsumerStatefulWidget {
  const GrupOnlinePage({super.key});

  @override
  ConsumerState<GrupOnlinePage> createState() => _GrupOnlinePageState();
}

class _GrupOnlinePageState extends ConsumerState<GrupOnlinePage> {
  bool _sibuk = false;

  void _pesan(String teks) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks)));
  }

  Future<void> _jalankan(Future<void> Function() kerja, String berhasil) async {
    setState(() => _sibuk = true);
    try {
      await kerja();
      if (mounted) _pesan(berhasil);
    } catch (e) {
      if (mounted) _pesan('$e');
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _matikan() async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Matikan grup online?'),
        content: const Text(
          'Data di server dihapus, link lama tidak bisa dibuka, dan anggota keluar dari grup online. '
          'Data kas di HP ini tetap aman.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Matikan')),
        ],
      ),
    );
    if (yakin == true) await _jalankan(() => ref.read(sinkronGrupProvider.notifier).matikan(), 'Grup online dimatikan');
  }

  Future<void> _pilihAdmin2(List<AnggotaData> gabung) async {
    final pilih = await showModalBottomSheet<AnggotaData?>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text('Pilih admin kedua', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Misalnya sekretaris. Dia bisa lihat bukti bayar lalu terima atau tolak dari HP-nya.'),
            ),
            if (gabung.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Belum ada anggota yang gabung. Kirim undangan dulu.'),
              ),
            for (final a in gabung)
              ListTile(
                leading: AvatarAnggota(nama: a.nama, warna: Color(a.warna), avatar: a.avatar),
                title: Text(a.nama),
                onTap: () => Navigator.pop(c, a),
              ),
          ],
        ),
      ),
    );
    if (pilih == null) return;
    await _jalankan(
      () => ref.read(grupOnlineRepositoryProvider).aturAdmin2(pilih.akun, nama: pilih.nama),
      '${pilih.nama} sekarang admin kedua',
    );
  }

  Future<void> _simpanKodePemulihan(String namaGrup) async {
    final repo = ref.read(pengaturanRepositoryProvider);
    try {
      // Pastikan backup online sudah ada sebelum kodenya disimpan.
      await ref.read(sinkronGrupProvider.notifier).cadanganSekarang();
      final kodePulih = await buatKodePemulihan(
        ref.read(firebaseRestProvider),
        repo,
        ref.read(slotAktifProvider).value ?? slotKas,
      );
      if (kodePulih == null || !mounted) return;
      await bagikan(context, teks: pesanPemulihan(namaGrup, kodePulih));
      await repo.simpan(kunciPemulihanDisimpan, '1');
    } catch (e) {
      if (mounted) _pesan('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final kode = ref.watch(kodeGrupProvider).value;
    final terakhir = DateTime.tryParse(ref.watch(terakhirUnggahProvider).value ?? '');
    final grup = ref.watch(grupProvider).value;
    final anggota = ref.watch(anggotaProvider).value ?? const [];
    final sinkron = ref.watch(sinkronGrupProvider);
    final teks = Theme.of(context).textTheme;
    final gabung = anggota.where((a) => a.akun != null).toList();
    final admin2 = ref.watch(admin2Provider).value;
    final cadangan = ref.watch(cadanganOnlineTerakhirProvider).value;
    final pemulihanDisimpan = ref.watch(pemulihanDisimpanProvider).value ?? false;
    final adaCaraBayar = (ref.watch(caraBayarProvider).value ?? '').isNotEmpty || (ref.watch(qrisProvider).value ?? '').isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Grup online')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(sinkronGrupProvider.notifier).segarkan(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (kode == null)
              KartuTebal(
                warna: warnaLangit,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Biar anggota ikut pakai Kaskuy',
                      style: teks.titleLarge?.copyWith(color: warnaHitam, fontFamily: fontJudul, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '• Kirim link undangan ke grup WA, anggota gabung sendiri dari HP-nya.\n'
                      '• Anggota bisa lihat siapa yang sudah bayar dan uang kas dipakai buat apa.\n'
                      '• Anggota tekan "Aku sudah bayar" + foto bukti, kamu tinggal konfirmasi.',
                      style: TextStyle(color: warnaHitam, height: 1.5),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: warnaHitam,
                          foregroundColor: Colors.white,
                          textStyle: const TextStyle(fontFamily: fontTeks, fontWeight: FontWeight.w700),
                        ),
                        onPressed: _sibuk || grup == null
                            ? null
                            : () => _jalankan(() => ref.read(sinkronGrupProvider.notifier).unggah(buatBaru: true), 'Grup online aktif!'),
                        icon: const Icon(Icons.wifi_tethering),
                        label: Text(_sibuk ? 'Menyiapkan...' : 'Aktifkan grup online'),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              KartuTebal(
                warna: warnaLime,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Kode grup', style: TextStyle(color: warnaHitam)),
                    SelectableText(
                      kode,
                      style: teks.headlineMedium?.copyWith(color: warnaHitam, fontFamily: fontJudul, fontWeight: FontWeight.w700, letterSpacing: 1),
                    ),
                    const SizedBox(height: 4),
                    Text(linkLaporan(kode), style: const TextStyle(color: warnaHitam, fontSize: 13)),
                    if (terakhir != null)
                      Text(
                        'Sinkron terakhir ${tanggalPendek(terakhir)}, ${terakhir.hour.toString().padLeft(2, '0')}.${terakhir.minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(color: warnaHitam, fontSize: 13),
                      ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: warnaHitam,
                          foregroundColor: Colors.white,
                          textStyle: const TextStyle(fontFamily: fontTeks, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () => bagikan(context, teks: pesanUndangan(grup?.nama ?? '', kode)),
                        icon: const Icon(Icons.send),
                        label: const Text('Kirim undangan ke WhatsApp'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(foregroundColor: warnaHitam, side: const BorderSide(color: warnaHitam, width: 2)),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: linkLaporan(kode)));
                              if (mounted) _pesan('Link disalin');
                            },
                            child: const Text('Salin link'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(foregroundColor: warnaHitam, side: const BorderSide(color: warnaHitam, width: 2)),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: kode));
                              if (mounted) _pesan('Kode disalin');
                            },
                            child: const Text('Salin kode'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              KartuTebal(
                padding: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: Badge(
                    isLabelVisible: sinkron.menunggu.isNotEmpty,
                    label: Text('${sinkron.menunggu.length}'),
                    child: const Icon(Icons.fact_check_outlined),
                  ),
                  title: const Text('Konfirmasi pembayaran', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(sinkron.menunggu.isEmpty ? 'Belum ada yang menunggu' : '${sinkron.menunggu.length} menunggu dicek'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const KonfirmasiPage())),
                ),
              ),
              const SizedBox(height: 16),
              KartuTebal(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      leading: const Icon(Icons.qr_code_2),
                      title: const Text('Cara bayar (QRIS & rekening)', style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(adaCaraBayar ? 'Sudah diisi, muncul di HP anggota' : 'Biar anggota bisa langsung bayar'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CaraBayarPage())),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      leading: const Icon(Icons.admin_panel_settings_outlined),
                      title: const Text('Admin kedua', style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(admin2 == null ? 'Belum ada. Bisa bantu konfirmasi bayar' : '$admin2 bisa bantu konfirmasi bayar'),
                      trailing: admin2 == null
                          ? const Icon(Icons.chevron_right)
                          : IconButton(
                              tooltip: 'Hapus admin kedua',
                              icon: const Icon(Icons.close),
                              onPressed: _sibuk
                                  ? null
                                  : () => _jalankan(() => ref.read(grupOnlineRepositoryProvider).aturAdmin2(null), 'Admin kedua dihapus'),
                            ),
                      onTap: _sibuk ? null : () => _pilihAdmin2(gabung),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              KartuTebal(
                warna: pemulihanDisimpan ? null : warnaKuning,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.cloud_done_outlined, color: pemulihanDisimpan ? null : warnaHitam),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Backup online',
                            style: teks.titleMedium?.copyWith(color: pemulihanDisimpan ? null : warnaHitam, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      cadangan == null
                          ? 'Data grup ini otomatis dibackup ke server setelah ada perubahan.'
                          : 'Otomatis tersimpan. Terakhir ${tanggalPendek(cadangan)}, ${cadangan.hour.toString().padLeft(2, '0')}.${cadangan.minute.toString().padLeft(2, '0')}.',
                      style: TextStyle(color: pemulihanDisimpan ? context.gaya.redup : warnaHitam, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pemulihanDisimpan
                          ? 'Kode pemulihan sudah kamu simpan. Kalau HP hilang, data bisa dipulihkan di HP baru.'
                          : 'Simpan kode pemulihan (misalnya kirim ke WA-mu sendiri) supaya data bisa balik kalau HP hilang.',
                      style: TextStyle(color: pemulihanDisimpan ? context.gaya.redup : warnaHitam, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: pemulihanDisimpan
                          ? null
                          : OutlinedButton.styleFrom(foregroundColor: warnaHitam, side: const BorderSide(color: warnaHitam, width: 2)),
                      onPressed: () => _simpanKodePemulihan(grup?.nama ?? ''),
                      icon: const Icon(Icons.key_outlined),
                      label: Text(pemulihanDisimpan ? 'Kirim ulang kode pemulihan' : 'Simpan kode pemulihan'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: Text('Sudah gabung (${gabung.length}/${anggota.length})', style: teks.titleLarge)),
                  if (sinkron.sibuk) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ],
              ),
              const SizedBox(height: 8),
              if (gabung.isEmpty)
                Text('Belum ada. Kirim undangannya dulu, lalu tarik layar ke bawah untuk cek.', style: TextStyle(color: context.gaya.redup))
              else
                KartuTebal(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final a in gabung)
                        ListTile(
                          leading: AvatarAnggota(nama: a.nama, warna: Color(a.warna), avatar: a.avatar),
                          title: Text(a.nama),
                          trailing: IconButton(
                            tooltip: 'Keluarkan dari grup online',
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: () => _jalankan(
                              () => ref.read(grupOnlineRepositoryProvider).putuskan(a),
                              '${a.nama} dikeluarkan dari grup online',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (sinkron.galat != null) ...[
                const SizedBox(height: 10),
                Text(sinkron.galat!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 20),
              Text(
                'Data di HP ini otomatis dikirim ulang setiap ada perubahan. Yang terlihat anggota: nama grup, nama & '
                'avatar anggota, status iuran 4 periode terakhir, saldo, dan 20 transaksi terbaru.',
                style: TextStyle(color: context.gaya.redup, height: 1.4, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _sibuk ? null : _matikan,
                icon: const Icon(Icons.link_off),
                label: const Text('Matikan grup online'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
