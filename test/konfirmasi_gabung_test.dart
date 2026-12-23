import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasin/core/database/app_database.dart';
import 'package:kasin/core/providers.dart';
import 'package:kasin/core/theme/app_theme.dart';
import 'package:kasin/features/anggota/data/anggota_repository.dart';
import 'package:kasin/features/grup_online/data/sinkron_grup.dart';
import 'package:kasin/features/grup_online/domain/pengajuan.dart';
import 'package:kasin/features/grup_online/ui/konfirmasi_page.dart';
import 'package:kasin/features/pengaturan/data/pengaturan_repository.dart';
import 'package:material_ui/material_ui.dart';

class _SinkronPalsu extends SinkronGrup {
  final diterima = <String>[];
  final ditolak = <String>[];

  @override
  StatusSinkron build() => const StatusSinkron(
    permintaan: [
      PermintaanGabung(akun: AkunAnggota(uid: 'u1', anggotaId: null, nama: 'Bima', avatar: 'v1:1')),
      PermintaanGabung(akun: AkunAnggota(uid: 'u2', anggotaId: null, nama: 'Orang Asing', avatar: null)),
    ],
  );

  @override
  Future<void> segarkan() async {}

  void _buang(PermintaanGabung p) =>
      state = state.salin(permintaan: [...state.permintaan]..removeWhere((x) => x.akun.uid == p.akun.uid));

  @override
  Future<void> terimaGabung(PermintaanGabung p) async {
    diterima.add(p.akun.uid);
    _buang(p);
  }

  @override
  Future<void> tolakGabung(PermintaanGabung p) async {
    ditolak.add(p.akun.uid);
    _buang(p);
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('bendahara menerima dan menolak yang minta gabung', (tester) async {
    final db = AppDatabase.untukTes(NativeDatabase.memory());
    final sinkron = _SinkronPalsu();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sinkronGrupProvider.overrideWith(() => sinkron),
          anggotaProvider.overrideWith((ref) => Stream.value(const [])),
          grupProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(theme: buatTema(Brightness.light), home: const KonfirmasiPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Minta gabung'), findsOneWidget);
    await tester.tap(find.text('Terima').first);
    await tester.pumpAndSettle();
    expect(sinkron.diterima, ['u1']);
    expect(find.text('Bima'), findsNothing);
    await tester.tap(find.text('Tolak'));
    await tester.pumpAndSettle();
    expect(sinkron.ditolak, ['u2']);
    expect(find.text('Minta gabung'), findsNothing);
  });
}
