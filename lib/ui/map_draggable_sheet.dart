import 'package:flutter/widgets.dart';

import 'motion_fx.dart';

/// The map panel's three-stop sheet. The list owns the vertical gesture so it
/// can resize the panel at offset zero and scroll normally at full height.
class MapDraggableSheet extends StatefulWidget {
  const MapDraggableSheet({
    super.key,
    required this.minExtent,
    required this.restExtent,
    required this.maxExtent,
    required this.builder,
  });

  final double minExtent;
  final double restExtent;
  final double maxExtent;
  final ScrollableWidgetBuilder builder;

  @override
  State<MapDraggableSheet> createState() => MapDraggableSheetState();
}

class MapDraggableSheetState extends State<MapDraggableSheet>
    with WidgetsBindingObserver {
  late final _extent = ValueNotifier(widget.minExtent);
  late final _scroll = _SheetScrollController(this);
  double _height = 0;
  bool _reduceMotion = false;

  bool get isAttached => _scroll.hasClients;
  double get size => _extent.value.clamp(widget.minExtent, widget.maxExtent);
  _SheetScrollPosition get _position =>
      _scroll.position as _SheetScrollPosition;

  void moveTo(
    double target, {
    required Duration duration,
    required Curve curve,
  }) {
    if (!isAttached) return;
    _position.moveExtentTo(
      target.clamp(widget.minExtent, widget.maxExtent),
      duration,
      curve,
    );
  }

  void _updateExtent(double value, BuildContext notificationContext) {
    final extent = value.clamp(widget.minExtent, widget.maxExtent);
    if (_extent.value == extent) return;
    _extent.value = extent;
    DraggableScrollableNotification(
      extent: extent,
      minExtent: widget.minExtent,
      maxExtent: widget.maxExtent,
      initialExtent: widget.minExtent,
      context: notificationContext,
    ).dispatch(notificationContext);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMotionPreference();
  }

  @override
  void didChangeAccessibilityFeatures() => _updateMotionPreference();

  void _updateMotionPreference() {
    _reduceMotion = motionOff(context);
    final motion = isAttached ? _position.sheetActivity : null;
    if (_reduceMotion && motion != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _reduceMotion &&
            isAttached &&
            identical(_position.sheetActivity, motion)) {
          moveTo(motion.target, duration: Duration.zero, curve: Curves.linear);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _height = constraints.maxHeight;
          return ValueListenableBuilder<double>(
            valueListenable: _extent,
            builder: (context, _, child) => FractionallySizedBox(
              heightFactor: size,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
            child: widget.builder(context, _scroll),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _extent.dispose();
    super.dispose();
  }
}

class _SheetScrollController extends ScrollController {
  _SheetScrollController(this.sheet);

  final MapDraggableSheetState sheet;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _SheetScrollPosition(
      sheet: sheet,
      physics: physics.applyTo(const AlwaysScrollableScrollPhysics()),
      context: context,
      oldPosition: oldPosition,
    );
  }
}

class _SheetScrollPosition extends ScrollPositionWithSingleContext {
  _SheetScrollPosition({
    required this.sheet,
    required super.physics,
    required super.context,
    super.oldPosition,
  });

  final MapDraggableSheetState sheet;
  bool _needsSnap = false;
  double? _heldSheetTarget;
  _SheetActivity? get sheetActivity =>
      activity is _SheetActivity ? activity as _SheetActivity : null;

  @override
  void absorb(ScrollPosition other) {
    super.absorb(other);
    if (other is _SheetScrollPosition) {
      _needsSnap = other._needsSnap;
      _heldSheetTarget = other._heldSheetTarget;
    }
  }

  void setExtent(double size) =>
      sheet._updateExtent(size, context.notificationContext!);

  @override
  ScrollHoldController hold(VoidCallback holdCancelCallback) {
    // A tap pauses the motion, then settles at its original destination.
    _heldSheetTarget ??= sheetActivity?.target;
    return super.hold(holdCancelCallback);
  }

  @override
  void applyUserOffset(double delta) {
    if (_heldSheetTarget != null) {
      _heldSheetTarget = null;
      _needsSnap = true;
    }
    final size = sheet.size;
    final bounds = sheet.widget;
    final canResize = delta < 0
        ? size < bounds.maxExtent
        : size > bounds.minExtent;
    final listOffset = pixels - minScrollExtent;
    if (!canResize || sheet._height <= 0 || (listOffset > 0 && delta < 0)) {
      super.applyUserOffset(delta);
      return;
    }

    if (listOffset != 0) {
      // Spend the first part of the update getting the list back to its
      // leading edge, including the physics of reversing a bounce.
      if (listOffset > 0 || delta < 0) {
        final remaining =
            physics.applyPhysicsToUserOffset(this, delta) - listOffset;
        if (remaining * delta <= 0) {
          super.applyUserOffset(delta);
          return;
        }
        delta = remaining;
      }
      setPixels(minScrollExtent);
    }

    _needsSnap = true;
    setExtent(size - delta / sheet._height);
  }

  @override
  void goBallistic(double velocity) {
    final size = sheet.size;
    final bounds = sheet.widget;
    final heldTarget = _heldSheetTarget;
    _heldSheetTarget = null;
    if (sheet._height <= 0 ||
        (heldTarget == null &&
            (!_needsSnap ||
                pixels > minScrollExtent ||
                (velocity > 0 && size >= bounds.maxExtent) ||
                (velocity < 0 && size <= bounds.minExtent)))) {
      _needsSnap = false;
      super.goBallistic(velocity);
      return;
    }

    if (pixels < minScrollExtent) setPixels(minScrollExtent);
    final tolerance = physics.toleranceFor(this);
    final target = heldTarget ?? _snapTarget(size, velocity, tolerance);
    if (sheet._reduceMotion ||
        (target - size).abs() * sheet._height <= tolerance.distance) {
      _needsSnap = false;
      goIdle();
      setExtent(target);
      return;
    }

    // Critical damping with the release velocity, limited to keep the spring
    // approaching its stop without overshooting (including the outer stops).
    const response = 20.0;
    const spring = SpringDescription(
      mass: 1,
      stiffness: response * response,
      damping: 2 * response,
    );
    final maxSpeed = (target - size).abs() * response;
    final simulation = ScrollSpringSimulation(
      spring,
      size,
      target,
      (velocity / sheet._height).clamp(-maxSpeed, maxSpeed),
      tolerance: Tolerance(
        distance: tolerance.distance / sheet._height,
        velocity: tolerance.velocity / sheet._height,
      ),
    );
    final motion = _startMotion(target);
    motion.run(motion.animation.animateWith(simulation));
  }

  double _snapTarget(double size, double velocity, Tolerance tolerance) {
    final bounds = sheet.widget;
    final rest = bounds.restExtent;
    final lower = size <= rest ? bounds.minExtent : rest;
    final upper = size <= rest ? rest : bounds.maxExtent;
    if (size == lower || size == upper) return size;
    if (velocity.abs() > tolerance.velocity) {
      return velocity < 0 ? lower : upper;
    }
    return size - lower < upper - size ? lower : upper;
  }

  void moveExtentTo(double target, Duration duration, Curve curve) {
    _needsSnap = false;
    _heldSheetTarget = null;
    if (hasContentDimensions && pixels < minScrollExtent) {
      setPixels(minScrollExtent);
    }
    if (sheet._reduceMotion ||
        duration == Duration.zero ||
        target == sheet.size) {
      goIdle();
      setExtent(target);
      return;
    }

    final motion = _startMotion(target);
    motion.run(
      motion.animation.animateTo(target, duration: duration, curve: curve),
    );
  }

  _SheetActivity _startMotion(double target) {
    final motion = _SheetActivity(this, target);
    beginActivity(motion);
    return motion;
  }

  void finishMotion() {
    _needsSnap = false;
    goIdle();
  }
}

/// Lives on the scroll position so a new touch, a programmatic move or a
/// detached list cancels the ticker through the usual ScrollActivity lifecycle.
class _SheetActivity extends ScrollActivity {
  _SheetActivity(_SheetScrollPosition super.delegate, this.target)
    : animation = AnimationController.unbounded(
        vsync: delegate.context.vsync,
        value: delegate.sheet.size,
      ) {
    animation.addListener(_tick);
  }

  final AnimationController animation;
  final double target;
  _SheetScrollPosition get _position => delegate as _SheetScrollPosition;

  void _tick() => _position.setExtent(animation.value);

  void run(TickerFuture motion) {
    motion.then((_) {
      if (_position.sheetActivity == this) _position.finishMotion();
    });
  }

  @override
  bool get shouldIgnorePointer => false;

  @override
  bool get isScrolling => false;

  @override
  double get velocity => animation.velocity * _position.sheet._height;

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }
}
