// Menu Lainnya: tampilan terang/gelap, info grup, dan hapus data.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../perkenalan/ui/cara_pakai_page.dart';
import '../../paket/ui/paket_page.dart';
import '../../pengingat/data/pengingat_grup.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../grup/ui/pilih_grup.dart';
import '../../../core/widgets/kartu_tebal.dart';
import '../../arisan/ui/arisan_page.dart';
import '../../grup_online/ui/grup_online_page.dart';
import '../../cadangan/ui/menu_data.dart';
import '../data/pengaturan_repository.dart';
import 'form_grup.dart';

class PengaturanPage extends ConsumerWidget {
  const PengaturanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(modeTemaProvider).value ?? ThemeMode.system;
    final grup = ref.watch(grupProvider).value;
    final teks = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Lainnya')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          KartuTebal(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Tampilan', style: teks.titleLarge),
                const SizedBox(height: 12),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('Otomatis')),
                    ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
                  ],
                  selected: {mode},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) =>
                      ref.read(pengaturanIndukProvider).simpan(PengaturanRepository.kunciTema, s.first.name),
                ),
                const SizedBox(height: 8),
                Text('Otomatis ikut pengaturan HP kamu.', style: TextStyle(fontSize: 13, color: context.gaya.redup)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          KartuTebal(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SwitchListTile(
              secondary: const Icon(Icons.notifications_active_outlined),
              title: const Text('Pengingat tagih', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Notifikasi jam 7 malam kalau ada yang belum bayar'),
              value: ref.watch(pengingatAktifProvider).value ?? true,
              onChanged: (v) => ref.read(pengaturanRepositoryProvider).simpan(kunciPengingat, v ? '1' : '0'),
            ),
          ),
          const SizedBox(height: 16),
          KartuTebal(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: const Icon(Icons.casino_outlined),
              title: const Text('Arisan', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Kocok pemenang dan lihat giliran'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ArisanPage())),
            ),
          ),
          const SizedBox(height: 16),
          KartuTebal(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: const Icon(Icons.public),
              title: const Text('Grup online & undangan', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Anggota gabung, cek status, konfirmasi bayar'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GrupOnlinePage())),
            ),
          ),
          const SizedBox(height: 16),
          KartuTebal(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('Cara pakai', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Tutorial singkat untuk bendahara dan anggota'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => bukaCaraPakai(context),
            ),
          ),
          const SizedBox(height: 16),
          KartuTebal(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: const Icon(Icons.workspace_premium_outlined),
              title: const Text('Paket Kaskuy', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Sekarang gratis · Premium & Organisasi segera hadir'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaketPage())),
            ),
          ),
          const SizedBox(height: 16),
          const MenuData(),
          const SizedBox(height: 16),
          if (grup != null)
            KartuTebal(
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: const Icon(Icons.groups_outlined),
                title: const Text('Info grup', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${grup.nama} · iuran ${grup.periode.label.toLowerCase()}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => UbahGrupPage(awal: grup))),
              ),
            ),
          const SizedBox(height: 16),
          KartuTebal(
            bayangan: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Hapus semua data', style: teks.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Anggota, transaksi, dan pengaturan akan hilang dan tidak bisa dikembalikan.',
                  style: TextStyle(fontSize: 13, color: context.gaya.redup),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: context.warnaKeluar),
                  onPressed: () async {
                    final yakin = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Hapus semua data?'),
                        content: const Text('Semua anggota dan catatan kas akan hilang dari HP ini.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
                          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Hapus')),
                        ],
                      ),
                    );
                    if (yakin == true) await ref.read(dbAktifProvider).hapusSemua();
                  },
                  child: const Text('Hapus semua data'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Data tersimpan di HP ini, tanpa login. Grup online hanya mengirim ringkasan untuk anggota. Rajin-rajin buat backup ya.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.gaya.redup),
          ),
        ],
      ),
    );
  }
}

class UbahGrupPage extends ConsumerStatefulWidget {
  const UbahGrupPage({super.key, required this.awal});

  final InfoGrup awal;

  @override
  ConsumerState<UbahGrupPage> createState() => _UbahGrupPageState();
}

class _UbahGrupPageState extends ConsumerState<UbahGrupPage> {
  final _form = GlobalKey<FormState>();
  late final _isian = IsianGrup(widget.awal, ref.read(grupArisanProvider));

  @override
  void dispose() {
    _isian.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Info grup')),
      body: Form(
        key: _form,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
          children: [
            FormGrup(isian: _isian, arisan: ref.read(grupArisanProvider)),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () async {
                if (!_form.currentState!.validate()) return;
                await ref.read(pengaturanRepositoryProvider).simpanGrup(_isian.hasil());
                if (!context.mounted) return;
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tersimpan')));
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }
}
