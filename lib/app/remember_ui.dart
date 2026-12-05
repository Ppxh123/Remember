import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'remember_motion.dart';
import 'remember_sheet.dart';

export 'remember_motion.dart'
    show
        RememberListDetailRoute,
        RememberZoomRoute,
        showRememberToast,
        dismissRememberToast;

ThemeData rememberTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = dark ? const Color(0xFF000000) : const Color(0xFFF5F5F7);
  final card = dark ? const Color(0xFF1C1C1E) : Colors.white;
  final ink = dark ? const Color(0xFFF5F5F7) : const Color(0xFF1D1D1F);
  final button = dark ? const Color(0xFFF5F5F7) : const Color(0xFF171717);
  final onButton = dark ? const Color(0xFF171717) : Colors.white;
  final muted = dark ? const Color(0xFFA7A7AD) : const Color(0xFF66666D);
  final fill = dark ? const Color(0xFF2C2C2E) : const Color(0xFFEDEDF0);
  final line = dark ? const Color(0xFF38383A) : const Color(0xFFE5E5EA);
  final colors = ColorScheme.fromSeed(seedColor: ink, brightness: brightness)
      .copyWith(
        primary: button,
        onPrimary: onButton,
        secondary: ink,
        onSecondary: onButton,
        primaryContainer: fill,
        onPrimaryContainer: ink,
        secondaryContainer: fill,
        onSecondaryContainer: ink,
        surface: background,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceContainerLowest: card,
        surfaceContainerLow: card,
        surfaceContainer: fill,
        surfaceContainerHigh: fill,
        surfaceContainerHighest: fill,
        outline: muted,
        outlineVariant: line,
        error: dark ? const Color(0xFFFF909A) : const Color(0xFFB62332),
      );
  final base = ThemeData(colorScheme: colors);
  return base.copyWith(
    scaffoldBackgroundColor: background,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        ...base.pageTransitionsTheme.builders,
        TargetPlatform.android: const RememberAndroidTransitions(),
      },
    ),
    textTheme: base.textTheme.copyWith(
      headlineLarge: TextStyle(
        color: ink,
        fontSize: 30,
        fontWeight: FontWeight.w500,
        height: 1.22,
      ),
      titleLarge: TextStyle(
        color: ink,
        fontSize: 22,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: TextStyle(
        color: ink,
        fontSize: 16,
        fontWeight: FontWeight.w500,
      ),
      bodyMedium: TextStyle(color: ink, fontSize: 15, height: 1.45),
      bodySmall: TextStyle(color: muted, fontSize: 13, height: 1.5),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: true,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      backgroundColor: background,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: ink,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: muted),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? card : fill,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? ink : muted,
        ),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.caption,
    this.actions = const [],
  });

  final String title;
  final String? caption;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (caption case final text?) ...[
                  Text(text, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 6),
                ],
                Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.headlineLarge),
                ),
              ],
            ),
          ),
          for (final action in actions)
            Padding(padding: const EdgeInsets.only(left: 8), child: action),
        ],
      ),
    );
  }
}

