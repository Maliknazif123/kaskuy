import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasin/features/iuran/domain/periode.dart';
import 'package:kasin/features/pengingat/domain/rencana_pengingat.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('jam 19.00 berikutnya, minimal 2 jam lagi', () {
    expect(sorePertama(DateTime(2026, 12, 16, 10)), DateTime(2026, 12, 16, 19));
    expect(sorePertama(DateTime(2026, 12, 16, 18)), DateTime(2026, 12, 17, 19));
  });

  test('bendahara: tagih yang belum bayar, periode baru, dan jadwal kocok', () {
    final r = rencanaBendahara(
      grup: 'Kas A',
      jenis: JenisPeriode.mingguan,
      belumBayar: 3,
      sekarang: DateTime(2026, 12, 16, 10), // Rabu
      tanggalKocok: 5,
    );
    expect(r.map((x) => x.id), [0, 1, 2]);
    expect(r[0].waktu, DateTime(2026, 12, 16, 19));
    expect(r[0].judul, '3 orang belum bayar kas');
    expect(r[1].waktu, DateTime(2026, 12, 21, 19)); // Senin depan
    expect(r[2].waktu, DateTime(2027, 1, 5, 8));
  });

  test('bendahara: semua lunas, cukup pengingat periode baru', () {
    final r = rencanaBendahara(grup: 'Kas A', jenis: JenisPeriode.bulanan, belumBayar: 0, sekarang: DateTime(2026, 12, 16));
    expect(r.single.waktu, DateTime(2027, 1, 1, 19));
  });

  test('bendahara: hari terakhir periode lewat jam 17, tidak menagih besok (sudah periode baru)', () {
    final r = rencanaBendahara(grup: 'Kas A', jenis: JenisPeriode.mingguan, belumBayar: 2, sekarang: DateTime(2026, 12, 20, 18));
    expect(r.map((x) => x.id), [1]);
  });

  test('anggota: belum bayar diingatkan, sudah bayar tidak', () {
    final belum = rencanaAnggota(
      grup: 'Kas A',
      satuan: 'minggu',
      iuran: 20000,
      sudahBayar: false,
      sekarang: DateTime(2026, 12, 16, 10),
      awalPeriodeBerikut: DateTime(2026, 12, 21),
    );
    expect(belum.map((x) => x.id), [0, 1]);
    expect(belum.first.isi, contains('Rp20.000'));
    final sudah = rencanaAnggota(
      grup: 'Kas A',
      satuan: 'minggu',
      iuran: 20000,
      sudahBayar: true,
      sekarang: DateTime(2026, 12, 16, 10),
      awalPeriodeBerikut: DateTime(2026, 12, 21),
    );
    expect(sudah.single.id, 1);
  });
}
