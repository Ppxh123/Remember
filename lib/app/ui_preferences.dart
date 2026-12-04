import 'package:flutter/material.dart';

class UiPreferences {
  const UiPreferences({
    this.appearance = ThemeMode.system,
    this.expiryWarningDays = 7,
    this.itemGrid = true,
  });

  factory UiPreferences.fromValues(Map<String, String> values) {
    final warning = int.tryParse(values['ui_expiry_warning'] ?? '');
    return UiPreferences(
      appearance: ThemeMode.values.firstWhere(
        (mode) => mode.name == values['ui_appearance'],
        orElse: () => ThemeMode.system,
      ),
      expiryWarningDays: warning != null && warning >= 1 && warning <= 365
          ? warning
          : 7,
      itemGrid: values['ui_item_grid'] != 'false',
    );
  }

  final ThemeMode appearance;
  final int expiryWarningDays;
  final bool itemGrid;

  Map<String, String> get values => {
    'ui_appearance': appearance.name,
    'ui_expiry_warning': expiryWarningDays.toString(),
    'ui_item_grid': itemGrid.toString(),
  };

  UiPreferences copyWith({
    ThemeMode? appearance,
    int? expiryWarningDays,
    bool? itemGrid,
  }) => UiPreferences(
    appearance: appearance ?? this.appearance,
    expiryWarningDays: expiryWarningDays ?? this.expiryWarningDays,
    itemGrid: itemGrid ?? this.itemGrid,
  );
}
