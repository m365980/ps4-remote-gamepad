import 'package:flutter/material.dart';
import 'package:ps4_remote_gamepad/models/action_event.dart';
import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';
import 'package:ps4_remote_gamepad/services/controller_connection_service.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';
import 'package:ps4_remote_gamepad/widgets/action_stream_panel.dart';
import 'package:ps4_remote_gamepad/widgets/connection_dialog.dart';
import 'package:ps4_remote_gamepad/widgets/dualshock_pad.dart';
import 'package:ps4_remote_gamepad/widgets/lightbar_rumble_panel.dart';

/// Main PS4 DualShock 4 Remote Gamepad & Telemetry Studio screen.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.service,
  });

  final ControllerConnectionService service;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _mobileTabIndex = 0;
  int _sideConsoleTab = 0;

  (String, Color, IconData) _connectionBadge(ConnectionMode mode) {
    switch (mode) {
      case ConnectionMode.disconnected:
        return ('OFFLINE', Ps4Colors.textMuted, Icons.link_off_rounded);
      case ConnectionMode.usb:
        return ('USB HID', Ps4Colors.triangleGreen, Icons.usb_rounded);
      case ConnectionMode.bluetooth:
        return ('BT HID', Ps4Colors.crossBlue, Icons.bluetooth_connected_rounded);
      case ConnectionMode.websocket:
        return ('WS BRIDGE', Ps4Colors.triangleGreen, Icons.wifi_tethering_rounded);
      case ConnectionMode.simulator:
        return ('SIMULATOR', Ps4Colors.systemAccent, Icons.memory_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) {
        final Ds4State state = widget.service.state;
        final Ds4Feedback feedback = widget.service.feedback;
        final Color glowColor = Ps4Colors.effectiveGlow(
          feedback.lightbarR,
          feedback.lightbarG,
          feedback.lightbarB,
        );
        final (String modeLabel, Color modeColor, IconData modeIcon) =
            _connectionBadge(widget.service.connectionMode);

        return Scaffold(
          backgroundColor: Ps4Colors.obsidian,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isWide = constraints.maxWidth >= 940;

                return Column(
                  children: [
                    // Dynamic glowing DualShock 4 lightbar top header
                    _LightbarHeader(
                      glowColor: glowColor,
                      statusMessage: widget.service.statusMessage,
                      battery: state.battery,
                      modeLabel: modeLabel,
                      modeColor: modeColor,
                      modeIcon: modeIcon,
                      onOpenConnection: () =>
                          ConnectionDialog.show(context, widget.service),
                    ),
                    // Latest bidirectional action ticker on compact screens
                    if (!isWide && widget.service.actionLog.isNotEmpty)
                      _LatestEventTicker(
                        latest: widget.service.actionLog.first,
                        onTap: () => setState(() => _mobileTabIndex = 2),
                      ),
                    Expanded(
                      child: isWide
                          ? _buildWideStudioLayout(glowColor)
                          : _buildCompactMobileLayout(),
                    ),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: MediaQuery.sizeOf(context).width >= 940
              ? null
              : NavigationBar(
                  selectedIndex: _mobileTabIndex,
                  backgroundColor: Ps4Colors.surface,
                  indicatorColor: glowColor.withAlpha(65),
                  onDestinationSelected: (idx) =>
                      setState(() => _mobileTabIndex = idx),
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.sports_esports_outlined),
                      selectedIcon: Icon(Icons.sports_esports_rounded),
                      label: 'DualShock 4',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.tune_outlined),
                      selectedIcon: Icon(Icons.tune_rounded),
                      label: 'RGB & Macros',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: widget.service.actionLog.isNotEmpty,
                        label: Text(
                          '${widget.service.actionLog.length > 99 ? '99+' : widget.service.actionLog.length}',
                        ),
                        child: const Icon(Icons.swap_vert_circle_outlined),
                      ),
                      selectedIcon: const Icon(Icons.swap_vert_circle_rounded),
                      label: 'Action Stream',
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildWideStudioLayout(Color glowColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left: Full DualShock 4 Interactive Controller
          Expanded(
            flex: 6,
            child: SingleChildScrollView(
              child: DualShockPad(service: widget.service),
            ),
          ),
          const SizedBox(width: 16),
          // Right: Feedback & Macros / Action Stream side console
          Expanded(
            flex: 4,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Ps4Colors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Ps4Colors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ConsoleTabButton(
                          label: 'Lightbar & Macros',
                          icon: Icons.tune_rounded,
                          selected: _sideConsoleTab == 0,
                          accentColor: glowColor,
                          onTap: () => setState(() => _sideConsoleTab = 0),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _ConsoleTabButton(
                          label:
                              'Action Stream (${widget.service.actionLog.length})',
                          icon: Icons.swap_vert_circle_rounded,
                          selected: _sideConsoleTab == 1,
                          accentColor: glowColor,
                          onTap: () => setState(() => _sideConsoleTab = 1),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _sideConsoleTab == 0
                      ? SingleChildScrollView(
                          child: LightbarRumblePanel(service: widget.service),
                        )
                      : ActionStreamPanel(service: widget.service),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactMobileLayout() {
    switch (_mobileTabIndex) {
      case 0:
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          child: DualShockPad(service: widget.service),
        );
      case 1:
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          child: LightbarRumblePanel(service: widget.service),
        );
      case 2:
      default:
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: ActionStreamPanel(service: widget.service),
        );
    }
  }
}

class _LightbarHeader extends StatelessWidget {
  const _LightbarHeader({
    required this.glowColor,
    required this.statusMessage,
    required this.battery,
    required this.modeLabel,
    required this.modeColor,
    required this.modeIcon,
    required this.onOpenConnection,
  });

  final Color glowColor;
  final String statusMessage;
  final int battery;
  final String modeLabel;
  final Color modeColor;
  final IconData modeIcon;
  final VoidCallback onOpenConnection;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Ps4Colors.surface,
        border: Border(
          top: BorderSide(color: glowColor, width: 3.0),
          bottom: const BorderSide(color: Ps4Colors.cardBorder),
        ),
        boxShadow: [
          BoxShadow(
            color: glowColor.withAlpha(65),
            blurRadius: 18,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  glowColor.withAlpha(220),
                  Ps4Colors.psBlue.withAlpha(140),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: glowColor.withAlpha(130),
                  blurRadius: 10,
                ),
              ],
            ),
            child: const Icon(
              Icons.sports_esports_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PS4 DUALSHOCK 4 REMOTE',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                    color: Ps4Colors.textPrimary,
                  ),
                ),
                Text(
                  statusMessage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Ps4Colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Battery indicator pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: Ps4Colors.surfaceControl,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Ps4Colors.cardBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  battery >= 25
                      ? Icons.battery_charging_full_rounded
                      : Icons.battery_alert_rounded,
                  size: 14,
                  color: battery >= 25
                      ? Ps4Colors.triangleGreen
                      : Ps4Colors.circleRed,
                ),
                const SizedBox(width: 3),
                Text(
                  '${battery.clamp(0, 100)}%',
                  style: const TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    color: Ps4Colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Transport mode & Connect button
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onOpenConnection,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: modeColor.withAlpha(38),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: modeColor.withAlpha(165)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(modeIcon, size: 14, color: modeColor),
                  const SizedBox(width: 5),
                  Text(
                    modeLabel,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: modeColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsoleTabButton extends StatelessWidget {
  const _ConsoleTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? accentColor.withAlpha(55) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? accentColor : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? Colors.white : Ps4Colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : Ps4Colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LatestEventTicker extends StatelessWidget {
  const _LatestEventTicker({
    required this.latest,
    required this.onTap,
  });

  final ActionEvent latest;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color tagColor = switch (latest.direction) {
      ActionDirection.sent => Ps4Colors.sentAccent,
      ActionDirection.received => Ps4Colors.receivedAccent,
      ActionDirection.system => Ps4Colors.systemAccent,
    };
    final String tag = switch (latest.direction) {
      ActionDirection.sent => 'SENT',
      ActionDirection.received => 'RECV',
      ActionDirection.system => 'SYS',
    };

    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: const BoxDecoration(
          color: Color(0xFF0E1424),
          border: Border(
            bottom: BorderSide(color: Ps4Colors.cardBorder),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: tagColor.withAlpha(45),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                tag,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: tagColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${latest.title} — ${latest.detail}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: Ps4Colors.textSecondary,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: Ps4Colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
