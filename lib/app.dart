// Kerangka aplikasi: tema, bahasa, dan menu bawah.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers.dart';
import 'core/theme/app_theme.dart';
import 'features/arisan/ui/arisan_page.dart';
import 'features/grup/ui/pilih_grup.dart';
import 'core/tautan.dart';
import 'features/anggota/ui/anggota_page.dart';
import 'features/gabung/data/gabung_repository.dart';
import 'features/gabung/ui/kerangka_anggota.dart';
import 'features/grup_online/data/sinkron_grup.dart';
import 'features/beranda/ui/beranda_page.dart';
import 'features/pengaturan/data/pengaturan_repository.dart';
import 'features/pengaturan/ui/pengaturan_page.dart';
import 'features/perkenalan/ui/mulai_page.dart';
import 'features/rekap/ui/rekap_page.dart';
import 'features/transaksi/ui/form_transaksi_sheet.dart';
import 'features/pengingat/data/pengingat_grup.dart';

class KasinApp extends ConsumerWidget {
  const KasinApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(modeTemaProvider).value ?? ThemeMode.system;
    return MaterialApp(
      title: 'Kaskuy',
      debugShowCheckedModeBanner: false,
      theme: buatTema(Brightness.light),
      darkTheme: buatTema(Brightness.dark),
      themeMode: mode,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Kamera/poni di samping (layar miring di tablet) tidak boleh menutupi isi.
      builder: (context, child) => ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: SafeArea(
          top: false,
          bottom: false,
          child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.5, child: _BingkaiWeb(child: child!)),
        ),
      ),
      home: Penaut(
        child: switch ((ref.watch(peranProvider), ref.watch(grupProvider))) {
          _ when ref.watch(slotAktifProvider).isLoading => const Scaffold(),
          (AsyncData(value: 'anggota'), _) => KerangkaAnggota(key: ValueKey(ref.watch(slotAktifProvider).value)),
          (AsyncLoading(), _) => const Scaffold(),
          (_, AsyncData(value: != null)) => Kerangka(key: ValueKey(ref.watch(slotAktifProvider).value)),
          (_, AsyncData()) => const MulaiPage(),
          (_, AsyncError()) => const MulaiPage(),
          _ => const Scaffold(), // masih memuat (sekejap)
        },
      ),
    );
  }
}

/// Layar utama dengan menu bawah (Beranda, Anggota, Rekap, Lainnya).
class Kerangka extends ConsumerStatefulWidget {
  const Kerangka({super.key});

  @override
  ConsumerState<Kerangka> createState() => _KerangkaState();
}

class _KerangkaState extends ConsumerState<Kerangka> {
  int _halaman = 0;
  late final AppLifecycleListener _siklus;

  @override
  void initState() {
    super.initState();
    // Grup online: tarik anggota baru & pengajuan bayar saat dibuka dan saat kembali ke aplikasi.
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(sinkronGrupProvider.notifier).segarkan());
    _siklus = AppLifecycleListener(onResume: () => ref.read(sinkronGrupProvider.notifier).segarkan());
  }

  @override
  void dispose() {
    _siklus.dispose();
    super.dispose();
  }

  void _ke(int i) => setState(() => _halaman = i);

  @override
  Widget build(BuildContext context) {
    ref.watch(sinkronGrupProvider); // menyalakan sinkron otomatis
    ref.watch(pengingatBendaharaProvider); // notifikasi pengingat tagih
    // Grup arisan punya tab Arisan sendiri.
    final arisan = ref.watch(grupArisanProvider);
    final halaman = [
      BerandaPage(keAnggota: () => _ke(1), keRekap: () => _ke(arisan ? 3 : 2)),
      const AnggotaPage(),
      if (arisan) const ArisanPage(),
      const RekapPage(),
      const PengaturanPage(),
    ];
    return Scaffold(
      body: IndexedStack(index: _halaman, children: halaman),
      floatingActionButton: _halaman == 0
          ? FloatingActionButton(
              tooltip: 'Catat transaksi',
              onPressed: () => bukaFormTransaksi(context),
              child: const Icon(Icons.add, size: 28),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _halaman,
        onDestinationSelected: _ke,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Beranda'),
          const NavigationDestination(icon: Icon(Icons.group_outlined), selectedIcon: Icon(Icons.group), label: 'Anggota'),
          if (arisan)
            const NavigationDestination(icon: Icon(Icons.casino_outlined), selectedIcon: Icon(Icons.casino), label: 'Arisan'),
          const NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Rekap',
          ),
          const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'Lainnya'),
        ],
      ),
    );
  }
}

/// Versi browser di laptop: tampil selebar HP di tengah layar, bukan melebar penuh.
class _BingkaiWeb extends StatelessWidget {
  const _BingkaiWeb({required this.child});
  final Widget child;
  static const _lebar = 460.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (!kIsWeb || mq.size.width <= _lebar + 80) return child;
    return ColoredBox(
      color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF000000) : const Color(0xFFE4E1D6),
      child: Center(
        child: Container(
          width: _lebar,
          decoration: BoxDecoration(
            border: Border.symmetric(vertical: BorderSide(color: Theme.of(context).colorScheme.outline, width: 2)),
          ),
          child: ClipRect(
            child: MediaQuery(data: mq.copyWith(size: Size(_lebar, mq.size.height)), child: child),
          ),
        ),
      ),
    );
  }
}
