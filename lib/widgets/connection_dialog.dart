import 'package:flutter/material.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';
import 'package:ps4_remote_gamepad/services/controller_connection_service.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

/// Modal dialog to connect to the DualShock 4 WebSocket Bridge Server
/// (USB / Bluetooth / WebHID relay) or start Local Simulator Mode.
class ConnectionDialog extends StatefulWidget {
  const ConnectionDialog({
    super.key,
    required this.service,
  });

  final ControllerConnectionService service;

  static Future<void> show(
    BuildContext context,
    ControllerConnectionService service,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => ConnectionDialog(service: service),
    );
  }

  @override
  State<ConnectionDialog> createState() => _ConnectionDialogState();
}

class _ConnectionDialogState extends State<ConnectionDialog> {
  static const String _defaultWsUrl = 'ws://127.0.0.1:8765/ws';
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    final String existing = '${widget.service.serverUrl}'.trim();
    final String initial = (existing.isEmpty || existing == 'null')
        ? _defaultWsUrl
        : existing;
    _urlController = TextEditingController(text: initial);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  String _modeName(ConnectionMode mode) {
    switch (mode) {
      case ConnectionMode.disconnected:
        return 'DISCONNECTED';
      case ConnectionMode.usb:
        return 'USB HID';
      case ConnectionMode.bluetooth:
        return 'BLUETOOTH HID';
      case ConnectionMode.websocket:
        return 'WEBSOCKET BRIDGE';
      case ConnectionMode.simulator:
        return 'LOCAL SIMULATOR';
    }
  }

  void _connectBridge() {
    final String url = _urlController.text.trim().isEmpty
        ? _defaultWsUrl
        : _urlController.text.trim();
    widget.service.connectWebSocket(url);
    Navigator.of(context).pop();
  }

  void _startSimulator() {
    widget.service.startSimulatorMode();
    Navigator.of(context).pop();
  }

  void _disconnect() {
    widget.service.disconnect();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) {
        final ConnectionMode mode = widget.service.connectionMode;
        final bool connected = widget.service.isConnected ||
            mode != ConnectionMode.disconnected;

        return Dialog(
          backgroundColor: Ps4Colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Ps4Colors.cardBorder, width: 1.4),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: Ps4Colors.psBlue.withAlpha(70),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.settings_input_antenna_rounded,
                            color: Ps4Colors.crossBlue,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'PS4 Controller Transport',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Ps4Colors.textPrimary,
                                ),
                              ),
                              Text(
                                'Mode: ${_modeName(mode)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: connected
                                      ? Ps4Colors.triangleGreen
                                      : Ps4Colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0C111E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Ps4Colors.cardBorder),
                      ),
                      child: Text(
                        widget.service.statusMessage,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Ps4Colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'BRIDGE WEBSOCKET ENDPOINT',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: Ps4Colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _urlController,
                      style: const TextStyle(
                        fontSize: 13,
                        fontFamily: 'monospace',
                        color: Ps4Colors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: _defaultWsUrl,
                        filled: true,
                        fillColor: const Color(0xFF0D1322),
                        prefixIcon: const Icon(
                          Icons.lan_rounded,
                          size: 18,
                          color: Ps4Colors.crossBlue,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Ps4Colors.cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: Ps4Colors.psBlueBright),
                        ),
                      ),
                      onSubmitted: (_) => _connectBridge(),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _EndpointPresetChip(
                          label: 'Localhost',
                          url: 'ws://127.0.0.1:8765/ws',
                          onSelect: (u) => _urlController.text = u,
                        ),
                        _EndpointPresetChip(
                          label: 'Android Emu',
                          url: 'ws://10.0.2.2:8765/ws',
                          onSelect: (u) => _urlController.text = u,
                        ),
                        _EndpointPresetChip(
                          label: 'LAN Sample',
                          url: 'ws://192.168.1.100:8765/ws',
                          onSelect: (u) => _urlController.text = u,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _connectBridge,
                      style: FilledButton.styleFrom(
                        backgroundColor: Ps4Colors.psBlueBright,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      icon: const Icon(Icons.wifi_tethering_rounded, size: 18),
                      label: const Text(
                        'Connect PS4 Bridge WebSocket',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _startSimulator,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Ps4Colors.triangleGreen,
                        side: BorderSide(
                          color: Ps4Colors.triangleGreen.withAlpha(150),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.memory_rounded, size: 18),
                      label: const Text(
                        'Launch Local DS4 Simulator Mode',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (connected) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: _disconnect,
                        style: TextButton.styleFrom(
                          foregroundColor: Ps4Colors.circleRed,
                        ),
                        icon: const Icon(Icons.link_off_rounded, size: 18),
                        label: const Text('Disconnect Current Session'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EndpointPresetChip extends StatelessWidget {
  const _EndpointPresetChip({
    required this.label,
    required this.url,
    required this.onSelect,
  });

  final String label;
  final String url;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onSelect(url),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Ps4Colors.surfaceControl,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Ps4Colors.cardBorder),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: Ps4Colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
