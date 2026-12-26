import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';
import 'package:ps4_remote_gamepad/services/controller_connection_service.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';
import 'package:ps4_remote_gamepad/widgets/analog_stick.dart';
import 'package:ps4_remote_gamepad/widgets/dpad_widget.dart';
import 'package:ps4_remote_gamepad/widgets/face_buttons_widget.dart';
import 'package:ps4_remote_gamepad/widgets/shoulder_triggers_bar.dart';
import 'package:ps4_remote_gamepad/widgets/touchpad_surface.dart';

/// Full interactive DualShock 4 virtual controller & live physical telemetry mirror.
/// Multi-touch capable across every button, analog stick, trigger, and touchpad.
class DualShockPad extends StatelessWidget {
  const DualShockPad({
    super.key,
    required this.service,
  });

  final ControllerConnectionService service;

  List<String> _activeButtonLabels(Ds4Buttons b) {
    final List<String> active = <String>[];
    if (b.triangle) active.add('△');
    if (b.circle) active.add('○');
    if (b.cross) active.add('×');
    if (b.square) active.add('□');
    if (b.dpadUp) active.add('UP');
    if (b.dpadDown) active.add('DOWN');
    if (b.dpadLeft) active.add('LEFT');
    if (b.dpadRight) active.add('RIGHT');
    if (b.l1) active.add('L1');
    if (b.r1) active.add('R1');
    if (b.l2Btn) active.add('L2');
    if (b.r2Btn) active.add('R2');
    if (b.l3) active.add('L3');
    if (b.r3) active.add('R3');
    if (b.share) active.add('SHARE');
    if (b.options) active.add('OPTIONS');
    if (b.ps) active.add('PS');
    if (b.touchpadClick) active.add('TOUCH');
    return active;
  }

