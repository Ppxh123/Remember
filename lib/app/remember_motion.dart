import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart';

const rememberMotionCurve = Cubic(.2, .78, .25, 1);
const rememberNavigationCurve = Cubic(.2, .8, .25, 1);
const rememberSheetCurve = Cubic(.2, .85, .25, 1);

enum RememberHomeNavigationMotion { standard, followPage, cardZoom }

class _HomeNavigationMotion extends InheritedWidget {
  const _HomeNavigationMotion(this.motion, {required super.child});

  final RememberHomeNavigationMotion motion;

  @override
  bool updateShouldNotify(_HomeNavigationMotion oldWidget) =>
      motion != oldWidget.motion;
}

RememberHomeNavigationMotion rememberHomeNavigationMotionOf(
  BuildContext context,
) =>
    context
        .dependOnInheritedWidgetOfExactType<_HomeNavigationMotion>()
        ?.motion ??
    RememberHomeNavigationMotion.standard;

class RememberListDetailRoute<T> extends MaterialPageRoute<T> {
  RememberListDetailRoute({required super.builder});

  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 280);

  @override
  DelegatedTransitionBuilder get delegatedTransition => _movePreviousPage;

  static Widget _movePreviousPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    bool allowSnapshotting,
    Widget? child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child!;
    return _HomeNavigationMotion(
      RememberHomeNavigationMotion.followPage,
      child: AnimatedBuilder(
        animation: secondaryAnimation,
        child: child,
        builder: (context, child) {
          final progress = rememberMotionCurve.transform(
            secondaryAnimation.value,
          );
          return FractionalTranslation(
            key: const ValueKey('remember-list-push-previous'),
            translation: Offset(-.045 * progress, 0),
            child: Stack(
              fit: StackFit.expand,
              children: [
                child!,
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      key: const ValueKey('remember-list-push-scrim'),
                      color: Colors.black.withValues(alpha: .12 * progress),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _PredictiveBack(
    route: this,
    child: AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = MediaQuery.disableAnimationsOf(context)
            ? 1.0
            : rememberMotionCurve.transform(animation.value);
        return FractionalTranslation(
          key: const ValueKey('remember-list-push-detail'),
          translation: Offset(1 - progress, 0),
          child: child!,
        );
      },
    ),
  );
}

class RememberZoomRoute<T> extends MaterialPageRoute<T> {
  RememberZoomRoute(
    this._source, {
    required super.builder,
    this.homeCard = false,
  });

  RememberZoomRoute.fromDismissedSource(
    this._launchRect, {
    required super.builder,
  }) : _source = null,
       homeCard = false;

  final BuildContext? _source;
  final bool homeCard;
  Rect? _launchRect;
  Rect? _returnRect;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      homeCard ? _cardNavigation : super.delegatedTransition;

  static Widget _cardNavigation(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    bool allowSnapshotting,
    Widget? child,
  ) => _HomeNavigationMotion(
    RememberHomeNavigationMotion.cardZoom,
    child: child!,
  );

  static Rect? captureSource(BuildContext source) =>
      _sourceRect(source, Navigator.maybeOf(source));

  static Rect? _sourceRect(BuildContext? source, NavigatorState? navigator) {
    if (source == null || !source.mounted) return null;
    final button = source.findRenderObject();
    final overlay = navigator?.overlay?.context.findRenderObject();
    if (button is! RenderBox ||
        !button.attached ||
        !button.hasSize ||
        overlay is! RenderBox ||
        !overlay.hasSize) {
      return null;
    }
    final rect = MatrixUtils.transformRect(
      button.getTransformTo(overlay),
      Offset.zero & button.size,
    );
    final viewport = RenderAbstractViewport.maybeOf(button);
    if (viewport != null &&
        !viewport.paintBounds.contains(
          MatrixUtils.transformPoint(
            button.getTransformTo(viewport),
            button.size.center(Offset.zero),
          ),
        )) {
      return null;
    }
    return (Offset.zero & overlay.size).contains(rect.center) ? rect : null;
  }

  @override
  void install() {
    super.install();
    _launchRect ??= _sourceRect(_source, navigator);
  }

  @override
  bool didPop(T? result) {
    _returnRect = _sourceRect(_source, navigator);
    return super.didPop(result);
  }

  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 280);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final fallback = super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      child,
    );
    if (MediaQuery.disableAnimationsOf(context) || _launchRect == null) {
      return fallback;
    }
    return _PredictiveBack(
      route: this,
      child: AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final returning = animation.status == AnimationStatus.reverse;
          final source = returning ? _returnRect : _launchRect;
          final progress = rememberMotionCurve.transform(animation.value);
          return LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              final midpoint = size.center(Offset.zero);
              final fromScale = source == null
                  ? 1.0
                  : (source.shortestSide / size.shortestSide).clamp(.01, 1.0);
              final scale = fromScale + (1 - fromScale) * progress;
              final offset = source == null
                  ? Offset(0, 7 * (1 - progress))
                  : Offset.lerp(
                      source.center - midpoint,
                      Offset.zero,
                      progress,
                    )!;
              return Transform.translate(
                offset: offset,
                child: Transform.scale(
                  key: const ValueKey('remember-zoom-scale'),
                  scale: scale,
                  child: ClipRRect(
                    clipBehavior: source == null || progress == 1
                        ? Clip.none
                        : Clip.antiAlias,
                    borderRadius: BorderRadius.circular(72 * (1 - progress)),
                    child: ColoredBox(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: Opacity(
                        opacity: (progress * 3).clamp(0, 1),
                        child: child,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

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
