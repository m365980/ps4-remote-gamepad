import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

/// Top shoulder bumpers (L1 / R1) and proportional analog triggers (L2 / R2)
/// supporting multi-touch button hold, proportional pressure drag, and live DS4 telemetry.
class ShoulderTriggersBar extends StatelessWidget {
  const ShoulderTriggersBar({
    super.key,
    required this.l1,
    required this.r1,
    required this.l2Btn,
    required this.r2Btn,
    required this.l2,
    required this.r2,
    required this.accentColor,
    required this.onButtonChanged,
    required this.onTriggersChanged,
  });

  final bool l1;
  final bool r1;
  final bool l2Btn;
  final bool r2Btn;
  final double l2;
  final double r2;
  final Color accentColor;
  final void Function(String buttonName, bool pressed) onButtonChanged;
  final void Function({double? l2, double? r2}) onTriggersChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _TriggerCluster(
            bumperLabel: 'L1',
            bumperName: 'l1',
            bumperPressed: l1,
            triggerLabel: 'L2',
            triggerBtnName: 'l2Btn',
            triggerBtnPressed: l2Btn,
            pressure: l2,
            accentColor: accentColor,
            alignRight: false,
            onButtonChanged: onButtonChanged,
            onPressureChanged: (value) => onTriggersChanged(l2: value),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: _TriggerCluster(
            bumperLabel: 'R1',
            bumperName: 'r1',
            bumperPressed: r1,
            triggerLabel: 'R2',
            triggerBtnName: 'r2Btn',
            triggerBtnPressed: r2Btn,
            pressure: r2,
            accentColor: accentColor,
            alignRight: true,
            onButtonChanged: onButtonChanged,
            onPressureChanged: (value) => onTriggersChanged(r2: value),
          ),
        ),
      ],
    );
  }
}

class _TriggerCluster extends StatefulWidget {
  const _TriggerCluster({
    required this.bumperLabel,
    required this.bumperName,
    required this.bumperPressed,
    required this.triggerLabel,
    required this.triggerBtnName,
    required this.triggerBtnPressed,
    required this.pressure,
    required this.accentColor,
    required this.alignRight,
    required this.onButtonChanged,
    required this.onPressureChanged,
  });

  final String bumperLabel;
  final String bumperName;
  final bool bumperPressed;
  final String triggerLabel;
  final String triggerBtnName;
  final bool triggerBtnPressed;
  final double pressure;
  final Color accentColor;
  final bool alignRight;
  final void Function(String buttonName, bool pressed) onButtonChanged;
  final ValueChanged<double> onPressureChanged;

  @override
  State<_TriggerCluster> createState() => _TriggerClusterState();
}

class _TriggerClusterState extends State<_TriggerCluster> {
  bool _localBumper = false;
  bool _localTriggerBtn = false;

  void _updateAnalogFromDrag(double dx, double width) {
    final double ratio = (dx / (width <= 0 ? 1 : width)).clamp(0.0, 1.0);
    final double value = widget.alignRight ? (1.0 - ratio) : ratio;
    final double quantized = (value * 100).roundToDouble() / 100.0;
    widget.onPressureChanged(quantized);
    final bool digitalThreshold = quantized > 0.12;
    if (digitalThreshold != _localTriggerBtn) {
      _localTriggerBtn = digitalThreshold;
      widget.onButtonChanged(widget.triggerBtnName, digitalThreshold);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool bumperActive = widget.bumperPressed || _localBumper;
    final double clampedPressure = widget.pressure.clamp(0.0, 1.0);
    final bool triggerActive =
        widget.triggerBtnPressed || _localTriggerBtn || clampedPressure > 0.05;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Ps4Colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Ps4Colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: widget.alignRight
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // L2 / R2 full-pull trigger cap
              Expanded(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) {
                    HapticFeedback.mediumImpact();
                    setState(() => _localTriggerBtn = true);
                    widget.onButtonChanged(widget.triggerBtnName, true);
                    widget.onPressureChanged(1.0);
                  },
                  onPointerUp: (_) {
                    setState(() => _localTriggerBtn = false);
                    widget.onButtonChanged(widget.triggerBtnName, false);
                    widget.onPressureChanged(0.0);
                  },
                  onPointerCancel: (_) {
                    setState(() => _localTriggerBtn = false);
                    widget.onButtonChanged(widget.triggerBtnName, false);
                    widget.onPressureChanged(0.0);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 70),
                    height: 36,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: LinearGradient(
                        colors: triggerActive
                            ? [
                                widget.accentColor.withAlpha(205),
                                widget.accentColor.withAlpha(115),
                              ]
                            : const [
                                Color(0xFF212C47),
                                Color(0xFF172035),
                              ],
                      ),
                      border: Border.all(
                        color: triggerActive
                            ? Colors.white
                            : Ps4Colors.cardBorder,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '${widget.triggerLabel}  ${(clampedPressure * 100).round()}%',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                          color: triggerActive
                              ? Colors.white
                              : Ps4Colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // L1 / R1 bumper button
              Expanded(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) {
                    HapticFeedback.lightImpact();
                    setState(() => _localBumper = true);
                    widget.onButtonChanged(widget.bumperName, true);
                  },
                  onPointerUp: (_) {
                    setState(() => _localBumper = false);
                    widget.onButtonChanged(widget.bumperName, false);
                  },
                  onPointerCancel: (_) {
                    setState(() => _localBumper = false);
                    widget.onButtonChanged(widget.bumperName, false);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 70),
                    height: 36,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: LinearGradient(
                        colors: bumperActive
                            ? [
                                widget.accentColor.withAlpha(205),
                                widget.accentColor.withAlpha(115),
                              ]
                            : const [
                                Color(0xFF212C47),
                                Color(0xFF172035),
                              ],
                      ),
                      border: Border.all(
                        color:
                            bumperActive ? Colors.white : Ps4Colors.cardBorder,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        widget.bumperLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: bumperActive
                              ? Colors.white
                              : Ps4Colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Proportional analog pressure drag bar
          LayoutBuilder(
            builder: (context, constraints) {
              final double barWidth = constraints.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (d) {
                  HapticFeedback.selectionClick();
                  _updateAnalogFromDrag(d.localPosition.dx, barWidth);
                },
                onHorizontalDragUpdate: (d) {
                  _updateAnalogFromDrag(d.localPosition.dx, barWidth);
                },
                onHorizontalDragEnd: (_) {
                  setState(() => _localTriggerBtn = false);
                  widget.onButtonChanged(widget.triggerBtnName, false);
                  widget.onPressureChanged(0.0);
                },
                child: Container(
                  height: 14,
                  width: barWidth,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0C111E),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: Ps4Colors.cardBorder),
                  ),
                  child: Align(
                    alignment: widget.alignRight
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: clampedPressure,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          gradient: LinearGradient(
                            colors: [
                              widget.accentColor.withAlpha(150),
                              widget.accentColor,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
