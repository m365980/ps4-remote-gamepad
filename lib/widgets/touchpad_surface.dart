import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

/// Interactive DualShock 4 capacitive touchpad (1920 x 942 resolution)
/// with glowing v2 top lightbar strip, live multi-point touch tracking,
/// and physical touchpad click button.
class TouchpadSurface extends StatefulWidget {
  const TouchpadSurface({
    super.key,
    required this.touchpad,
    required this.clicked,
    required this.lightbarColor,
    required this.onTouchChanged,
    required this.onTouchpadClick,
  });

  static const int ds4Width = 1920;
  static const int ds4Height = 942;

  final Ds4Touchpad touchpad;
  final bool clicked;
  final Color lightbarColor;
  final void Function({required bool active, required int x, required int y})
      onTouchChanged;
  final void Function(bool pressed) onTouchpadClick;

  @override
  State<TouchpadSurface> createState() => _TouchpadSurfaceState();
}

class _TouchpadSurfaceState extends State<TouchpadSurface> {
  final Map<int, Offset> _localPointers = <int, Offset>{};
  bool _localClickPressed = false;

  (int, int) _mapToDs4(Offset localPos, Size size) {
    final double nx =
        (localPos.dx / (size.width <= 0 ? 1 : size.width)).clamp(0.0, 1.0);
    final double ny =
        (localPos.dy / (size.height <= 0 ? 1 : size.height)).clamp(0.0, 1.0);
    final int x = (nx * (TouchpadSurface.ds4Width - 1)).round();
    final int y = (ny * (TouchpadSurface.ds4Height - 1)).round();
    return (x, y);
  }

  void _dispatchPrimaryTouch(Size size) {
    if (_localPointers.isEmpty) {
      widget.onTouchChanged(active: false, x: 0, y: 0);
      return;
    }
    final Offset primary = _localPointers.values.first;
    final (int x, int y) = _mapToDs4(primary, size);
    widget.onTouchChanged(active: true, x: x, y: y);
  }