class CircleAction extends StatelessWidget {
  const CircleAction({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
    this.onOpen,
    this.primary = false,
  }) : assert(onPressed == null || onOpen == null);

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final ValueChanged<BuildContext>? onOpen;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final press = onOpen == null ? onPressed : () => onOpen!(context);
    return RememberPress(
      enabled: press != null,
      child: IconButton.filled(
        tooltip: label,
        onPressed: press,
        style: IconButton.styleFrom(
          backgroundColor: primary
              ? colors.primary
              : colors.surfaceContainerLowest,
          foregroundColor: primary ? colors.onPrimary : colors.onSurface,
          minimumSize: const Size.square(48),
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class RememberPress extends StatefulWidget {
  const RememberPress({super.key, required this.enabled, required this.child});

  RememberPress.button(ButtonStyleButton button, {super.key})
    : enabled = button.onPressed != null || button.onLongPress != null,
      child = button;

  final bool enabled;
  final Widget child;

  @override
  State<RememberPress> createState() => _RememberPressState();
}

class _RememberPressState extends State<RememberPress> {
  int? _pointer;
  Offset? _downPosition;

  @override
  void didUpdateWidget(RememberPress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _pointer = null;
      _downPosition = null;
    }
  }

  void _release(int pointer) {
    if (_pointer != pointer) return;
    setState(() {
      _pointer = null;
      _downPosition = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        if (widget.enabled && _pointer == null) {
          setState(() {
            _pointer = event.pointer;
            _downPosition = event.position;
          });
        }
      },
      onPointerMove: (event) {
        final start = _downPosition;
        if (start != null &&
            ((event.position - start).distance > kTouchSlop ||
                !(context.size?.contains(event.localPosition) ?? true))) {
          _release(event.pointer);
        }
      },
      onPointerUp: (event) => _release(event.pointer),
      onPointerCancel: (event) => _release(event.pointer),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _pointer != null ? .97 : 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 140),
        builder: (context, value, child) => Transform.scale(
          scale: value,
          transformHitTests: false,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child, this.maxWidth = 620});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class SurfaceGroup extends StatelessWidget {
  const SurfaceGroup({super.key, required this.children, this.radius = 20});

  final List<Widget> children;
  final double radius;

  @override
  Widget build(BuildContext context) => Material(
    animationDuration: Duration.zero,
    color: Theme.of(context).colorScheme.surfaceContainerLowest,
    borderRadius: BorderRadius.circular(radius),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}

class RememberSwitchTile extends StatelessWidget {
  const RememberSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final onChanged = this.onChanged;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        child: ListTile(
          title: title,
          subtitle: subtitle,
          enabled: onChanged != null,
          onTap: onChanged == null ? null : () => onChanged(!value),
          trailing: Opacity(
            opacity: onChanged == null ? .45 : 1,
            child: Container(
              key: const ValueKey('remember-switch-track'),
              width: 48,
              height: 28,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: value ? colors.primary : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: AnimatedAlign(
                duration: duration,
                curve: rememberMotionCurve,
                alignment: value
                    ? AlignmentDirectional.centerEnd
                    : AlignmentDirectional.centerStart,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 22),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RememberAnimatedSize extends StatelessWidget {
  const RememberAnimatedSize({
    super.key,
    this.duration = const Duration(milliseconds: 220),
    this.curve = rememberMotionCurve,
    this.alignment = Alignment.topCenter,
    required this.child,
  });

  final Duration duration;
  final Curve curve;
  final AlignmentGeometry alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      duration == Duration.zero || MediaQuery.disableAnimationsOf(context)
      ? child
      : AnimatedSize(
          alignment: alignment,
          duration: duration,
          curve: curve,
          child: child,
        );
}

class RememberSegments<T> extends StatelessWidget {
  const RememberSegments({
    super.key,
    required this.values,
    required this.selected,
    required this.onSelect,
  });

  final Map<T, String> values;
  final T selected;
  final ValueChanged<T>? onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final index = values.keys.toList().indexOf(selected);
    const duration = Duration.zero;
    return Material(
      color: colors.surfaceContainer,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedAlign(
                  alignment: AlignmentDirectional(
                    values.length < 2
                        ? 0
                        : -1 + 2 * index / (values.length - 1),
                    0,
                  ),
                  duration: duration,
                  curve: rememberMotionCurve,
                  child: FractionallySizedBox(
                    widthFactor: 1 / values.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      key: const ValueKey('remember-segment-indicator'),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x12000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final option in values.entries)
                  Expanded(
                    child: Semantics(
                      selected: option.key == selected,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          foregroundColor: option.key == selected
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                          animationDuration: duration,
                        ),
                        onPressed: onSelect == null
                            ? null
                            : () => onSelect!(option.key),
                        child: Text(option.value, textAlign: TextAlign.center),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class FilterStrip<T> extends StatelessWidget {
  const FilterStrip({
    super.key,
    required this.values,
    required this.selected,
    required this.onSelect,
  });

  final Map<T, String> values;
  final T selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const duration = Duration.zero;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final entry in values.entries)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: RememberPress(
                enabled: true,
                child: ChoiceChip(
                  chipAnimationStyle: ChipAnimationStyle(
                    selectAnimation: AnimationStyle(
                      duration: duration,
                      reverseDuration: duration,
                    ),
                  ),
                  selected: entry.key == selected,
                  onSelected: (_) => onSelect(entry.key),
                  label: Text(
                    entry.value,
                    style:
                        (Theme.of(context).textTheme.labelLarge ??
                                const TextStyle())
                            .copyWith(
                              fontWeight: entry.key == selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: entry.key == selected
                                  ? colors.onPrimary
                                  : colors.onSurfaceVariant,
                            ),
                  ),
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  side: BorderSide.none,
                  backgroundColor: colors.surfaceContainer,
                  selectedColor: colors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.controller,
    required this.onChanged,
    this.autofocus = false,
  });

  final String hint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
      fillColor: Theme.of(context).colorScheme.surfaceContainer,
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: '清空搜索',
              onPressed: () {
                controller.clear();
                onChanged('');
              },
              icon: const Icon(Icons.close),
            ),
    ),
  );
}

Future<T?> showRememberSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool wrapContent = true,
  ValueChanged<RememberSheetRoute<T>>? onRouteCreated,
}) {
  final navigator = Navigator.of(context);
  final route = RememberSheetRoute<T>(
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    reduceMotion: MediaQuery.disableAnimationsOf(context),
    dismissLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    builder: (context) {
      if (!wrapContent) return builder(context);
      return PageWidth(
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              22 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: builder(context),
          ),
        ),
      );
    },
  );
  onRouteCreated?.call(route);
  return navigator.push(route);
}

class SheetHeader extends StatelessWidget {
  const SheetHeader({
    super.key,
    required this.title,
    this.onDone,
    this.doneLabel = '完成',
  });

  final String title;
  final VoidCallback? onDone;
  final String doneLabel;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
        ),
      ),
      Expanded(
        flex: 2,
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
      ),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: onDone == null
              ? null
              : TextButton(onPressed: onDone, child: Text(doneLabel)),
        ),
      ),
    ],
  );
}

