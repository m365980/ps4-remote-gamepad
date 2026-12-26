import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

/// Interactive 2D DualShock 4 analog thumbstick supporting both local drag
/// dispatch (with automatic spring-back) and live incoming telemetry deflection.
class AnalogStick extends StatefulWidget {
  const AnalogStick({
    super.key,
    required this.label,
    required this.x,
    required this.y,
    required this.pressed,
    required this.accentColor,
    required this.onStickChanged,
    required this.onStickPressed,
    this.size = 122.0,
  });

  final String label;
  final double x;
  final double y;
  final bool pressed;
  final Color accentColor;
  final void Function(double x, double y) onStickChanged;
  final void Function(bool pressed) onStickPressed;
  final double size;

  @override
  State<AnalogStick> createState() => _AnalogStickState();
}

class _AnalogStickState extends State<AnalogStick> {
  bool _isDragging = false;
  double _localX = 0.0;
  double _localY = 0.0;
  bool _wasAtRim = false;

  double get _displayX => _isDragging ? _localX : widget.x.clamp(-1.0, 1.0);
  double get _displayY => _isDragging ? _localY : widget.y.clamp(-1.0, 1.0);

  void _updateFromPosition(Offset localPosition) {
    final double radius = widget.size / 2;
    final double maxTravel = radius * 0.56;
    final double dx = localPosition.dx - radius;
    final double dy = localPosition.dy - radius;
    final double distance = math.sqrt(dx * dx + dy * dy);

    double nx = (dx / maxTravel);
    double ny = (dy / maxTravel);
    final double normMag = math.sqrt(nx * nx + ny * ny);
    if (normMag > 1.0) {
      nx /= normMag;
      ny /= normMag;
      if (!_wasAtRim) {
        _wasAtRim = true;
        HapticFeedback.selectionClick();
      }
    } else if (distance < maxTravel * 0.85) {
      _wasAtRim = false;
    }

    final double roundedX = (nx * 100).roundToDouble() / 100.0;
    final double roundedY = (ny * 100).roundToDouble() / 100.0;

    setState(() {
      _localX = roundedX.clamp(-1.0, 1.0);
      _localY = roundedY.clamp(-1.0, 1.0);
    });
    widget.onStickChanged(_localX, _localY);
  }

  void _handlePanStart(DragStartDetails details) {
    HapticFeedback.lightImpact();
    setState(() {
      _isDragging = true;
    });
    _updateFromPosition(details.localPosition);
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    _updateFromPosition(details.localPosition);
  }

  void _handlePanEnd() {
    setState(() {
      _isDragging = false;
      _localX = 0.0;
      _localY = 0.0;
      _wasAtRim = false;
    });
    widget.onStickChanged(0.0, 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final double radius = widget.size / 2;
    final double maxTravel = radius * 0.56;
    final double knobSize = widget.size * 0.52;
    final double dx = _displayX * maxTravel;
    final double dy = _displayY * maxTravel;
    final double magnitude =
        math.sqrt(_displayX * _displayX + _displayY * _displayY).clamp(0.0, 1.0);
    final bool isActive = _isDragging || widget.pressed || magnitude > 0.06;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: _handlePanStart,
          onPanUpdate: _handlePanUpdate,
          onPanEnd: (_) => _handlePanEnd(),
          onPanCancel: _handlePanEnd,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Outer housing ring + crosshair ticks
                Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      colors: [
                        Color(0xFF0D1322),
                        Color(0xFF172038),
                        Color(0xFF0F1526),
                      ],
                      stops: [0.2, 0.82, 1.0],
                    ),
                    border: Border.all(
                      color: isActive
                          ? widget.accentColor.withAlpha(200)
                          : Ps4Colors.cardBorder,
                      width: isActive ? 2.0 : 1.4,
                    ),
                    boxShadow: [
                      if (isActive)
                        BoxShadow(
                          color: widget.accentColor.withAlpha(65),
                          blurRadius: 16,
                          spreadRadius: 1,
                        ),
                    ],
                  ),
                  child: CustomPaint(
                    painter: _StickGuidePainter(
                      dx: _displayX,
                      dy: _displayY,
                      accentColor: widget.accentColor,
                    ),
                  ),
                ),
                // Concave DualShock 4 thumb cap
                Transform.translate(
                  offset: Offset(dx, dy),
                  child: AnimatedContainer(
                    duration: Duration(milliseconds: _isDragging ? 0 : 90),
                    curve: Curves.easeOutCubic,
                    width: knobSize,
                    height: knobSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        center: const Alignment(-0.2, -0.25),
                        colors: [
                          widget.pressed
                              ? widget.accentColor.withAlpha(190)
                              : const Color(0xFF2D3B5E),
                          const Color(0xFF182136),
                          const Color(0xFF0E1424),
                        ],
                      ),
                      border: Border.all(
                        color: widget.pressed
                            ? Colors.white
                            : (isActive
                                ? widget.accentColor.withAlpha(190)
                                : const Color(0xFF3A4B75)),
                        width: widget.pressed ? 2.2 : 1.6,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(160),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: knobSize * 0.62,
                        height: knobSize * 0.62,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF12192B),
                          border: Border.all(
                            color: Colors.white.withAlpha(24),
                            width: 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            widget.label,
                            style: TextStyle(
                              color: widget.pressed
                                  ? Colors.white
                                  : Ps4Colors.textSecondary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        // Coordinates + tactile L3 / R3 click pill
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Listener(
              onPointerDown: (_) {
                HapticFeedback.mediumImpact();
                widget.onStickPressed(true);
              },
              onPointerUp: (_) => widget.onStickPressed(false),
              onPointerCancel: (_) => widget.onStickPressed(false),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: widget.pressed
                      ? widget.accentColor.withAlpha(70)
                      : Ps4Colors.surfaceControl,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: widget.pressed
                        ? widget.accentColor
                        : Ps4Colors.cardBorder,
                  ),
                ),
                child: Text(
                  '${widget.label} CLICK',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: widget.pressed
                        ? Colors.white
                        : Ps4Colors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${_displayX.toStringAsFixed(2)}, ${_displayY.toStringAsFixed(2)}',
              style: const TextStyle(
                fontSize: 10,
                fontFamily: 'monospace',
                color: Ps4Colors.textMuted,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StickGuidePainter extends CustomPainter {
  const _StickGuidePainter({
    required this.dx,
    required this.dy,
    required this.accentColor,
  });

  final double dx;
  final double dy;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = size.width / 2;

    final Paint axisPaint = Paint()
      ..color = Colors.white.withAlpha(20)
      ..strokeWidth = 1.0;

    canvas.drawLine(
      Offset(center.dx, 10),
      Offset(center.dx, size.height - 10),
      axisPaint,
    );
    canvas.drawLine(
      Offset(10, center.dy),
      Offset(size.width - 10, center.dy),
      axisPaint,
    );

    final Paint ringPaint = Paint()
      ..color = Colors.white.withAlpha(18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, radius * 0.56, ringPaint);

    if (dx.abs() > 0.02 || dy.abs() > 0.02) {
      final Offset target = Offset(
        center.dx + dx * radius * 0.56,
        center.dy + dy * radius * 0.56,
      );
      final Paint vectorPaint = Paint()
        ..color = accentColor.withAlpha(170)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(center, target, vectorPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _StickGuidePainter oldDelegate) {
    return oldDelegate.dx != dx ||
        oldDelegate.dy != dy ||
        oldDelegate.accentColor != accentColor;
  }
}
