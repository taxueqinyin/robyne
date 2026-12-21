import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter/rendering.dart'
    show BoxHitTestEntry, RenderProxyBoxWithHitTestBehavior;
import 'package:flutter/widgets.dart';

/// Lets a mouse wheel or click-drag scroll a horizontal strip.
///
/// Flutter's horizontal `Scrollable` ignores a plain vertical wheel (`dy`) and
/// only starts a drag for touch/stylus by default. On desktop a phone-shaped
/// window therefore looks frozen: neither the wheel nor a mouse drag moves the
/// strip. Wheel deltas are translated onto the strip's axis, and mouse drag
/// gestures are admitted below without changing touch behaviour.
///
/// Set [translateVerticalWheel] to false on home playlist shelves: a wheel
/// then belongs to the surrounding vertical page, while touch swipes and mouse
/// drags still scroll the strip.
class HorizontalWheelScroll extends StatefulWidget {
  const HorizontalWheelScroll({
    super.key,
    required this.builder,
    this.wheelScale = 1.2,
    this.translateVerticalWheel = true,
  });

  /// Builds the strip, and must hand [controller] to its scrollable child.
  final Widget Function(BuildContext context, ScrollController controller)
  builder;

  /// Multiplier applied to wheel deltas.
  final double wheelScale;

  /// Whether a wheel/trackpad may move this strip, or only drag gestures may.
  final bool translateVerticalWheel;

  @override
  State<HorizontalWheelScroll> createState() => _HorizontalWheelScrollState();
}

class _HorizontalWheelScrollState extends State<HorizontalWheelScroll> {
  late final ScrollController _controller = _DragOnlyScrollController(
    allowWheel: widget.translateVerticalWheel,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onWheelSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) {
      return false;
    }
    if (!widget.translateVerticalWheel) {
      // The custom scroll position ignores pointer-scroll deltas, so a wheel
      // is free to reach the surrounding vertical Scrollable.
      return true;
    }
    if (!_controller.hasClients || event.scrollDelta.dy == 0) {
      return false;
    }
    final position = _controller.position;
    final target = (position.pixels + event.scrollDelta.dy * widget.wheelScale)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    _controller.jumpTo(target);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    final dragDevices = <PointerDeviceKind>{
      ...behavior.dragDevices,
      // Mouse is not a drag device by default on desktop-shaped Flutter hosts.
      PointerDeviceKind.mouse,
    };
    return ScrollConfiguration(
      behavior: behavior.copyWith(dragDevices: dragDevices),
      child: _WheelSignalBoundary(
        onSignal: _onWheelSignal,
        child: widget.builder(context, _controller),
      ),
    );
  }
}

/// The strip's position refuses pointer-scroll deltas but permits drags.
class _DragOnlyScrollPosition extends ScrollPositionWithSingleContext {
  _DragOnlyScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  @override
  void pointerScroll(double delta) {}
}

class _DragOnlyScrollController extends ScrollController {
  _DragOnlyScrollController({required this.allowWheel});

  final bool allowWheel;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    if (allowWheel) {
      return super.createScrollPosition(physics, context, oldPosition);
    }
    return _DragOnlyScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

/// Observes wheel signals before descendant scrollables in the hit-test path.
class _WheelSignalBoundary extends SingleChildRenderObjectWidget {
  const _WheelSignalBoundary({required this.onSignal, super.child});

  final bool Function(PointerSignalEvent event) onSignal;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWheelSignalBoundary(onSignal: onSignal);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderWheelSignalBoundary renderObject,
  ) {
    renderObject.onSignal = onSignal;
  }
}

class _RenderWheelSignalBoundary extends RenderProxyBoxWithHitTestBehavior {
  _RenderWheelSignalBoundary({required this.onSignal})
    : super(behavior: HitTestBehavior.translucent);

  bool Function(PointerSignalEvent event) onSignal;

  @override
  void handleEvent(PointerEvent event, covariant BoxHitTestEntry entry) {
    if (event is PointerSignalEvent) {
      onSignal(event);
    }
  }
}
