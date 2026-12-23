// Gabung grup: tempel link/kode dari bendahara, pilih namamu, rakit avatar.

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/avatar_anggota.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../../avatar/ui/editor_avatar_page.dart';
import '../../grup_online/domain/ringkasan_online.dart';
import '../data/gabung_repository.dart';
import '../data/grup_saya.dart';
import '../domain/ringkasan_grup.dart';

class GabungPage extends ConsumerStatefulWidget {
  const GabungPage({super.key, this.kodeAwal});
  final String? kodeAwal;

  @override
  ConsumerState<GabungPage> createState() => _GabungPageState();
}

class _GabungPageState extends ConsumerState<GabungPage> {
  late final _isian = TextEditingController(text: widget.kodeAwal ?? '');
  final _namaBaru = TextEditingController();
  String? _kode;
  RingkasanGrup? _grup;
  int? _pilih; // id anggota yang dipilih, -1 = nama baru
  bool _sibuk = false;
  String? _galat;

  @override
  void initState() {
    super.initState();
    if (widget.kodeAwal != null) WidgetsBinding.instance.addPostFrameCallback((_) => _cari());
  }

  @override
  void dispose() {
    _isian.dispose();
    _namaBaru.dispose();
    super.dispose();
  }

  Future<void> _tempel() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      _isian.text = data!.text!;
      await _cari();
    }
  }

  Future<void> _cari() async {
    final kode = bacaKodeGrup(_isian.text);
    if (kode == null) {
      setState(() => _galat = 'Tempel link dari bendahara atau ketik kodenya (12 huruf/angka).');
      return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final grup = await ref.read(gabungRepositoryProvider).ambilGrup(kode);
      setState(() {
        _kode = kode;
        _grup = grup;
        _pilih = null;
      });
    } catch (e) {
      setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _lanjut() async {
    final grup = _grup!;
    final baru = _pilih == -1;
    final nama = baru ? _namaBaru.text.trim() : grup.cariAnggota(_pilih)!.nama;
    if (nama.isEmpty) {
      setState(() => _galat = 'Tulis dulu namamu.');
      return;
    }
    final avatarLama = baru ? null : grup.cariAnggota(_pilih)!.avatar;
    final avatar = await bukaEditorAvatar(context, awal: avatarLama, judul: 'Avatar $nama');
    if (avatar == null || !mounted) return;
    setState(() => _sibuk = true);
    try {
      await ref
          .read(gabungRepositoryProvider)
          .gabung(_kode!, anggotaId: baru ? null : _pilih, nama: nama, avatar: avatar, sekarang: ref.read(jamProvider)());
      ref.invalidate(grupSayaProvider);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => _galat = '$e');
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final grup = _grup;
    final teks = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Gabung grup')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (grup == null) ...[
            Text('Minta link atau kode grup ke bendahara, biasanya dikirim lewat WhatsApp.', style: teks.bodyLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _isian,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Link atau kode grup',
                hintText: 'contoh: ab12cd34ef56',
                suffixIcon: IconButton(tooltip: 'Tempel', icon: const Icon(Icons.content_paste), onPressed: _tempel),
              ),
              onSubmitted: (_) => _cari(),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _sibuk ? null : _cari, child: Text(_sibuk ? 'Mencari...' : 'Cari grup')),
          ] else ...[
            KartuTebal(
              warna: warnaLime,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Grup ditemukan', style: TextStyle(color: warnaHitam)),
                  Text(
                    grup.grup,
                    style: teks.headlineSmall?.copyWith(color: warnaHitam, fontFamily: fontJudul, fontWeight: FontWeight.w700),
                  ),
                  Text('${grup.anggota.length} anggota', style: const TextStyle(color: warnaHitam)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('Kamu yang mana?', style: teks.titleLarge),
            const SizedBox(height: 8),
            RadioGroup<int>(
              groupValue: _pilih,
              onChanged: (v) => setState(() => _pilih = v),
              child: Column(
                children: [
                  for (final a in grup.anggota)
                    RadioListTile<int>(
                      value: a.id,
                      enabled: !a.gabung,
                      contentPadding: EdgeInsets.zero,
                      secondary: AvatarAnggota(nama: a.nama, warna: Color(a.warna), avatar: a.avatar),
                      title: Text(a.nama),
                      subtitle: a.gabung ? const Text('Sudah gabung') : null,
                    ),
                  const RadioListTile<int>(
                    value: -1,
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(Icons.person_add_alt),
                    title: Text('Namaku belum ada'),
                    subtitle: Text('Daftar sendiri, nanti disetujui bendahara'),
                  ),
                ],
              ),
            ),
            if (_pilih == -1)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: TextField(
                  controller: _namaBaru,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nama kamu'),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _pilih == null || _sibuk ? null : _lanjut,
              child: Text(_sibuk ? 'Menyimpan...' : 'Lanjut, rakit avatar'),
            ),
            TextButton(
              onPressed: _sibuk ? null : () => setState(() => _grup = null),
              child: const Text('Bukan grup ini'),
            ),
          ],
          if (_galat != null) ...[
            const SizedBox(height: 12),
            Text(_galat!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
    );
  }
}
