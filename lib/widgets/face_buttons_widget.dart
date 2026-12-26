import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

enum _PsSymbol { triangle, circle, cross, square }

/// Iconic PlayStation DualShock 4 face buttons cluster (Triangle, Circle, Cross, Square)
/// with simultaneous multi-touch press handling and vector symbol rendering.
class FaceButtonsWidget extends StatelessWidget {
  const FaceButtonsWidget({
    super.key,
    required this.triangle,
    required this.circle,
    required this.cross,
    required this.square,
    required this.onButtonChanged,
    this.size = 140.0,
  });

  final bool triangle;
  final bool circle;
  final bool cross;
  final bool square;
  final void Function(String buttonName, bool pressed) onButtonChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final double btnSize = size * 0.34;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.92,
            height: size * 0.92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF0E1424),
              border: Border.all(color: Ps4Colors.cardBorder, width: 1.2),
            ),
          ),
          // Triangle (Top)
          Positioned(
            top: 4,
            child: _PsFaceButton(
              buttonName: 'triangle',
              symbol: _PsSymbol.triangle,
              accentColor: Ps4Colors.triangleGreen,
              pressed: triangle,
              size: btnSize,
              onChanged: onButtonChanged,
            ),
          ),
          // Circle (Right)
          Positioned(
            right: 4,
            child: _PsFaceButton(
              buttonName: 'circle',
              symbol: _PsSymbol.circle,
              accentColor: Ps4Colors.circleRed,
              pressed: circle,
              size: btnSize,
              onChanged: onButtonChanged,
            ),
          ),
          // Cross (Bottom)
          Positioned(
            bottom: 4,
            child: _PsFaceButton(
              buttonName: 'cross',
              symbol: _PsSymbol.cross,
              accentColor: Ps4Colors.crossBlue,
              pressed: cross,
              size: btnSize,
              onChanged: onButtonChanged,
            ),
          ),
          // Square (Left)
          Positioned(
            left: 4,
            child: _PsFaceButton(
              buttonName: 'square',
              symbol: _PsSymbol.square,
              accentColor: Ps4Colors.squarePink,
              pressed: square,
              size: btnSize,
              onChanged: onButtonChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _PsFaceButton extends StatefulWidget {
  const _PsFaceButton({
    required this.buttonName,
    required this.symbol,
    required this.accentColor,
    required this.pressed,
    required this.size,
    required this.onChanged,
  });

  final String buttonName;
  final _PsSymbol symbol;
  final Color accentColor;
  final bool pressed;
  final double size;
  final void Function(String buttonName, bool pressed) onChanged;

  @override
  State<_PsFaceButton> createState() => _PsFaceButtonState();
}

class _PsFaceButtonState extends State<_PsFaceButton> {
  final Set<int> _activePointers = <int>{};

  bool get _isPressed => widget.pressed || _activePointers.isNotEmpty;

  void _handleDown(PointerDownEvent event) {
    final bool wasEmpty = _activePointers.isEmpty;
    setState(() {
      _activePointers.add(event.pointer);
    });
    if (wasEmpty) {
      HapticFeedback.lightImpact();
      widget.onChanged(widget.buttonName, true);
    }
  }

  void _handleUp(int pointer) {
    if (_activePointers.contains(pointer)) {
      setState(() {
        _activePointers.remove(pointer);
      });
      if (_activePointers.isEmpty) {
        widget.onChanged(widget.buttonName, false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool active = _isPressed;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _handleDown,
      onPointerUp: (e) => _handleUp(e.pointer),
      onPointerCancel: (e) => _handleUp(e.pointer),
      child: AnimatedScale(
        scale: active ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 65),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.25, -0.3),
              colors: active
                  ? [
                      widget.accentColor.withAlpha(220),
                      widget.accentColor.withAlpha(115),
                    ]
                  : const [
                      Color(0xFF263354),
                      Color(0xFF151D31),
                    ],
            ),
            border: Border.all(
              color: active ? Colors.white : widget.accentColor.withAlpha(145),
              width: active ? 2.0 : 1.4,
            ),
            boxShadow: [
              if (active)
                BoxShadow(
                  color: widget.accentColor.withAlpha(140),
                  blurRadius: 14,
                  spreadRadius: 1,
                )
              else
                BoxShadow(
                  color: Colors.black.withAlpha(130),
                  blurRadius: 5,
                  offset: const Offset(0, 3),
                ),
            ],
          ),
          child: CustomPaint(
            painter: _PsSymbolPainter(
              symbol: widget.symbol,
              color: active ? Colors.white : widget.accentColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _PsSymbolPainter extends CustomPainter {
  const _PsSymbolPainter({
    required this.symbol,
    required this.color,
  });

  final _PsSymbol symbol;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Offset c = Offset(size.width / 2, size.height / 2);
    final double r = size.width * 0.23;

    switch (symbol) {
      case _PsSymbol.triangle:
        final Path path = Path()
          ..moveTo(c.dx, c.dy - r * 1.05)
          ..lineTo(c.dx + r * 1.02, c.dy + r * 0.82)
          ..lineTo(c.dx - r * 1.02, c.dy + r * 0.82)
          ..close();
        canvas.drawPath(path, paint);
      case _PsSymbol.circle:
        canvas.drawCircle(c, r * 0.95, paint);
      case _PsSymbol.cross:
        final double d = r * 0.82;
        canvas.drawLine(Offset(c.dx - d, c.dy - d), Offset(c.dx + d, c.dy + d), paint);
        canvas.drawLine(Offset(c.dx + d, c.dy - d), Offset(c.dx - d, c.dy + d), paint);
      case _PsSymbol.square:
        final Rect rect = Rect.fromCenter(
          center: c,
          width: r * 1.72,
          height: r * 1.72,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2.0)),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _PsSymbolPainter oldDelegate) {
    return oldDelegate.symbol != symbol || oldDelegate.color != color;
  }
}
