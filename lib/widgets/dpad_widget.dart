import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

/// Multi-touch / slide-capable PS4 DualShock 4 directional pad.
/// Supports cardinal + diagonal thumb sliding and reflects live incoming DS4 state.
class DpadWidget extends StatefulWidget {
  const DpadWidget({
    super.key,
    required this.up,
    required this.down,
    required this.left,
    required this.right,
    required this.accentColor,
    required this.onDirectionChanged,
    this.size = 136.0,
  });

  final bool up;
  final bool down;
  final bool left;
  final bool right;
  final Color accentColor;
  final void Function(String buttonName, bool pressed) onDirectionChanged;
  final double size;

  @override
  State<DpadWidget> createState() => _DpadWidgetState();
}

class _DpadWidgetState extends State<DpadWidget> {
  final Map<int, Set<String>> _pointerDirections = <int, Set<String>>{};
  Set<String> _activeLocal = <String>{};

  Set<String> _resolveDirections(Offset localPos) {
    final double center = widget.size / 2;
    final double dx = localPos.dx - center;
    final double dy = localPos.dy - center;
    final double distance = math.sqrt(dx * dx + dy * dy);
    if (distance < widget.size * 0.11 || distance > widget.size * 0.62) {
      return <String>{};
    }

    final double angle = math.atan2(dy, dx); // -pi .. pi
    final double deg = angle * 180.0 / math.pi;
    final Set<String> result = <String>{};

    // 8-way directional sectors (45 deg each, 22.5 deg half-width)
    if (deg >= -157.5 && deg <= -22.5) {
      result.add('dpadUp');
    }
    if (deg >= 22.5 && deg <= 157.5) {
      result.add('dpadDown');
    }
    if (deg >= -67.5 && deg <= 67.5) {
      result.add('dpadRight');
    }
    if (deg >= 112.5 || deg <= -112.5) {
      result.add('dpadLeft');
    }
    return result;
  }

  void _recomputeActive() {
    final Set<String> merged = <String>{};
    for (final Set<String> dirs in _pointerDirections.values) {
      merged.addAll(dirs);
    }

    if (merged.length != _activeLocal.length ||
        !merged.containsAll(_activeLocal)) {
      final Set<String> newlyPressed = merged.difference(_activeLocal);
      final Set<String> released = _activeLocal.difference(merged);

      if (newlyPressed.isNotEmpty) {
        HapticFeedback.selectionClick();
      }
      setState(() {
        _activeLocal = merged;
      });
      for (final String btn in released) {
        widget.onDirectionChanged(btn, false);
      }
      for (final String btn in newlyPressed) {
        widget.onDirectionChanged(btn, true);
      }
    }
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointerDirections[event.pointer] = _resolveDirections(event.localPosition);
    _recomputeActive();
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_pointerDirections.containsKey(event.pointer)) {
      _pointerDirections[event.pointer] =
          _resolveDirections(event.localPosition);
      _recomputeActive();
    }
  }

  void _onPointerEnd(int pointer) {
    if (_pointerDirections.remove(pointer) != null) {
      _recomputeActive();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool upActive = widget.up || _activeLocal.contains('dpadUp');
    final bool downActive = widget.down || _activeLocal.contains('dpadDown');
    final bool leftActive = widget.left || _activeLocal.contains('dpadLeft');
    final bool rightActive = widget.right || _activeLocal.contains('dpadRight');

    final double armWidth = widget.size * 0.31;
    final double armLength = widget.size * 0.38;

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: (e) => _onPointerEnd(e.pointer),
      onPointerCancel: (e) => _onPointerEnd(e.pointer),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Recessed circular backing well
            Container(
              width: widget.size * 0.92,
              height: widget.size * 0.92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0E1424),
                border: Border.all(color: Ps4Colors.cardBorder, width: 1.2),
              ),
            ),
            // Center pivot hub
            Container(
              width: armWidth * 0.72,
              height: armWidth * 0.72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF161E33),
                border: Border.all(color: Colors.white.withAlpha(18)),
              ),
            ),
            // UP
            Positioned(
              top: 4,
              child: _DpadCap(
                width: armWidth,
                height: armLength,
                active: upActive,
                accentColor: widget.accentColor,
                icon: Icons.keyboard_arrow_up_rounded,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(10),
                  topRight: Radius.circular(10),
                  bottomLeft: Radius.circular(6),
                  bottomRight: Radius.circular(6),
                ),
              ),
            ),
            // DOWN
            Positioned(
              bottom: 4,
              child: _DpadCap(
                width: armWidth,
                height: armLength,
                active: downActive,
                accentColor: widget.accentColor,
                icon: Icons.keyboard_arrow_down_rounded,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(6),
                  bottomLeft: Radius.circular(10),
                  bottomRight: Radius.circular(10),
                ),
              ),
            ),
            // LEFT
            Positioned(
              left: 4,
              child: _DpadCap(
                width: armLength,
                height: armWidth,
                active: leftActive,
                accentColor: widget.accentColor,
                icon: Icons.keyboard_arrow_left_rounded,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(10),
                  bottomLeft: Radius.circular(10),
                  topRight: Radius.circular(6),
                  bottomRight: Radius.circular(6),
                ),
              ),
            ),
            // RIGHT
            Positioned(
              right: 4,
              child: _DpadCap(
                width: armLength,
                height: armWidth,
                active: rightActive,
                accentColor: widget.accentColor,
                icon: Icons.keyboard_arrow_right_rounded,
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(10),
                  bottomRight: Radius.circular(10),
                  topLeft: Radius.circular(6),
                  bottomLeft: Radius.circular(6),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DpadCap extends StatelessWidget {
  const _DpadCap({
    required this.width,
    required this.height,
    required this.active,
    required this.accentColor,
    required this.icon,
    required this.borderRadius,
  });

  final double width;
  final double height;
  final bool active;
  final Color accentColor;
  final IconData icon;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 70),
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: active
              ? [
                  accentColor.withAlpha(210),
                  accentColor.withAlpha(130),
                ]
              : const [
                  Color(0xFF243150),
                  Color(0xFF172036),
                ],
        ),
        border: Border.all(
          color: active ? Colors.white : const Color(0xFF33446E),
          width: active ? 1.6 : 1.1,
        ),
        boxShadow: [
          if (active)
            BoxShadow(
              color: accentColor.withAlpha(120),
              blurRadius: 12,
              spreadRadius: 1,
            ),
        ],
      ),
      child: Center(
        child: Icon(
          icon,
          size: 22,
          color: active ? Colors.white : Ps4Colors.textSecondary,
        ),
      ),
    );
  }
}
