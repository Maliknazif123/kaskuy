// Kapan bendahara perlu diingatkan soal backup.

enum SaranBackup {
  /// Grup online sudah dibackup otomatis, tapi kode pemulihannya belum disimpan.
  simpanKode,

  /// Data cuma ada di HP ini dan sudah lama tidak dibackup ke file.
  backupFile,
}

const kunciBackupTerakhir = 'backup_terakhir';
const kunciBackupTunda = 'backup_tunda';

/// Jarak maksimal antar backup file sebelum diingatkan lagi.
const jedaBackupFile = Duration(days: 14);

SaranBackup? saranBackup({
  required bool online,
  required bool kodeDisimpan,
  required int jumlahTransaksi,
  required DateTime sekarang,
  DateTime? backupTerakhir,
  DateTime? tundaSampai,
}) {
  // Grup baru (belum banyak data) belum perlu diganggu.
  if (jumlahTransaksi < 3) return null;
  if (tundaSampai != null && sekarang.isBefore(tundaSampai)) return null;
  if (online) return kodeDisimpan ? null : SaranBackup.simpanKode;
  if (backupTerakhir == null || sekarang.difference(backupTerakhir) > jedaBackupFile) return SaranBackup.backupFile;
  return null;
}
