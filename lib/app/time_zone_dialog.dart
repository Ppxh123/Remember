import 'package:flutter/material.dart';

import '../calendar/app_time_zone.dart';

import 'remember_ui.dart';

Future<AppTimeZone?> showTimeZoneDialog(
  BuildContext context,
  AppTimeZone current,
) => showChoices(
  context,
  title: '应用时区',
  selected: current,
  options: {for (final zone in AppTimeZone.values) zone: zone.label},
);