  @override
  Widget build(BuildContext context) {
    final Ds4State state = service.state;
    final Ds4Feedback feedback = service.feedback;
    final Color glowColor = Ps4Colors.effectiveGlow(
      feedback.lightbarR,
      feedback.lightbarG,
      feedback.lightbarB,
    );
    final List<String> pressedList = _activeButtonLabels(state.buttons);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF172038),
            Color(0xFF111728),
            Color(0xFF0D1220),
          ],
        ),
        border: Border.all(
          color: glowColor.withAlpha(110),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: glowColor.withAlpha(42),
            blurRadius: 28,
            spreadRadius: 1,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Glowing DualShock 4 front lightbar prism + IMU & source bar
            _LightbarTelemetryStrip(
              state: state,
              feedback: feedback,
              glowColor: glowColor,
            ),
            const SizedBox(height: 12),
            // L1 / R1 / L2 / R2 shoulders & analog pressure bars
            ShoulderTriggersBar(
              l1: state.buttons.l1,
              r1: state.buttons.r1,
              l2Btn: state.buttons.l2Btn,
              r2Btn: state.buttons.r2Btn,
              l2: state.axes.l2,
              r2: state.axes.r2,
              accentColor: glowColor,
              onButtonChanged: service.setButton,
              onTriggersChanged: ({double? l2, double? r2}) =>
                  service.setTriggers(l2: l2, r2: r2),
            ),
            const SizedBox(height: 14),
            // Responsive main DualShock 4 faceplate
            LayoutBuilder(
              builder: (context, constraints) {
                final bool compact = constraints.maxWidth < 470;
                if (compact) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Share + Touchpad + Options row
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _CapsuleSystemButton(
                            label: 'SHARE',
                            buttonName: 'share',
                            pressed: state.buttons.share,
                            accentColor: glowColor,
                            onChanged: service.setButton,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TouchpadSurface(
                              touchpad: state.touchpad,
                              clicked: state.buttons.touchpadClick,
                              lightbarColor: glowColor,
                              onTouchChanged: service.setTouchpad,
                              onTouchpadClick: (pressed) =>
                                  service.setButton('touchpadClick', pressed),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _CapsuleSystemButton(
                            label: 'OPTIONS',
                            buttonName: 'options',
                            pressed: state.buttons.options,
                            accentColor: glowColor,
                            onChanged: service.setButton,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // D-Pad + Face Buttons row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          DpadWidget(
                            up: state.buttons.dpadUp,
                            down: state.buttons.dpadDown,
                            left: state.buttons.dpadLeft,
                            right: state.buttons.dpadRight,
                            accentColor: glowColor,
                            size: 128,
                            onDirectionChanged: service.setButton,
                          ),
                          FaceButtonsWidget(
                            triangle: state.buttons.triangle,
                            circle: state.buttons.circle,
                            cross: state.buttons.cross,
                            square: state.buttons.square,
                            size: 132,
                            onButtonChanged: service.setButton,
                          ),
                        ],
                      ),
                    ],
                  );
                }

                // Wide ergonomic DualShock 4 layout
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: _CapsuleSystemButton(
                            label: 'SHARE',
                            buttonName: 'share',
                            pressed: state.buttons.share,
                            accentColor: glowColor,
                            onChanged: service.setButton,
                          ),
                        ),
                        const SizedBox(height: 8),
                        DpadWidget(
                          up: state.buttons.dpadUp,
                          down: state.buttons.dpadDown,
                          left: state.buttons.dpadLeft,
                          right: state.buttons.dpadRight,
                          accentColor: glowColor,
                          size: 138,
                          onDirectionChanged: service.setButton,
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TouchpadSurface(
                        touchpad: state.touchpad,
                        clicked: state.buttons.touchpadClick,
                        lightbarColor: glowColor,
                        onTouchChanged: service.setTouchpad,
                        onTouchpadClick: (pressed) =>
                            service.setButton('touchpadClick', pressed),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _CapsuleSystemButton(
                            label: 'OPTIONS',
                            buttonName: 'options',
                            pressed: state.buttons.options,
                            accentColor: glowColor,
                            onChanged: service.setButton,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FaceButtonsWidget(
                          triangle: state.buttons.triangle,
                          circle: state.buttons.circle,
                          cross: state.buttons.cross,
                          square: state.buttons.square,
                          size: 140,
                          onButtonChanged: service.setButton,
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            // Symmetrical DualShock 4 Left Stick + PS Home Button + Right Stick
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Center(
                    child: AnalogStick(
                      label: 'L3',
                      x: state.axes.leftStickX,
                      y: state.axes.leftStickY,
                      pressed: state.buttons.l3,
                      accentColor: glowColor,
                      size: 118,
                      onStickChanged: service.setLeftStick,
                      onStickPressed: (pressed) =>
                          service.setButton('l3', pressed),
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _SpeakerGrille(),
                    const SizedBox(height: 10),
                    _PsHomeButton(
                      pressed: state.buttons.ps,
                      accentColor: glowColor,
                      onChanged: (pressed) => service.setButton('ps', pressed),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'EXT •🎧',
                      style: TextStyle(
                        fontSize: 9,
                        letterSpacing: 0.8,
                        color: Ps4Colors.textMuted,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: AnalogStick(
                      label: 'R3',
                      x: state.axes.rightStickX,
                      y: state.axes.rightStickY,
                      pressed: state.buttons.r3,
                      accentColor: glowColor,
                      size: 118,
                      onStickChanged: service.setRightStick,
                      onStickPressed: (pressed) =>
                          service.setButton('r3', pressed),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Live active inputs & IMU sensor readout bar
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0C101C),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Ps4Colors.cardBorder),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bolt_rounded,
                        size: 14,
                        color: pressedList.isNotEmpty
                            ? glowColor
                            : Ps4Colors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        pressedList.isEmpty
                            ? 'INPUTS: NEUTRAL'
                            : 'ACTIVE: ${pressedList.join(' + ')}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: pressedList.isNotEmpty
                              ? Colors.white
                              : Ps4Colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'IMU G(${state.imu.gyroX.toStringAsFixed(1)}, '
                    '${state.imu.gyroY.toStringAsFixed(1)}, '
                    '${state.imu.gyroZ.toStringAsFixed(1)}) '
                    'A(${state.imu.accelX.toStringAsFixed(2)}, '
                    '${state.imu.accelY.toStringAsFixed(2)}, '
                    '${state.imu.accelZ.toStringAsFixed(2)})',
                    style: const TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: Ps4Colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LightbarTelemetryStrip extends StatelessWidget {
  const _LightbarTelemetryStrip({
    required this.state,
    required this.feedback,
    required this.glowColor,
  });

  final Ds4State state;
  final Ds4Feedback feedback;
  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    final Color rawLightbar = Ps4Colors.fromLightbar(
      feedback.lightbarR,
      feedback.lightbarG,
      feedback.lightbarB,
    );
    final bool hasRumble =
        feedback.rumbleWeak > 0 || feedback.rumbleStrong > 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Sculpted glowing lightbar trapezoid strip
        Container(
          height: 8,
          width: 190,
          decoration: BoxDecoration(
            color: rawLightbar,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: glowColor.withAlpha(200),
                blurRadius: 16,
                spreadRadius: 2,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            _TelemetryChip(
              icon: Icons.gamepad_rounded,
              label: 'SRC: ${state.source.toUpperCase()}',
              color: glowColor,
            ),
            _TelemetryChip(
              icon: Icons.palette_rounded,
              label:
                  'RGB(${feedback.lightbarR}, ${feedback.lightbarG}, ${feedback.lightbarB})',
              color: glowColor,
            ),
            if (hasRumble)
              _TelemetryChip(
                icon: Icons.vibration_rounded,
                label:
                    'RUMBLE W:${feedback.rumbleWeak} S:${feedback.rumbleStrong}',
                color: Ps4Colors.systemAccent,
              ),
          ],
        ),
      ],
    );
  }
}

class _TelemetryChip extends StatelessWidget {
  const _TelemetryChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1424),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              color: Ps4Colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CapsuleSystemButton extends StatefulWidget {
  const _CapsuleSystemButton({
    required this.label,
    required this.buttonName,
    required this.pressed,
    required this.accentColor,
    required this.onChanged,
  });

  final String label;
  final String buttonName;
  final bool pressed;
  final Color accentColor;
  final void Function(String buttonName, bool pressed) onChanged;

  @override
  State<_CapsuleSystemButton> createState() => _CapsuleSystemButtonState();
}

class _CapsuleSystemButtonState extends State<_CapsuleSystemButton> {
  bool _localPressed = false;

  @override
  Widget build(BuildContext context) {
    final bool active = widget.pressed || _localPressed;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        HapticFeedback.selectionClick();
        setState(() => _localPressed = true);
        widget.onChanged(widget.buttonName, true);
      },
      onPointerUp: (_) {
        setState(() => _localPressed = false);
        widget.onChanged(widget.buttonName, false);
      },
      onPointerCancel: (_) {
        setState(() => _localPressed = false);
        widget.onChanged(widget.buttonName, false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? widget.accentColor.withAlpha(180)
              : Ps4Colors.surfaceControl,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? Colors.white : Ps4Colors.cardBorder,
          ),
          boxShadow: [
            if (active)
              BoxShadow(
                color: widget.accentColor.withAlpha(120),
                blurRadius: 10,
              ),
          ],
        ),
        child: Text(
          widget.label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: active ? Colors.white : Ps4Colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PsHomeButton extends StatefulWidget {
  const _PsHomeButton({
    required this.pressed,
    required this.accentColor,
    required this.onChanged,
  });

  final bool pressed;
  final Color accentColor;
  final ValueChanged<bool> onChanged;

  @override
  State<_PsHomeButton> createState() => _PsHomeButtonState();
}

class _PsHomeButtonState extends State<_PsHomeButton> {
  bool _localPressed = false;

  @override
  Widget build(BuildContext context) {
    final bool active = widget.pressed || _localPressed;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        HapticFeedback.heavyImpact();
        setState(() => _localPressed = true);
        widget.onChanged(true);
      },
      onPointerUp: (_) {
        setState(() => _localPressed = false);
        widget.onChanged(false);
      },
      onPointerCancel: (_) {
        setState(() => _localPressed = false);
        widget.onChanged(false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: active
                ? [
                    widget.accentColor,
                    Ps4Colors.psBlue,
                  ]
                : const [
                    Color(0xFF232E4D),
                    Color(0xFF101729),
                  ],
          ),
          border: Border.all(
            color: active ? Colors.white : widget.accentColor.withAlpha(160),
            width: active ? 2.2 : 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: widget.accentColor.withAlpha(active ? 180 : 65),
              blurRadius: active ? 16 : 8,
              spreadRadius: active ? 2 : 0,
            ),
          ],
        ),
        child: const Center(
          child: Text(
            'PS',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeakerGrille extends StatelessWidget {
  const _SpeakerGrille();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List<Widget>.generate(2, (row) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List<Widget>.generate(6, (col) {
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: 3,
                height: 3,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withAlpha(38),
                ),
              );
            }),
          ),
        );
      }),
    );
  }
}
