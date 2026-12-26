import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/services/controller_connection_service.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

class _RgbPreset {
  const _RgbPreset(this.name, this.r, this.g, this.b);
  final String name;
  final int r;
  final int g;
  final int b;
}

/// DualShock 4 Output Feedback Studio (Lightbar RGB, Flash cadence, Weak/Strong Rumble),
/// Quick Action Macros, and Raw 64-byte USB DS4 HID Input Report Simulator.
class LightbarRumblePanel extends StatefulWidget {
  const LightbarRumblePanel({
    super.key,
    required this.service,
  });

  final ControllerConnectionService service;

  @override
  State<LightbarRumblePanel> createState() => _LightbarRumblePanelState();
}

class _LightbarRumblePanelState extends State<LightbarRumblePanel> {
  static const List<_RgbPreset> _presets = <_RgbPreset>[
    _RgbPreset('P1 Blue', 0, 82, 204),
    _RgbPreset('P2 Red', 255, 58, 68),
    _RgbPreset('P3 Green', 46, 229, 157),
    _RgbPreset('P4 Pink', 240, 147, 251),
    _RgbPreset('Amber', 255, 183, 77),
    _RgbPreset('Cyan', 79, 172, 254),
  ];

  int _r = 0;
  int _g = 82;
  int _b = 204;
  int _rumbleWeak = 0;
  int _rumbleStrong = 0;
  int _flashOn = 0;
  int _flashOff = 0;
  int _packetCycle = 0;

  @override
  void initState() {
    super.initState();
    _syncFromService();
    widget.service.addListener(_onServiceUpdated);
  }