Future<T?> showChoices<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> options,
  T? selected,
  bool waitForClosing = false,
}) async {
  RememberSheetRoute<T>? route;
  final result = await showRememberSheet<T>(
    context,
    onRouteCreated: (value) => route = value,
    builder: (_) =>
        _ChoiceList(title: title, options: options, initial: selected),
  );
  if (waitForClosing && result != null) await route?.completed;
  return result;
}

class _ChoiceList<T> extends StatefulWidget {
  const _ChoiceList({required this.title, required this.options, this.initial});

  final String title;
  final Map<T, String> options;
  final T? initial;

  @override
  State<_ChoiceList<T>> createState() => _ChoiceListState<T>();
}

class _ChoiceListState<T> extends State<_ChoiceList<T>> {
  late T? _selected = widget.initial;
  bool _committed = false;

  void _select(T value) {
    if (_committed) return;
    setState(() {
      _committed = true;
      _selected = value;
    });
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      SheetHeader(title: widget.title),
      const SizedBox(height: 10),
      SurfaceGroup(
        children: [
          for (final entry in widget.options.entries) ...[
            if (entry.key != widget.options.keys.first)
              const Divider(indent: 16, endIndent: 16),
            Semantics(
              selected: entry.key == _selected,
              child: ListTile(
                title: Text(entry.value),
                trailing: SizedBox.square(
                  dimension: 24,
                  child: entry.key == _selected
                      ? const Icon(Icons.check)
                      : null,
                ),
                onTap: () => _select(entry.key),
              ),
            ),
          ],
        ],
      ),
    ],
  );
}

class RememberNameField extends StatelessWidget {
  const RememberNameField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.hint,
    required this.validator,
  });

  final TextEditingController controller;
  final bool enabled;
  final String hint;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: ExcludeSemantics(
            child: Text('名称', style: theme.textTheme.bodySmall),
          ),
        ),
        Semantics(
          label: '名称',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(3, 0, 3, 3),
            child: TextFormField(
              controller: controller,
              enabled: enabled,
              textInputAction: TextInputAction.done,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: hint,
                contentPadding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              ),
              validator: validator,
            ),
          ),
        ),
      ],
    );
  }
}

