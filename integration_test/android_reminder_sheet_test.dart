import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:remember/app/remember_app.dart';
import 'package:remember/app/remember_ui.dart';
import 'package:remember/calendar/app_time_zone.dart';
import 'package:remember/dates/date_entries.dart';
import 'package:remember/reminders/notification_delivery.dart';
import 'package:remember/reminders/reminder_dialog.dart';
import 'package:remember/reminders/reminders.dart';
import 'package:remember/storage/remember_database.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('REMEMBER_CAPTURE_UI');
  const restartRun = String.fromEnvironment(
    'REMEMBER_DATE_REMINDER_RESTART_RUN',
  );
  if (restartRun.isNotEmpty) {
    const previousPid = int.fromEnvironment(
      'REMEMBER_DATE_REMINDER_PREVIOUS_PID',
    );
    _checkDateReminderAcrossRestart(restartRun, previousPid: previousPid);
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_REMINDER_NATIVE_MUTATION_ONLY')) {
    testWidgets('Android 日期改期和删除重排及撤销原生通知', (tester) async {
      const namespace = 'remember-qa-date-mutation:';
      final db = RememberDatabase(
        databaseName:
            'remember-qa-date-mutation-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final today = beijingDayAt(DateTime.now()).date;
      final first = DateTime.utc(today.year, today.month + 1, 8);
      final second = DateTime.utc(first.year, first.month, 12);
      const title = '日期改期夹具';
      const renamed = '日期改期已更新';
      final id = await db.createDate(
        DateEntry(title: title, targetDate: first),
      );
      await db.writeDatePins((ids: [id], manual: false));
      final key = (scope: ReminderScope.date, id: id);
      final delivery = NotificationDelivery(history: db, namespace: namespace);
      final reminders = Reminders(
        store: db,
        dates: db,
        readItems: db.readItems,
        timeZones: db,
        delivery: delivery,
        deviceDayAt: (instant) async => beijingDayAt(instant),
        deviceInstantAt: (date, hour, minute) async =>
            beijingInstantAt(date, hour, minute),
      );
      final plugin = FlutterLocalNotificationsPlugin();
      addTearDown(() => delivery.replacePending([]));
      Future<List<PendingNotificationRequest>> jobs() async =>
          (await plugin.pendingNotificationRequests())
              .where(
                (request) => request.payload?.startsWith(namespace) ?? false,
              )
              .toList();
      void expectJob(
        PendingNotificationRequest job,
        DateTime day,
        String label,
      ) {
        expect(job.title, label);
        final payload =
            jsonDecode(job.payload!.substring(namespace.length)) as List;
        expect(
          payload.first,
          beijingInstantAt(day, 9, 0).millisecondsSinceEpoch,
        );
      }

      expect(
        await reminders.save(key, const ReminderOptions()),
        ReminderSaveResult.saved,
      );
      final initial = (await jobs()).single;
      expectJob(initial, first, title);
      await tester.pumpWidget(
        MainApp(
          dateEntries: db,
          items: db,
          timeZones: db,
          reminders: reminders,
        ),
      );
      final row = find.widgetWithText(ListTile, title);
      for (var i = 0; i < 40 && row.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 75));
      }
      await _tap(tester, row);
      await _tap(tester, find.text('编辑'));
      await tester.enterText(find.byType(TextFormField), renamed);
      await _tap(tester, find.text('目标日期'));
      final sheet = find.byType(BottomSheet);
      Finder inSheet(String label) =>
          find.descendant(of: sheet, matching: find.text(label));
      await _tap(tester, inSheet('12'));
      await _tap(tester, inSheet('完成'));
      await _tap(tester, find.text('保存'));
      final updatedTime = beijingInstantAt(second, 9, 0).millisecondsSinceEpoch;
      for (var i = 0; i < 40; i++) {
        final queued = await jobs();
        if (queued.length == 1 &&
            queued.single.payload!.contains('$updatedTime') &&
            find.text('日期详情').evaluate().isNotEmpty) {
          break;
        }
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('日期详情'), findsOneWidget);
      expect(find.textContaining(renamed, findRichText: true), findsOneWidget);
      final edited = (await db.read()).single;
      expect(edited.title, renamed);
      expect(edited.targetDate, second);
      final replacement = (await jobs()).single;
      expect(replacement.id, initial.id);
      expectJob(replacement, second, renamed);

      await _tap(tester, find.text('删除日期'));
      await _tap(tester, inSheet('取消'));
      expect((await db.read()).single.id, id);
      expect((await jobs()).single.payload, replacement.payload);
      await _tap(tester, find.text('删除日期'));
      await _tap(tester, inSheet('删除'));
      for (var i = 0; i < 40 && (await jobs()).isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(await db.read(), isEmpty);
      expect(await db.readReminders(), isEmpty);
      expect((await db.readDatePins()).ids, isEmpty);
      expect(await jobs(), isEmpty);
      debugPrint(
        'QA_DATE_MUTATION: date/pin/reminder migrated together, cancel retained and delete cleared native job',
      );
    });
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_REMINDER_NATIVE_DRAFT_ONLY')) {
    testWidgets('Android 日期草稿仅提交后写入并登记通知', (tester) async {
      const namespace = 'remember-qa-draft:';
      final db = RememberDatabase(
        databaseName:
            'remember-qa-draft-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final delivery = NotificationDelivery(history: db, namespace: namespace);
      final reminders = Reminders(
        store: db,
        dates: db,
        readItems: db.readItems,
        timeZones: db,
        delivery: delivery,
        deviceDayAt: (instant) async => beijingDayAt(instant),
        deviceInstantAt: (date, hour, minute) async =>
            beijingInstantAt(date, hour, minute),
      );
      final plugin = FlutterLocalNotificationsPlugin();
      Future<List<PendingNotificationRequest>> testNotifications() async =>
          (await plugin.pendingNotificationRequests())
              .where(
                (request) => request.payload?.startsWith(namespace) ?? false,
              )
              .toList();
      addTearDown(() => delivery.replacePending([]));
      const title = '日期草稿通知夹具';
      await tester.pumpWidget(
        MainApp(
          dateEntries: db,
          items: db,
          timeZones: db,
          reminders: reminders,
          now: () => DateTime.now().add(const Duration(days: 2)),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('添加日期'));
      await tester.enterText(find.byType(TextFormField), title);
      await _tap(tester, find.widgetWithText(ListTile, '提醒'));
      await _tap(tester, find.text('启用提醒'));
      await _tap(tester, find.text('完成'));
      expect(await db.read(), isEmpty);
      expect(await db.readReminders(), isEmpty);
      expect(await testNotifications(), isEmpty);
      await _tap(tester, find.text('保存'));
      for (var i = 0; i < 50; i++) {
        if ((await db.readReminders()).isNotEmpty &&
            (await testNotifications()).isNotEmpty) {
          break;
        }
        await tester.pump(const Duration(milliseconds: 100));
      }
      final date = (await db.read()).single;
      expect(date.title, title);
      final record = (await db.readReminders()).single;
      expect(record.key.scope, ReminderScope.date);
      expect(record.key.id, date.id);
      expect((await testNotifications()).single.title, title);
      debugPrint(
        'QA_NATIVE_DRAFT: no jobs before commit, one matching native job after commit',
      );
    });
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_REMINDER_NATIVE_DENIAL_ONLY')) {
    testWidgets('Android 通知被系统拒绝时不会保存提醒', (tester) async {
      final db = RememberDatabase(
        databaseName:
            'remember-qa-denied-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final date = DateTime.now().toUtc().add(const Duration(days: 4));
      final key = (
        scope: ReminderScope.date,
        id: await db.createDate(DateEntry(title: '拒绝通知夹具', targetDate: date)),
      );
      final reminders = Reminders(
        store: db,
        dates: db,
        readItems: db.readItems,
        timeZones: db,
        delivery: NotificationDelivery(
          history: db,
          namespace: 'remember-qa-denied:',
        ),
        deviceDayAt: (instant) async => beijingDayAt(instant),
        deviceInstantAt: (date, hour, minute) async =>
            beijingInstantAt(date, hour, minute),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: rememberTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => editReminder(context, reminders, key),
                  child: const Text('真实通知拒绝'),
                ),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('真实通知拒绝'));
      await _tap(tester, find.text('启用提醒'));
      await _tap(tester, find.text('完成'));
      final feedback = find.text('通知权限未开启，提醒未启用');
      for (var i = 0; i < 40 && feedback.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(feedback, findsOneWidget);
      expect(await reminders.read(key), isNull);
      debugPrint(
        'QA_NATIVE_DENIED: Android permission denied and no SQLite reminder',
      );
    });
    return;
  }
  if (const bool.fromEnvironment('REMEMBER_REMINDER_FAILURES_ONLY')) {
    testWidgets('Android 提醒拒绝、时间已过及失败时保留原计划', (tester) async {
      final db = RememberDatabase(
        databaseName:
            'remember-qa-reminder-errors-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final now = DateTime.utc(2026, 12, 1, 2);
      Future<ReminderKey> date(String title, int day) async => (
        scope: ReminderScope.date,
        id: await db.createDate(
          DateEntry(title: title, targetDate: DateTime.utc(2026, 12, day)),
        ),
      );
      final existing = await date('既有提醒', 5);
      final future = await date('候选提醒', 4);
      final past = await date('已过提醒', 1);
      final delivery = _TestDelivery();
      final reminders = Reminders(
        store: db,
        dates: db,
        readItems: db.readItems,
        timeZones: db,
        delivery: delivery,
        deviceDayAt: (instant) async => beijingDayAt(instant),
        deviceInstantAt: (date, hour, minute) async =>
            beijingInstantAt(date, hour, minute),
        now: () => now,
      );
      expect(
        await reminders.save(existing, const ReminderOptions()),
        ReminderSaveResult.saved,
      );
      final oldId = delivery.pending.single.id;
      await tester.pumpWidget(
        MaterialApp(
          theme: rememberTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => editReminder(context, reminders, future),
                      child: const Text('新提醒'),
                    ),
                    TextButton(
                      onPressed: () => editReminder(context, reminders, past),
                      child: const Text('过去的提醒'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> submit(String label) async {
        await _tap(tester, find.text(label));
        await _tap(tester, find.text('启用提醒'));
        await _tap(tester, find.text('完成'));
      }

      Future<void> expectFeedback(String message) async {
        final feedback = find.text(message);
        for (var i = 0; i < 40 && feedback.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(feedback, findsOneWidget);
        await tester.pump(const Duration(milliseconds: 2900));
        await tester.pumpAndSettle();
      }

      delivery.allowed = false;
      await submit('新提醒');
      await expectFeedback('通知权限未开启，提醒未启用');
      expect(await reminders.read(future), isNull);
      delivery.allowed = true;
      await submit('过去的提醒');
      await expectFeedback('该提醒时间已过，请选择未来时间');
      expect(await reminders.read(past), isNull);
      delivery.failNext = true;
      await submit('新提醒');
      await expectFeedback('无法安排提醒，请重试');
      expect(await reminders.read(future), isNull);
      expect(delivery.pending.map((plan) => plan.id), [oldId]);
      expect(await reminders.read(existing), isNotNull);
      await submit('新提醒');
      for (var i = 0; i < 40 && await reminders.read(future) == null; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(await reminders.read(future), isNotNull);
      expect(delivery.pending, hasLength(2));
      debugPrint(
        'QA_REMINDER_FAILURES: denied/past/error/retry preserve honest persisted state',
      );
    });
    return;
  }
  testWidgets('Android 提醒弹层顶部操作、预设、自定义校验和取消', (tester) async {
    if (capture && Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage();
    }
    Future<void> screenshot(String name) async {
      if (capture && Platform.isAndroid) await binding.takeScreenshot(name);
    }

    ReminderOptions? current;
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: rememberTheme(Brightness.light),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) {
                return TextButton(
                  onPressed: () async {
                    final result = await chooseReminder(context, current);
                    if (result != null) {
                      current = result.options;
                      completed++;
                    }
                  },
                  child: const Text('打开测试提醒'),
                );
              },
            ),
          ),
        ),
      ),
    );
    final open = find.text('打开测试提醒');
    final done = find.text('完成');
    final enable = find.text('启用提醒');
    final lead = find.byType(TextField);
    String? leadValue() => tester.widget<TextField>(lead).controller?.text;
    await _tap(tester, open);
    final header = find.byType(SheetHeader);
    for (final control in ['取消', '设置提醒', '完成']) {
      expect(
        find.descendant(of: header, matching: find.text(control)),
        findsOneWidget,
      );
    }
    expect(find.text('提醒时间'), findsNothing);
    await screenshot('P17-android-reminder-disabled');
    await _tap(tester, enable);
    final time = find.widgetWithText(ListTile, '提醒时间');
    final timeContext = tester.element(time);
    expect(
      find.descendant(
        of: time,
        matching: find.text(
          const TimeOfDay(hour: 9, minute: 0).format(timeContext),
        ),
      ),
      findsOneWidget,
    );
    await screenshot('P07-android-reminder-enabled');

    for (final (name, value) in [
      ('当天', '0'),
      ('1 天', '1'),
      ('3 天', '3'),
      ('7 天', '7'),
    ]) {
      final chip = find.widgetWithText(ChoiceChip, name);
      await _tap(tester, chip);
      expect(leadValue(), value);
      expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    }
    await tester.enterText(lead, '3');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '3 天'))
          .selected,
      isTrue,
    );
    for (final invalid in ['-1', '3652059', '']) {
      await tester.enterText(lead, invalid);
      await _tap(tester, done);
      expect(find.text('请输入有效的提前天数'), findsOneWidget);
      expect(completed, 0);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await screenshot('D11-03-android-reminder-invalid');
    await _tap(tester, time);
    await _tap(tester, find.text('键盘输入'));
    expect(find.byType(TimePickerDialog), findsOneWidget);
    final pickerContext = tester.element(find.byType(TimePickerDialog));
    final material = MaterialLocalizations.of(pickerContext);
    final fields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), '10');
    await tester.enterText(fields.at(1), '25');
    await _tap(
      tester,
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.text(material.okButtonLabel),
      ),
    );
    await tester.enterText(lead, '3652058');
    await _tap(tester, done);
    expect(completed, 1);
    expect(current?.leadDays, 3652058);
    expect(current?.hour, 10);
    expect(current?.minute, 25);

    await _tap(tester, open);
    expect(leadValue(), '3652058');
    await tester.enterText(lead, '5');
    await _tap(tester, find.text('取消'));
    expect(current?.leadDays, 3652058);
    expect(completed, 1);
    await _tap(tester, open);
    await _tap(tester, enable);
    expect(lead, findsNothing);
    await _tap(tester, done);
    expect(current, isNull);
    expect(completed, 2);
    debugPrint(
      'QA_REMINDER_SHEET: checked default/shortcuts/custom limits/time/cancel/disable',
    );
  });
}