  @override
  void didUpdateWidget(covariant LightbarRumblePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service) {
      oldWidget.service.removeListener(_onServiceUpdated);
      _syncFromService();
      widget.service.addListener(_onServiceUpdated);
    }
  }

  @override
  void dispose() {
    widget.service.removeListener(_onServiceUpdated);
    super.dispose();
  }

  void _syncFromService() {
    final Ds4Feedback fb = widget.service.feedback;
    _r = fb.lightbarR;
    _g = fb.lightbarG;
    _b = fb.lightbarB;
    _rumbleWeak = fb.rumbleWeak;
    _rumbleStrong = fb.rumbleStrong;
    _flashOn = fb.flashOn;
    _flashOff = fb.flashOff;
  }

  void _onServiceUpdated() {
    final Ds4Feedback fb = widget.service.feedback;
    if (fb.lightbarR != _r ||
        fb.lightbarG != _g ||
        fb.lightbarB != _b ||
        fb.rumbleWeak != _rumbleWeak ||
        fb.rumbleStrong != _rumbleStrong ||
        fb.flashOn != _flashOn ||
        fb.flashOff != _flashOff) {
      setState(_syncFromService);
    }
  }

  Ds4Feedback _buildDraftFeedback() {
    return widget.service.feedback.copyWith(
      rumbleWeak: _rumbleWeak,
      rumbleStrong: _rumbleStrong,
      lightbarR: _r,
      lightbarG: _g,
      lightbarB: _b,
      flashOn: _flashOn,
      flashOff: _flashOff,
    );
  }

  void _pushFeedback() {
    HapticFeedback.lightImpact();
    widget.service.sendFeedback(_buildDraftFeedback());
  }

  /// Builds a valid 64-byte DualShock 4 USB HID input report (Report ID 0x01)
  /// cycling across three realistic telemetry snapshots so live incoming decoding
  /// animates sticks, buttons, triggers, IMU, battery, and 12-bit touchpad points.
  List<int> _buildSampleUsbHidReport(int variant) {
    final List<int> report = List<int>.filled(64, 0);
    report[0] = 0x01; // USB DS4 Input Report ID

    if (variant % 3 == 0) {
      // Snapshot 1: Combat action (Cross + Triangle + D-pad Right + R1/R2 + Touchpad center)
      report[1] = 0xDC; // Left Stick X (+0.72)
      report[2] = 0x44; // Left Stick Y (-0.47)
      report[3] = 0x58; // Right Stick X (-0.31)
      report[4] = 0x80; // Right Stick Y (0.00)
      report[5] = 0xA2; // Triangle (0x80) | Cross (0x20) | Hat Right (0x02)
      report[6] = 0x0A; // R2Btn (0x08) | R1 (0x02)
      report[7] = ((variant & 0x3F) << 2); // Counter, PS=0, TouchClick=0
      report[8] = 48; // Analog L2 (~19%)
      report[9] = 224; // Analog R2 (~88%)
      // Signed 16-bit LE Gyro & Accel
      report[13] = 0x90;
      report[14] = 0x01; // Gyro X
      report[15] = 0xE0;
      report[16] = 0xFE; // Gyro Y
      report[23] = 0x00;
      report[24] = 0x20; // Accel Z (+1g = 8192)
      report[30] = 0x19; // Cable + high battery nibble
      report[33] = 0x01; // 1 touch packet
      report[34] = variant & 0xFF;
      // Touch 1 active (bit 7 == 0) at (960, 471) -> 0x3C0, 0x1D7
      report[35] = 0x01;
      report[36] = 0xC0;
      report[37] = 0x73;
      report[38] = 0x1D;
      report[39] = 0x80; // Touch 2 inactive
    } else if (variant % 3 == 1) {
      // Snapshot 2: Racing drift (Circle + L2 Brake + R2 Full Throttle + Dual Touchpad)
      report[1] = 0x24; // Left Stick X (-0.72 hard left steer)
      report[2] = 0x80; // Left Stick Y (0.00)
      report[3] = 0xB8; // Right Stick X (+0.44)
      report[4] = 0x62; // Right Stick Y (-0.23)
      report[5] = 0x46; // Circle (0x40) | Hat Left (0x06)
      report[6] = 0x0D; // R2Btn (0x08) | L2Btn (0x04) | L1 (0x01)
      report[7] = ((variant & 0x3F) << 2) | 0x02; // TouchpadClick pressed
      report[8] = 172; // Analog L2 (~67%)
      report[9] = 255; // Analog R2 (100%)
      report[23] = 0x00;
      report[24] = 0x20;
      report[30] = 0x18;
      report[33] = 0x01;
      report[34] = variant & 0xFF;
      // Touch 1 active at (1420=0x58C, 280=0x118)
      report[35] = 0x02;
      report[36] = 0x8C;
      report[37] = 0x85;
      report[38] = 0x11;
      // Touch 2 active at (480=0x1E0, 640=0x280)
      report[39] = 0x03;
      report[40] = 0xE0;
      report[41] = 0x01;
      report[42] = 0x28;
    } else {
      // Snapshot 3: Neutral center release
      report[1] = 0x80;
      report[2] = 0x80;
      report[3] = 0x80;
      report[4] = 0x80;
      report[5] = 0x08; // Hat 8 = neutral, no face buttons
      report[6] = 0x00;
      report[7] = ((variant & 0x3F) << 2);
      report[8] = 0;
      report[9] = 0;
      report[23] = 0x00;
      report[24] = 0x20;
      report[30] = 0x1A;
      report[33] = 0x01;
      report[35] = 0x80; // Touch 1 inactive
      report[39] = 0x80; // Touch 2 inactive
    }

    return report;
  }

  void _simulateIncomingHidPacket() {
    HapticFeedback.mediumImpact();
    final List<int> report = _buildSampleUsbHidReport(_packetCycle);
    setState(() {
      _packetCycle++;
    });
    widget.service.injectRawHidReport(report, bluetooth: false);
  }

  String _hexColor(int r, int g, int b) {
    final String rh = r.clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final String gh = g.clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final String bh = b.clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#${(rh + gh + bh).toUpperCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final Color previewColor = Ps4Colors.fromLightbar(_r, _g, _b);
    final Color accent = Ps4Colors.effectiveGlow(_r, _g, _b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Lightbar RGB + Flash section
        _SectionCard(
          title: 'DUALSHOCK 4 LIGHTBAR RGB',
          icon: Icons.lightbulb_rounded,
          accentColor: accent,
          trailing: Text(
            _hexColor(_r, _g, _b),
            style: const TextStyle(
              fontSize: 11.5,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w700,
              color: Ps4Colors.textSecondary,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Glowing Lightbar Preview Banner
              Container(
                height: 22,
                decoration: BoxDecoration(
                  color: previewColor,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: Colors.white.withAlpha(60)),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withAlpha(155),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Quick RGB Presets
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((preset) {
                  final Color swatch =
                      Ps4Colors.fromLightbar(preset.r, preset.g, preset.b);
                  final bool selected =
                      _r == preset.r && _g == preset.g && _b == preset.b;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      setState(() {
                        _r = preset.r;
                        _g = preset.g;
                        _b = preset.b;
                      });
                      _pushFeedback();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? swatch.withAlpha(55)
                            : Ps4Colors.surfaceControl,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? swatch : Ps4Colors.cardBorder,
                          width: selected ? 1.6 : 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: swatch,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            preset.name,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Ps4Colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              _ChannelSlider(
                label: 'R',
                value: _r,
                activeColor: Ps4Colors.circleRed,
                onChanged: (v) => setState(() => _r = v),
                onChangeEnd: (_) => _pushFeedback(),
              ),
              _ChannelSlider(
                label: 'G',
                value: _g,
                activeColor: Ps4Colors.triangleGreen,
                onChanged: (v) => setState(() => _g = v),
                onChangeEnd: (_) => _pushFeedback(),
              ),
              _ChannelSlider(
                label: 'B',
                value: _b,
                activeColor: Ps4Colors.crossBlue,
                onChanged: (v) => setState(() => _b = v),
                onChangeEnd: (_) => _pushFeedback(),
              ),
              const Divider(height: 16),
              _ChannelSlider(
                label: 'FLASH ON',
                value: _flashOn,
                activeColor: Ps4Colors.systemAccent,
                onChanged: (v) => setState(() => _flashOn = v),
                onChangeEnd: (_) => _pushFeedback(),
              ),
              _ChannelSlider(
                label: 'FLASH OFF',
                value: _flashOff,
                activeColor: Ps4Colors.textSecondary,
                onChanged: (v) => setState(() => _flashOff = v),
                onChangeEnd: (_) => _pushFeedback(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 2. Dual-Motor Rumble section
        _SectionCard(
          title: 'DUAL-MOTOR RUMBLE (0x05 / 0x11)',
          icon: Icons.vibration_rounded,
          accentColor: Ps4Colors.systemAccent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ChannelSlider(
                label: 'WEAK',
                value: _rumbleWeak,
                activeColor: Ps4Colors.crossBlue,
                onChanged: (v) => setState(() => _rumbleWeak = v),
                onChangeEnd: (_) => _pushFeedback(),
              ),
              _ChannelSlider(
                label: 'STRONG',
                value: _rumbleStrong,
                activeColor: Ps4Colors.circleRed,
                onChanged: (v) => setState(() => _rumbleStrong = v),
                onChangeEnd: (_) => _pushFeedback(),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _pushFeedback,
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text(
                        'Send Feedback',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _rumbleWeak = 0;
                        _rumbleStrong = 0;
                        _flashOn = 0;
                        _flashOff = 0;
                      });
                      _pushFeedback();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Ps4Colors.textSecondary,
                      side: const BorderSide(color: Ps4Colors.cardBorder),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                    ),
                    icon: const Icon(Icons.stop_circle_outlined, size: 16),
                    label: const Text('Stop'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 3. Quick Action Macros + Incoming DS4 HID Packet Simulator
        _SectionCard(
          title: 'ACTION MACROS & HID TELEMETRY',
          icon: Icons.auto_awesome_rounded,
          accentColor: Ps4Colors.squarePink,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MacroButton(
                    title: 'Hadouken',
                    subtitle: '↓ ↘ → + □',
                    icon: Icons.sports_mma_rounded,
                    color: Ps4Colors.squarePink,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      widget.service.triggerMacro('hadouken');
                    },
                  ),
                  _MacroButton(
                    title: 'PS Home Tap',
                    subtitle: 'System wake',
                    icon: Icons.gamepad_rounded,
                    color: Ps4Colors.crossBlue,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      widget.service.triggerMacro('ps_home_tap');
                    },
                  ),
                  _MacroButton(
                    title: 'Rumble Pulse',
                    subtitle: 'Dual-motor test',
                    icon: Icons.vibration_rounded,
                    color: Ps4Colors.systemAccent,
                    onTap: () {
                      HapticFeedback.heavyImpact();
                      widget.service.triggerMacro('rumble_pulse');
                    },
                  ),
                  _MacroButton(
                    title: 'Rainbow RGB',
                    subtitle: 'Lightbar cycle',
                    icon: Icons.color_lens_rounded,
                    color: Ps4Colors.triangleGreen,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      widget.service.triggerMacro('rainbow_lightbar');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _simulateIncomingHidPacket,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Ps4Colors.receivedAccent,
                  backgroundColor: Ps4Colors.receivedAccent.withAlpha(20),
                  side: BorderSide(
                    color: Ps4Colors.receivedAccent.withAlpha(160),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.sensors_rounded, size: 18),
                label: Text(
                  'Simulate Incoming DS4 HID Packet (64B #${_packetCycle + 1})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Color accentColor;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ps4Colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Ps4Colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Ps4Colors.textPrimary,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _ChannelSlider extends StatelessWidget {
  const _ChannelSlider({
    required this.label,
    required this.value,
    required this.activeColor,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final String label;
  final int value;
  final Color activeColor;
  final ValueChanged<int> onChanged;
  final ValueChanged<int> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Ps4Colors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: activeColor,
                thumbColor: Colors.white,
                overlayColor: activeColor.withAlpha(45),
                trackHeight: 3.5,
              ),
              child: Slider(
                min: 0,
                max: 255,
                value: value.clamp(0, 255).toDouble(),
                onChanged: (v) => onChanged(v.round()),
                onChangeEnd: (v) => onChangeEnd(v.round()),
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              '$value',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: Ps4Colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MacroButton extends StatelessWidget {
  const _MacroButton({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 152,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: Ps4Colors.surfaceControl,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withAlpha(110)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withAlpha(40),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Ps4Colors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9.5,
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
