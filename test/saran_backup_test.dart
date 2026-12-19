import 'package:flutter_test/flutter_test.dart';
import 'package:kasin/features/cadangan/domain/saran_backup.dart';

void main() {
  final kini = DateTime(2026, 12, 20);
  SaranBackup? saran({bool online = false, bool kode = false, int n = 10, DateTime? terakhir, DateTime? tunda}) =>
      saranBackup(online: online, kodeDisimpan: kode, jumlahTransaksi: n, sekarang: kini, backupTerakhir: terakhir, tundaSampai: tunda);

  test('grup baru belum diingatkan', () => expect(saran(n: 2), isNull));
  test('belum pernah backup file', () => expect(saran(), SaranBackup.backupFile));
  test('backup file masih baru', () => expect(saran(terakhir: kini.subtract(const Duration(days: 3))), isNull));
  test('backup file sudah lama', () => expect(saran(terakhir: kini.subtract(const Duration(days: 20))), SaranBackup.backupFile));
  test('grup online tapi kode pemulihan belum disimpan', () => expect(saran(online: true), SaranBackup.simpanKode));
  test('grup online dan kode sudah disimpan', () => expect(saran(online: true, kode: true), isNull));
  test('ditunda', () => expect(saran(tunda: kini.add(const Duration(days: 1))), isNull));
}