void _checkDateReminderAcrossRestart(String run, {required int previousPid}) {
  testWidgets('Android 改期与提醒跨进程持久化', (tester) async {
    final db = RememberDatabase(
      databaseName: 'remember-qa-date-restart-$run.db',
    );
    final today = DateTime.utc(2026, 12, 1);
    final initial = DateTime.utc(2026, 12, 8);
    final updated = DateTime.utc(2026, 12, 12);
    const title = '冷启改期夹具';
    const revised = '冷启改期后';
    final delivery = _TestDelivery();
    final reminders = Reminders(
      store: db,
      dates: db,
      readItems: db.readItems,
      timeZones: db,
      delivery: delivery,
      now: () => today,
      deviceDayAt: (instant) async => beijingDayAt(instant),
      deviceInstantAt: (date, hour, minute) async =>
          beijingInstantAt(date, hour, minute),
    );
    if (previousPid == 0) {
      expect(await db.read(), isEmpty);
      final id = await db.createDate(
        DateEntry(title: title, targetDate: initial),
      );
      await db.writeReminder((
        scope: ReminderScope.date,
        id: id,
      ), const ReminderOptions(leadDays: 1, hour: 10, minute: 25));
    } else {
      expect(pid, isNot(previousPid));
    }
    await tester.pumpWidget(
      MainApp(
        dateEntries: db,
        items: db,
        timeZones: db,
        reminders: reminders,
        now: () => today,
        deviceDayAt: (instant) async => beijingDayAt(instant),
      ),
    );
    final row = find.widgetWithText(
      ListTile,
      previousPid == 0 ? title : revised,
    );
    for (var i = 0; i < 40 && row.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 75));
    }
    await _tap(tester, row);
    if (previousPid == 0) {
      await _tap(tester, find.text('编辑'));
      await tester.enterText(find.byType(TextFormField), revised);
      await _tap(tester, find.text('目标日期'));
      final sheet = find.byType(BottomSheet);
      Finder choice(String text) =>
          find.descendant(of: sheet, matching: find.text(text));
      await _tap(tester, choice('12'));
      await _tap(tester, choice('完成'));
      await _tap(tester, find.text('保存'));
    }
    final record = (await db.read()).single;
    final rule = (await db.readReminders()).single;
    expect(record.title, revised);
    expect(record.targetDate, updated);
    expect(rule.key, (scope: ReminderScope.date, id: record.id));
    expect(rule.options.leadDays, 1);
    expect(rule.options.hour, 10);
    expect(rule.options.minute, 25);
    expect(find.text('日期详情'), findsOneWidget);
    expect(find.textContaining('提前 1 天'), findsOneWidget);
    await reminders.synchronize();
    final plan = delivery.pending.single;
    expect(plan.title, revised);
    expect(plan.at, beijingInstantAt(DateTime.utc(2026, 12, 11), 10, 25));
    debugPrint(
      'DATE_REMINDER_RESTART pid=$pid previous=$previousPid '
      'target=${record.targetDate.toIso8601String()} planned=${plan.at.toIso8601String()}',
    );
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _TestDelivery implements ReminderDelivery {
  bool allowed = true;
  bool failNext = false;
  List<PlannedReminder> pending = [];

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<void> replacePending(List<PlannedReminder> reminders) async {
    pending = reminders;
    if (failNext) {
      failNext = false;
      throw StateError(
        'QA: scheduling failed after touching pending notifications',
      );
    }
  }
}
