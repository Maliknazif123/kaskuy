// Notifikasi pengingat terjadwal di HP (Android). Tanpa server, jadi gratis.
// Di browser dan di tes, semua panggilan diam-diam dilewati.

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/rencana_pengingat.dart';

class Notifikasi {
  /// [aktif] false dipakai di tes (tidak ada plugin notifikasi).
  Notifikasi({this.aktif = true});
  final bool aktif;
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<bool>? _siap;

  static const _detail = NotificationDetails(
    android: AndroidNotificationDetails(
      'pengingat',
      'Pengingat kas',
      channelDescription: 'Pengingat bayar dan tagih iuran kas',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  bool get _didukung => aktif && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> _mulai() => _siap ??= () async {
    if (!_didukung) return false;
    try {
      tzdata.initializeTimeZones();
      // Zona waktu dari selisih jam HP: WIB (+7), WITA (+8), WIT (+9), dll.
      final jam = DateTime.now().timeZoneOffset.inHours;
      tz.setLocalLocation(tz.getLocation(jam == 0 ? 'Etc/UTC' : 'Etc/GMT${jam > 0 ? '-' : '+'}${jam.abs()}'));
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      return true;
    } catch (_) {
      return false;
    }
  }();

  /// Minta izin notifikasi (Android 13+). True kalau diizinkan.
  Future<bool> mintaIzin() async {
    if (!await _mulai()) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Ganti semua pengingat milik satu grup ([dasar] = nomor awal id grup itu).
  Future<void> jadwalkan(int dasar, List<RencanaPengingat> rencana) async {
    if (!await _mulai()) return;
    try {
      for (var i = 0; i < 10; i++) {
        await _plugin.cancel(id: dasar + i);
      }
      for (final r in rencana) {
        await _plugin.zonedSchedule(
          id: dasar + r.id,
          scheduledDate: tz.TZDateTime.from(r.waktu, tz.local),
          notificationDetails: _detail,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: r.judul,
          body: r.isi,
        );
      }
    } catch (_) {}
  }

  Future<void> batal(int dasar) => jadwalkan(dasar, const []);
}

final notifikasiProvider = Provider((ref) => Notifikasi());
