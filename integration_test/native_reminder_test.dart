import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/reminders/notification_delivery.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('系统接收、替换和显示本地提醒', (tester) async {
    final history = RememberDatabase(
      databaseName:
          'notification-history-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    final delivery = NotificationDelivery(
      namespace: 'remember-reminder-test:',
      history: history,
    );
    final notifications = FlutterLocalNotificationsPlugin();
    const background = bool.fromEnvironment('REMEMBER_VERIFY_BACKGROUND');
    var enteredBackground = false;
    final lifecycle = AppLifecycleListener(
      onPause: () {
        enteredBackground = true;
        if (background) debugPrint('REMEMBER_TEST_BACKGROUND_ENTERED');
      },
    );
    const id = 2147483200;
    const title = '莫忘验收提醒';
    final now = DateTime.now();
    final first = PlannedReminder(
      id: id,
      title: '待替换提醒',
      occurrenceKey: 'test:2042-03-31',
      body: '日期提醒',
      at: now.add(const Duration(minutes: 2)),
    );
    final replacement = PlannedReminder(
      id: id,
      title: title,
      occurrenceKey: 'test:2042-03-31',
      body: '日期提醒',
      at: now.add(Duration(seconds: background ? 25 : 6)),
    );

    try {
      expect(await delivery.requestPermission(), isTrue);
      await delivery.replacePending([first]);
      expect(
        (await notifications.pendingNotificationRequests())
            .singleWhere((notice) => notice.id == id)
            .title,
        '待替换提醒',
      );

      await delivery.replacePending([replacement]);
      final pending = (await notifications.pendingNotificationRequests()).where(
        (notice) => notice.id == id,
      );
      expect(pending.single.title, title);
      if (background) debugPrint('REMEMBER_TEST_BACKGROUND_READY');

      final deadline = DateTime.now().add(const Duration(seconds: 90));
      while (true) {
        final active = await notifications.getActiveNotifications();
        if (active.any((notice) => notice.id == id && notice.title == title)) {
          break;
        }
        if (DateTime.now().isAfter(deadline)) {
          fail(
            'The system did not deliver the notification in the test window.',
          );
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (background) expect(enteredBackground, isTrue);
      await notifications.cancel(id: id);
      await delivery.replacePending([first]);
      expect(
        (await notifications.pendingNotificationRequests()).where(
          (notice) => notice.id == id,
        ),
        isEmpty,
      );
    } finally {
      lifecycle.dispose();
      await delivery.replacePending([]);
      await notifications.cancel(id: id);
      await history.close();
    }
  });
}
