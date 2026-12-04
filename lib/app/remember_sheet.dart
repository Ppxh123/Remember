import 'package:flutter/material.dart';

import 'remember_motion.dart';

class RememberSheetRoute<T> extends PopupRoute<T> {
  RememberSheetRoute({
    required this.builder,
    required this.themes,
    required this.reduceMotion,
    required String dismissLabel,
  }) : barrierLabel = dismissLabel;

  final WidgetBuilder builder;
  final CapturedThemes themes;
  final bool reduceMotion;

  @override
  final String barrierLabel;
  @override
  bool get barrierDismissible => true;
  @override
  Color get barrierColor => const Color(0x66000000);
  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 360);
  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 260);

  late final AnimationController _scrim;

  @override
  AnimationController createAnimationController() {
    final controller = super.createAnimationController();
    _scrim = AnimationController(
      vsync: navigator!,
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 250),
    );
    controller.addStatusListener((status) {
      switch (status) {
        case AnimationStatus.forward:
          _scrim.forward();
        case AnimationStatus.reverse:
          _scrim.reverse();
        case AnimationStatus.completed:
          _scrim.value = 1;
        case AnimationStatus.dismissed:
          _scrim.value = 0;
      }
    });
    return controller;
  }

  @override
  Widget buildModalBarrier() => AnimatedModalBarrier(
    color: ColorTween(
      begin: barrierColor.withValues(alpha: 0),
      end: barrierColor,
    ).animate(_scrim),
    dismissible: barrierDismissible,
    semanticsLabel: barrierLabel,
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Flutter disables modal barrier hit testing when the reverse transition
    // starts. Keep the obscured page from receiving taps until the sheet is gone.
    return AbsorbPointer(
      absorbing: animation.status == AnimationStatus.reverse,
      child: SizedBox.expand(child: child),
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => themes.wrap(
    SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: LayoutBuilder(
          builder: (context, constraints) => ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight * .88),
            child: _DraggableSheet(
              route: this,
              entrance: animation,
              child: Builder(builder: builder),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _scrim.dispose();
    super.dispose();
  }
}

class _DraggableSheet extends StatefulWidget {
  const _DraggableSheet({
    required this.route,
    required this.entrance,
    required this.child,
  });

  final RememberSheetRoute<dynamic> route;
  final Animation<double> entrance;
  final Widget child;

  @override
  State<_DraggableSheet> createState() => _DraggableSheetState();
}

class _DraggableSheetState extends State<_DraggableSheet>
    with SingleTickerProviderStateMixin {
  final _panel = GlobalKey();
  bool _cancelled = false;
  late final _drag = AnimationController(
    vsync: this,
    duration: widget.route.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 240),
  );

  void _update(double pixels) {
    final height = _panel.currentContext?.size?.height ?? 0;
    if (height <= 0 || !widget.route.isCurrent) return;
    _drag.value = (_drag.value + pixels / height).clamp(0, 1);
  }

  void _release(double velocity) {
    if (_cancelled) return;
    if ((_drag.value >= 1 / 3 || velocity > 700) && widget.route.isCurrent) {
      Navigator.of(context).pop();
    } else {
      _drag.animateTo(0, curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([widget.entrance, _drag]),
    builder: (context, child) {
      final visible = rememberSheetCurve.transform(widget.entrance.value);
      return FractionalTranslation(
        key: const ValueKey('remember-sheet-motion'),
        translation: Offset(0, 1 - visible * (1 - _drag.value)),
        child: child,
      );
    },
    child: SizedBox(
      key: _panel,
      width: double.infinity,
      child: RepaintBoundary(
        child: BottomSheet(
          enableDrag: false,
          showDragHandle: false,
          onClosing: () {},
          builder: (context) => Listener(
            onPointerDown: (_) => _cancelled = false,
            onPointerCancel: (_) {
              _cancelled = true;
              _drag.animateTo(0, curve: Curves.easeOutCubic);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (event) => _update(event.delta.dy),
              onVerticalDragEnd: (event) =>
                  _release(event.primaryVelocity ?? 0),
              onVerticalDragCancel: () =>
                  _drag.animateTo(0, curve: Curves.easeOutCubic),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    key: const ValueKey('remember-sheet-handle'),
                    width: double.infinity,
                    height: 28,
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                  Flexible(child: widget.child),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
