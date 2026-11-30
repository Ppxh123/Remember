import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const pagePadding = EdgeInsets.fromLTRB(20, 12, 20, 20);
const groupRadius = BorderRadius.all(Radius.circular(21));

ThemeData rememberTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = dark ? const Color(0xFF101012) : const Color(0xFFF5F5F7);
  final card = dark ? const Color(0xFF1C1C1E) : Colors.white;
  final ink = dark ? const Color(0xFFF5F5F7) : const Color(0xFF1D1D1F);
  final muted = dark ? const Color(0xFFA7A7AD) : const Color(0xFF66666D);
  final fill = dark ? const Color(0xFF2C2C2E) : const Color(0xFFEDEDF0);
  final line = dark ? const Color(0xFF38383A) : const Color(0xFFE5E5EA);
  final colors =
      ColorScheme.fromSeed(
        seedColor: ink,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      ).copyWith(
        primary: dark ? ink : const Color(0xFF171717),
        onPrimary: dark ? const Color(0xFF171717) : Colors.white,
        primaryContainer: fill,
        onPrimaryContainer: ink,
        surface: card,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceContainerLowest: card,
        surfaceContainerLow: card,
        surfaceContainer: fill,
        surfaceContainerHigh: fill,
        outline: muted,
        outlineVariant: line,
        error: dark ? const Color(0xFFFF909A) : const Color(0xFFB62332),
        errorContainer: dark
            ? const Color(0xFF46242A)
            : const Color(0xFFFCE9EB),
      );
  final base = ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: background,
    dividerColor: line,
    splashFactory: InkRipple.splashFactory,
  );
  final text = base.textTheme.copyWith(
    headlineSmall: TextStyle(
      fontSize: 29,
      fontWeight: FontWeight.w500,
      color: ink,
      height: 1.2,
    ),
    titleLarge: TextStyle(
      fontSize: 21,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: ink,
    ),
    titleMedium: TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w500,
      height: 1.35,
      color: ink,
    ),
    bodyLarge: TextStyle(fontSize: 15, height: 1.45, color: ink),
    bodyMedium: TextStyle(fontSize: 15, height: 1.45, color: ink),
    bodySmall: TextStyle(fontSize: 13, color: muted, height: 1.45),
    labelLarge: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
  );
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleMedium?.copyWith(color: ink),
      systemOverlayStyle: rememberSystemOverlay(brightness),
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: groupRadius),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: fill,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          color: states.contains(WidgetState.selected) ? ink : muted,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w400,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fill,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: fill,
      selectedColor: colors.primary,
      labelStyle: TextStyle(fontSize: 14, color: muted),
      secondaryLabelStyle: TextStyle(
        color: colors.onPrimary,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      checkmarkColor: colors.onPrimary,
      showCheckmark: false,
    ),
  );
}

SystemUiOverlayStyle rememberSystemOverlay(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: brightness,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );
}

class IconTile extends StatelessWidget {
  const IconTile(this.icon, {this.size = 38, super.key});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(size * .27),
      ),
      child: Icon(icon, size: size * .48, color: colors.onSurface),
    );
  }
}

class PageHeading extends StatelessWidget {
  const PageHeading(
    this.title, {
    this.caption,
    this.actions = const [],
    super.key,
  });

  final String title;
  final Widget? caption;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (caption case final value?)
              DefaultTextStyle(
                style: Theme.of(context).textTheme.bodySmall!,
                child: value,
              ),
            Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
      ),
      ...actions,
    ],
  );
}

class PageAction extends StatelessWidget {
  const PageAction(
    this.label,
    this.icon,
    this.onPressed, {
    this.primary = false,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          backgroundColor: primary ? colors.primary : colors.surface,
          foregroundColor: primary ? colors.onPrimary : colors.onSurface,
        ),
      ),
    );
  }
}

class GlassNavigation extends StatelessWidget {
  const GlassNavigation({
    required this.index,
    required this.onSelect,
    super.key,
  });

  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 590),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: .84),
                  border: Border.all(color: colors.outlineVariant),
                  borderRadius: BorderRadius.circular(32),
                ),
                child: MediaQuery.removePadding(
                  context: context,
                  removeBottom: true,
                  child: NavigationBar(
                    height: 68,
                    animationDuration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    selectedIndex: index,
                    onDestinationSelected: onSelect,
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.calendar_today_outlined),
                        label: '日期',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.inventory_2_outlined),
                        label: '物品',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.lock_outline_rounded),
                        label: '保险箱',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.settings_outlined),
                        label: '设置',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
