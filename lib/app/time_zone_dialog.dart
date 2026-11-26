import 'package:flutter/material.dart';

import '../calendar/app_time_zone.dart';

Future<AppTimeZone?> showTimeZoneDialog(
  BuildContext context,
  AppTimeZone current,
) => showDialog<AppTimeZone>(
  context: context,
  builder: (context) => SimpleDialog(
    title: const Text('应用时区'),
    children: [
      for (final zone in AppTimeZone.values)
        ListTile(
          title: Text(zone.label),
          selected: zone == current,
          trailing: Icon(
            zone == current
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
          ),
          onTap: () => Navigator.of(context).pop(zone),
        ),
    ],
  ),
);
