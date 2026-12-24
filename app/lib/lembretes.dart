import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'modelos.dart';

class Lembretes {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _pronto = false;

  static Future<void> _iniciar() async {
    if (_pronto) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        macOS: DarwinInitializationSettings(),
        windows: WindowsInitializationSettings(
          appName: 'Entrelinhas',
          appUserModelId: 'Hugo.Entrelinhas',
          guid: '3d0e6a52-7c1b-4f0e-9a57-2b8f4c61d9ea',
        ),
      ),
    );
    _pronto = true;
  }

  /// Devolve false se a pessoa não permitiu notificações.
  static Future<bool> pedir() async {
    await _iniciar();
    final a = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await a?.requestNotificationsPermission() ?? true;
  }

  static Future<void> agendar(List<Lembrete> lista, {required bool discreto}) async {
    await _iniciar();
    await _plugin.cancelAll();
    const detalhes = NotificationDetails(
      android: AndroidNotificationDetails(
        'lembretes',
        'Lembretes',
        channelDescription: 'Lembretes do seu diário',
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.private,
      ),
      macOS: DarwinNotificationDetails(),
      windows: WindowsNotificationDetails(),
    );
    // O Android repete sozinho toda semana. O Windows não repete: ficam marcados
    // os próximos 30 dias, renovados a cada vez que o app abre.
    final repete = !Platform.isWindows, agora = DateTime.now();
    var id = 0;
    for (final l in lista.where((l) => l.ativo)) {
      for (var i = 0; i < (repete ? 8 : 30); i++) {
        final d = DateTime(agora.year, agora.month, agora.day + i, l.hora, l.minuto);
        if (!d.isAfter(agora) || !l.dias.contains(d.weekday)) continue;
        if (repete && d.difference(agora).inDays >= 7) continue;
        await _plugin.zonedSchedule(
          id: id++,
          title: 'Entrelinhas',
          body: discreto ? 'Você tem um lembrete.' : l.texto,
          scheduledDate: tz.TZDateTime.from(d, tz.UTC),
          notificationDetails: detalhes,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: repete ? DateTimeComponents.dayOfWeekAndTime : null,
        );
      }
    }
  }
}