class RememberEmptyState extends StatelessWidget {
  const RememberEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String actionLabel;
  final ValueChanged<BuildContext> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Builder(
            builder: (source) => RememberPress.button(
              FilledButton(
                onPressed: () => onAction(source),
                child: Text(actionLabel),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CompactPage extends StatefulWidget {
  const CompactPage({
    super.key,
    required this.title,
    required this.child,
    this.addLabel,
    this.onOpenAdd,
  });

  final String title;
  final Widget child;
  final String? addLabel;
  final ValueChanged<BuildContext>? onOpenAdd;

  @override
  State<CompactPage> createState() => _CompactPageState();
}

class _CompactPageState extends State<CompactPage> {
  bool _visible = false;

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final visible = notification.metrics.pixels > 75;
    if (_visible != visible) setState(() => _visible = visible);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            ignoring: !_visible,
            child: ExcludeSemantics(
              excluding: !_visible,
              child: AnimatedOpacity(
                opacity: _visible ? 1 : 0,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                child: ClipRect(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLowest,
                      border: Border(
                        bottom: BorderSide(color: colors.outlineVariant),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          const SizedBox(width: 48, height: 48),
                          Expanded(
                            child: Text(
                              widget.title,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          if (widget.addLabel != null &&
                              widget.onOpenAdd != null)
                            Builder(
                              builder: (source) => IconButton(
                                tooltip: widget.addLabel,
                                onPressed: () => widget.onOpenAdd!(source),
                                icon: const Icon(Icons.add),
                              ),
                            )
                          else
                            const SizedBox(width: 48),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class RememberNavigation extends StatelessWidget {
  const RememberNavigation({
    super.key,
    required this.index,
    required this.onSelected,
  });

  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    const radius = BorderRadius.all(Radius.circular(36));
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: PageWidth(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: const [
              BoxShadow(
                blurRadius: 26,
                offset: Offset(0, 8),
                color: Color(0x18000000),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest,
                border: Border.all(color: colors.outlineVariant),
                borderRadius: radius,
              ),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      Positioned.fill(
                        child: AnimatedAlign(
                          key: const ValueKey('remember-navigation-alignment'),
                          alignment: Alignment(-1 + index * 2 / 3, 0),
                          duration: duration,
                          curve: rememberNavigationCurve,
                          child: FractionallySizedBox(
                            widthFactor: .25,
                            heightFactor: 1,
                            child: DecoratedBox(
                              key: const ValueKey('remember-navigation-pill'),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainer,
                                borderRadius: BorderRadius.circular(30),
                              ),
                            ),
                          ),
                        ),
                      ),
                      NavigationBarTheme(
                        data: NavigationBarThemeData(
                          backgroundColor: Colors.transparent,
                          elevation: 0,
                          indicatorColor: Colors.transparent,
                          overlayColor: const WidgetStatePropertyAll(
                            Colors.transparent,
                          ),
                          labelTextStyle: WidgetStateProperty.resolveWith((
                            states,
                          ) {
                            final selected = states.contains(
                              WidgetState.selected,
                            );
                            return TextStyle(
                              fontSize: 11,
                              letterSpacing: 0,
                              color: selected
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            );
                          }),
                          iconTheme: const WidgetStatePropertyAll(
                            IconThemeData(size: 22),
                          ),
                        ),
                        child: NavigationBar(
                          height: 58,
                          animationDuration: duration == Duration.zero
                              ? Duration.zero
                              : const Duration(milliseconds: 190),
                          selectedIndex: index,
                          onDestinationSelected: onSelected,
                          destinations: [
                            for (final destination in [
                              NavigationDestination(
                                icon: _NavigationIcon(
                                  glyph: _NavGlyph.calendar,
                                  selected: index == 0,
                                ),
                                label: '日期',
                              ),
                              NavigationDestination(
                                icon: _NavigationIcon(
                                  glyph: _NavGlyph.box,
                                  selected: index == 1,
                                ),
                                label: '物品',
                              ),
                              NavigationDestination(
                                icon: _NavigationIcon(
                                  glyph: _NavGlyph.lock,
                                  selected: index == 2,
                                ),
                                label: '保险箱',
                                tooltip: '凭据保险箱',
                              ),
                              NavigationDestination(
                                icon: _NavigationIcon(
                                  glyph: _NavGlyph.settings,
                                  selected: index == 3,
                                ),
                                label: '设置',
                              ),
                            ])
                              RememberPress(enabled: true, child: destination),
                          ],
                        ),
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

enum _NavGlyph { calendar, box, lock, settings }

class _NavigationIcon extends StatelessWidget {
  const _NavigationIcon({required this.glyph, required this.selected});

  final _NavGlyph glyph;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: selected ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 190),
      curve: rememberNavigationCurve,
      builder: (context, progress, _) => CustomPaint(
        size: const Size.square(23),
        painter: _NavigationIconPainter(
          glyph,
          Color.lerp(colors.onSurfaceVariant, colors.onSurface, progress)!,
          1.65 + .35 * progress,
        ),
      ),
    );
  }
}

class _NavigationIconPainter extends CustomPainter {
  const _NavigationIconPainter(this.glyph, this.color, this.strokeWidth);

  final _NavGlyph glyph;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    void outline(Rect rect, double radius) => canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      paint,
    );

    switch (glyph) {
      case _NavGlyph.calendar:
        outline(const Rect.fromLTRB(3, 5, 21, 21), 4);
        line(7, 3, 7, 7);
        line(17, 3, 17, 7);
        line(3, 10, 21, 10);
        line(8, 14, 10, 14);
        line(14, 14, 16, 14);
        line(8, 17, 10, 17);
      case _NavGlyph.box:
        outline(const Rect.fromLTRB(3, 8, 21, 21), 3);
        canvas.drawPath(
          Path()
            ..moveTo(3, 8)
            ..lineTo(3, 5)
            ..quadraticBezierTo(3, 3, 5, 3)
            ..lineTo(19, 3)
            ..quadraticBezierTo(21, 3, 21, 5)
            ..lineTo(21, 8),
          paint,
        );
        line(9, 12, 15, 12);
      case _NavGlyph.lock:
        outline(const Rect.fromLTRB(4, 10, 20, 21), 3);
        canvas.drawPath(
          Path()
            ..moveTo(8, 10)
            ..lineTo(8, 7)
            ..cubicTo(8, 1.67, 16, 1.67, 16, 7)
            ..lineTo(16, 10),
          paint,
        );
        line(12, 14, 12, 17);
      case _NavGlyph.settings:
        canvas.drawCircle(const Offset(12, 12), 3, paint);
        canvas.drawPath(
          Path()..addPolygon(const [
            Offset(9, 3),
            Offset(10, 5),
            Offset(14, 5),
            Offset(15, 3),
            Offset(18, 5),
            Offset(17.7, 7.5),
            Offset(19.7, 10.5),
            Offset(21.7, 11),
            Offset(21.7, 14),
            Offset(19.7, 14.5),
            Offset(17.7, 17.5),
            Offset(18, 20),
            Offset(15, 22),
            Offset(14, 20),
            Offset(10, 20),
            Offset(9, 22),
            Offset(6, 20),
            Offset(6.3, 17.5),
            Offset(4.3, 14.5),
            Offset(2.3, 14),
            Offset(2.3, 11),
            Offset(4.3, 10.5),
            Offset(6.3, 7.5),
            Offset(6, 5),
          ], true),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(_NavigationIconPainter oldDelegate) =>
      glyph != oldDelegate.glyph ||
      color != oldDelegate.color ||
      strokeWidth != oldDelegate.strokeWidth;
}

Future<bool> confirmRemoval(
  BuildContext context, {
  required String title,
  required String message,
  ValueChanged<RememberSheetRoute<bool>>? onRouteCreated,
}) async {
  final confirmed = await showRememberSheet<bool>(
    context,
    wrapContent: false,
    onRouteCreated: onRouteCreated,
    builder: (context) => PageWidth(
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Text(message),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('删除'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return confirmed ?? false;
}

class RememberPasswordController extends TextEditingController {
  RememberPasswordController({super.text});

  bool _maskDisplay = false;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => _maskDisplay
      ? TextSpan(style: style, text: List.filled(text.length, '•').join())
      : super.buildTextSpan(
          context: context,
          style: style,
          withComposing: withComposing,
        );
}

class RememberPasswordField extends StatefulWidget {
  const RememberPasswordField({
    super.key,
    required this.label,
    required this.controller,
    required this.enabled,
    required this.validator,
    this.useRegularKeyboard = false,
  });

  final String label;
  final RememberPasswordController controller;
  final bool enabled;
  final FormFieldValidator<String> validator;
  final bool useRegularKeyboard;

  @override
  State<RememberPasswordField> createState() => _RememberPasswordFieldState();
}

class _RememberPasswordFieldState extends State<RememberPasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final regular = widget.useRegularKeyboard;
    // Flutter requests Android's password keyboard when obscureText is set.
    // Mask the rendered text while the selected IME handles normal composition.
    widget.controller._maskDisplay = regular && !_visible;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: TextFormField(
        controller: widget.controller,
        enabled: widget.enabled,
        obscureText: !regular && !_visible,
        keyboardType: TextInputType.text,
        autocorrect: false,
        enableSuggestions: regular,
        enableIMEPersonalizedLearning: false,
        enableInteractiveSelection: _visible,
        validator: widget.validator,
        decoration: InputDecoration(
          labelText: widget.label,
          suffixIcon: PasswordVisibilityButton(
            visible: _visible,
            onPressed: widget.enabled
                ? () => setState(() => _visible = !_visible)
                : null,
          ),
        ),
      ),
    );
  }
}

class PasswordVisibilityButton extends StatelessWidget {
  const PasswordVisibilityButton({
    super.key,
    required this.visible,
    required this.onPressed,
  });
  final bool visible;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => RememberPress(
    enabled: onPressed != null,
    child: IconButton(
      tooltip: visible ? '隐藏密码' : '显示密码',
      icon: Icon(
        visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      ),
      onPressed: onPressed,
    ),
  );
}