  @override
  Widget build(BuildContext context) {
    final bool isClicked = widget.clicked || _localClickPressed;
    final bool hasAnyTouch = _localPointers.isNotEmpty ||
        widget.touchpad.touch1Active ||
        widget.touchpad.touch2Active;

    int? hudX;
    int? hudY;
    if (widget.touchpad.touch1Active) {
      hudX = widget.touchpad.touch1X;
      hudY = widget.touchpad.touch1Y;
    } else if (widget.touchpad.touch2Active) {
      hudX = widget.touchpad.touch2X;
      hudY = widget.touchpad.touch2Y;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final double width =
                constraints.maxWidth.isFinite ? constraints.maxWidth : 230.0;
            final double height = (width * 0.49).clamp(88.0, 126.0);
            final Size padSize = Size(width, height);

            if (_localPointers.isNotEmpty) {
              final (int lx, int ly) =
                  _mapToDs4(_localPointers.values.first, padSize);
              hudX = lx;
              hudY = ly;
            }

            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) {
                HapticFeedback.selectionClick();
                setState(() {
                  _localPointers[event.pointer] = event.localPosition;
                });
                _dispatchPrimaryTouch(padSize);
              },
              onPointerMove: (event) {
                if (_localPointers.containsKey(event.pointer)) {
                  setState(() {
                    _localPointers[event.pointer] = event.localPosition;
                  });
                  _dispatchPrimaryTouch(padSize);
                }
              },
              onPointerUp: (event) {
                setState(() {
                  _localPointers.remove(event.pointer);
                });
                _dispatchPrimaryTouch(padSize);
              },
              onPointerCancel: (event) {
                setState(() {
                  _localPointers.remove(event.pointer);
                });
                _dispatchPrimaryTouch(padSize);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 80),
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: isClicked
                      ? const Color(0xFF1F2B47)
                      : const Color(0xFF131A2C),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(10),
                    topRight: Radius.circular(10),
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                  ),
                  border: Border.all(
                    color: hasAnyTouch || isClicked
                        ? widget.lightbarColor.withAlpha(220)
                        : Ps4Colors.cardBorder,
                    width: hasAnyTouch || isClicked ? 1.8 : 1.2,
                  ),
                  boxShadow: [
                    if (hasAnyTouch || isClicked)
                      BoxShadow(
                        color: widget.lightbarColor.withAlpha(80),
                        blurRadius: 16,
                        spreadRadius: 1,
                      ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(9),
                    topRight: Radius.circular(9),
                    bottomLeft: Radius.circular(15),
                    bottomRight: Radius.circular(15),
                  ),
                  child: Stack(
                    children: [
                      // Micro-dot grid + active touch indicators
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TouchpadPainter(
                            touchpad: widget.touchpad,
                            localPointers: _localPointers.values.toList(),
                            lightbarColor: widget.lightbarColor,
                          ),
                        ),
                      ),
                      // DualShock 4 v2 top lightbar slit
                      Positioned(
                        top: 5,
                        left: width * 0.16,
                        right: width * 0.16,
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: widget.lightbarColor,
                            borderRadius: BorderRadius.circular(4),
                            boxShadow: [
                              BoxShadow(
                                color: widget.lightbarColor.withAlpha(210),
                                blurRadius: 10,
                                spreadRadius: 1.5,
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Label & live coordinate HUD
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 7,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'TOUCHPAD 1920×942',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.7,
                                color: Ps4Colors.textMuted.withAlpha(215),
                              ),
                            ),
                            Text(
                              hudX != null && hudY != null
                                  ? '($hudX, $hudY)'
                                  : 'IDLE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'monospace',
                                color: hudX != null
                                    ? widget.lightbarColor
                                    : Ps4Colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        // Dedicated physical touchpad click bar
        Listener(
          onPointerDown: (_) {
            HapticFeedback.mediumImpact();
            setState(() => _localClickPressed = true);
            widget.onTouchpadClick(true);
          },
          onPointerUp: (_) {
            setState(() => _localClickPressed = false);
            widget.onTouchpadClick(false);
          },
          onPointerCancel: (_) {
            setState(() => _localClickPressed = false);
            widget.onTouchpadClick(false);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: isClicked
                  ? widget.lightbarColor.withAlpha(75)
                  : Ps4Colors.surfaceControl,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isClicked ? widget.lightbarColor : Ps4Colors.cardBorder,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.touch_app_rounded,
                  size: 12,
                  color: isClicked ? Colors.white : Ps4Colors.textSecondary,
                ),
                const SizedBox(width: 5),
                Text(
                  'TOUCH CLICK',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: isClicked ? Colors.white : Ps4Colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TouchpadPainter extends CustomPainter {
  const _TouchpadPainter({
    required this.touchpad,
    required this.localPointers,
    required this.lightbarColor,
  });

  final Ds4Touchpad touchpad;
  final List<Offset> localPointers;
  final Color lightbarColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint dotPaint = Paint()
      ..color = Colors.white.withAlpha(24)
      ..style = PaintingStyle.fill;

    const double step = 14.0;
    for (double y = 16; y < size.height - 18; y += step) {
      for (double x = 14; x < size.width - 10; x += step) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    void drawTouchPoint(Offset pos, Color color) {
      final Paint glow = Paint()
        ..color = color.withAlpha(70)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(pos, 18, glow);

      final Paint ring = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(pos, 10, ring);

      final Paint core = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;
      canvas.drawCircle(pos, 3.2, core);

      final Paint crosshair = Paint()
        ..color = color.withAlpha(90)
        ..strokeWidth = 1.0;
      canvas.drawLine(Offset(0, pos.dy), Offset(size.width, pos.dy), crosshair);
      canvas.drawLine(
          Offset(pos.dx, 0), Offset(pos.dx, size.height), crosshair);
    }

    if (localPointers.isNotEmpty) {
      for (int i = 0; i < localPointers.length; i++) {
        final Offset p = Offset(
          localPointers[i].dx.clamp(0.0, size.width),
          localPointers[i].dy.clamp(0.0, size.height),
        );
        drawTouchPoint(
          p,
          i == 0 ? lightbarColor : Ps4Colors.triangleGreen,
        );
      }
    } else {
      if (touchpad.touch1Active) {
        final Offset p1 = Offset(
          (touchpad.touch1X / (TouchpadSurface.ds4Width - 1)) * size.width,
          (touchpad.touch1Y / (TouchpadSurface.ds4Height - 1)) * size.height,
        );
        drawTouchPoint(p1, lightbarColor);
      }
      if (touchpad.touch2Active) {
        final Offset p2 = Offset(
          (touchpad.touch2X / (TouchpadSurface.ds4Width - 1)) * size.width,
          (touchpad.touch2Y / (TouchpadSurface.ds4Height - 1)) * size.height,
        );
        drawTouchPoint(p2, Ps4Colors.triangleGreen);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TouchpadPainter oldDelegate) {
    return oldDelegate.touchpad != touchpad ||
        oldDelegate.lightbarColor != lightbarColor ||
        oldDelegate.localPointers.length != localPointers.length ||
        oldDelegate.localPointers != localPointers;
  }
}
