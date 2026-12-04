import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const rememberMotionCurve = Cubic(.2, .78, .25, 1);
const rememberNavigationCurve = Cubic(.2, .8, .25, 1);
const rememberSheetCurve = Cubic(.2, .85, .25, 1);

class RememberAndroidTransitions extends PageTransitionsBuilder {
  const RememberAndroidTransitions({this.fadeOnly = false});

  final bool fadeOnly;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _PredictiveBack(
    route: route,
    child: AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = MediaQuery.disableAnimationsOf(context)
            ? 1.0
            : const Interval(
                0,
                .9,
                curve: rememberMotionCurve,
              ).transform(animation.value);
        return Transform.translate(
          key: const ValueKey('remember-route-motion'),
          offset: Offset(0, fadeOnly ? 0 : 7 * (1 - progress)),
          child: Opacity(
            opacity: fadeOnly ? progress : 1,
            child: fadeOnly || route.isFirst || progress == 1
                ? child
                : ClipRect(
                    clipper: _RouteBottomClip(
                      92 *
                          (1 -
                              rememberNavigationCurve.transform(
                                animation.value,
                              )),
                    ),
                    child: child,
                  ),
          ),
        );
      },
    ),
  );
}

class _RouteBottomClip extends CustomClipper<Rect> {
  const _RouteBottomClip(this.inset);

  final double inset;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    0,
    size.width,
    (size.height - inset).clamp(0, size.height),
  );

  @override
  bool shouldReclip(_RouteBottomClip oldClipper) => oldClipper.inset != inset;
}

class _PredictiveBack extends StatefulWidget {
  const _PredictiveBack({required this.route, required this.child});

  final PageRoute<dynamic> route;
  final Widget child;

  @override
  State<_PredictiveBack> createState() => _PredictiveBackState();
}

class _PredictiveBackState extends State<_PredictiveBack>
    with WidgetsBindingObserver {
  NavigatorState? _gestureNavigator;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent event) {
    final route = widget.route;
    if (event.isButtonEvent ||
        _gestureNavigator != null ||
        !route.isCurrent ||
        !route.popGestureEnabled) {
      return false;
    }
    _gestureNavigator = route.navigator;
    return _gestureNavigator != null;
  }

  @override
  void handleCancelBackGesture() => _gestureNavigator = null;

  @override
  void handleCommitBackGesture() {
    final navigator = _gestureNavigator;
    _gestureNavigator = null;
    if (navigator != null && navigator.mounted && widget.route.isCurrent) {
      unawaited(navigator.maybePop());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

final _toasts = Expando<OverlayEntry>();

void dismissRememberToast(BuildContext context) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final entry = _toasts[overlay];
  if (entry == null) return;
  _toasts[overlay] = null;
  entry.remove();
  entry.dispose();
}

void showRememberToast(BuildContext context, String message) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null || !overlay.mounted) return;
  final theme = Theme.of(context);
  final hasNavigation = ModalRoute.of(context)?.isFirst ?? false;
  dismissRememberToast(context);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Theme(
      data: theme,
      child: _RememberToast(
        message: message,
        hasNavigation: hasNavigation,
        onDismissed: () {
          if (_toasts[overlay] != entry) return;
          _toasts[overlay] = null;
          entry.remove();
          entry.dispose();
        },
      ),
    ),
  );
  _toasts[overlay] = entry;
  overlay.insert(entry);
}

class _RememberToast extends StatefulWidget {
  const _RememberToast({
    required this.message,
    required this.hasNavigation,
    required this.onDismissed,
  });

  final String message;
  final bool hasNavigation;
  final VoidCallback onDismissed;

  @override
  State<_RememberToast> createState() => _RememberToastState();
}

class _RememberToastState extends State<_RememberToast>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(vsync: this);
  Timer? _hold;
  bool _started = false;
  bool _closing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animation.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 250);
    if (_started) return;
    _started = true;
    _animation.addStatusListener(_updateStatus);
    _animation.forward();
  }

  void _updateStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _hold = Timer(const Duration(milliseconds: 2300), () {
        _closing = true;
        _animation.reverse();
      });
    } else if (status == AnimationStatus.dismissed && _closing) {
      widget.onDismissed();
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Positioned(
      left: 20,
      right: 20,
      bottom: keyboard > 0
          ? keyboard + 16
          : MediaQuery.paddingOf(context).bottom +
                (widget.hasNavigation ? 88 : 78),
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _animation,
          builder: (context, child) {
            final progress = rememberMotionCurve.transform(_animation.value);
            return Opacity(
              key: const ValueKey('remember-toast-opacity'),
              opacity: progress,
              child: Transform.translate(
                offset: Offset(0, 12 * (1 - progress)),
                child: child,
              ),
            );
          },
          child: Center(
            child: Semantics(
              liveRegion: true,
              child: Material(
                color: colors.inverseSurface,
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  child: Text(
                    widget.message,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onInverseSurface),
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
