import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:ps4_remote_gamepad/models/action_event.dart';
import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';
import 'package:ps4_remote_gamepad/protocol/ds4_hid_parser.dart';
import 'package:ps4_remote_gamepad/protocol/ws_protocol.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Factory signature for creating [WebSocketChannel] connections (injectable for tests).
typedef WebSocketChannelFactory = WebSocketChannel Function(Uri uri);

/// Bidirectional DualShock 4 controller connection, virtual gamepad sender,
/// raw HID report processor, and live telemetry receiver.
class ControllerConnectionService extends ChangeNotifier {
  static const String defaultServerUrl = 'ws://127.0.0.1:8765/ws';
  static const int _maxActionLogEntries = 200;

  final WebSocketChannelFactory _channelFactory;

  Ds4State _state = Ds4State.initial();
  Ds4Feedback _feedback = const Ds4Feedback();
  ConnectionMode _connectionMode = ConnectionMode.disconnected;
  String _serverUrl = defaultServerUrl;
  String _statusMessage = 'Disconnected — Connect to Bridge or start Simulator';

  final List<ActionEvent> _actionLog = <ActionEvent>[];
  final StreamController<Ds4State> _stateController =
      StreamController<Ds4State>.broadcast();
  final StreamController<ActionEvent> _eventController =
      StreamController<ActionEvent>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _wsSubscription;
  final List<Timer> _activeTimers = <Timer>[];

  int _reportCounter = 0;
  int _eventSequence = 0;
  DateTime _lastAnalogLogTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastReceivedStateLogTime = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;

  ControllerConnectionService({WebSocketChannelFactory? channelFactory})
      : _channelFactory = channelFactory ?? WebSocketChannel.connect;

  /// Current normalized DualShock 4 controller state.
  Ds4State get state => _state;

  /// Current DualShock 4 rumble & RGB lightbar output state.
  Ds4Feedback get feedback => _feedback;

  /// Whether an active WebSocket bridge, simulator, or HID session is connected.
  bool get isConnected =>
      _state.connected && _connectionMode != ConnectionMode.disconnected;

  /// Active transport mode (`disconnected`, `usb`, `bluetooth`, `websocket`, `simulator`).
  ConnectionMode get connectionMode => _connectionMode;

  /// Target WebSocket bridge URL.
  String get serverUrl => _serverUrl;

  /// Human-readable status summary for connection banners.
  String get statusMessage => _statusMessage;

  /// Newest-first unmodifiable list of bidirectional [ActionEvent] items.
  List<ActionEvent> get actionLog =>
      UnmodifiableListView<ActionEvent>(_actionLog);

  /// Broadcast stream of [Ds4State] updates.
  Stream<Ds4State> get stateStream => _stateController.stream;

  /// Broadcast stream of [ActionEvent] entries.
  Stream<ActionEvent> get eventStream => _eventController.stream;

  /// Connects to the Node.js PS4 DualShock 4 Companion Bridge over WebSocket.
  Future<void> connectWebSocket(String url) async {
    await _closeSocketOnly();
    _cancelActiveTimers();

    final trimmed = url.trim().isEmpty ? defaultServerUrl : url.trim();
    final normalizedUrl = _normalizeWsUrl(trimmed);
    _serverUrl = normalizedUrl;
    _statusMessage = 'Connecting to $normalizedUrl...';
    _safeNotify();

    try {
      final uri = Uri.parse(normalizedUrl);
      final channel = _channelFactory(uri);
      _channel = channel;

      await channel.ready;
      if (_disposed || _channel != channel) {
        await channel.sink.close();
        return;
      }

      _connectionMode = ConnectionMode.websocket;
      _state = _state.copyWith(
        connected: true,
        connectionMode: ConnectionMode.websocket,
        source: 'virtual_app',
        timestamp: DateTime.now(),
      );
      _statusMessage = 'Connected to $normalizedUrl';

      _recordEvent(
        direction: ActionDirection.system,
        title: 'WebSocket Bridge Connected',
        detail: 'Session established with $normalizedUrl',
      );

      _wsSubscription = channel.stream.listen(
        _handleIncomingFrame,
        onError: _handleSocketError,
        onDone: _handleSocketClosed,
      );

      _emitState();
    } catch (error) {
      await _closeSocketOnly();
      _connectionMode = ConnectionMode.disconnected;
      _state = _state.copyWith(
        connected: false,
        connectionMode: ConnectionMode.disconnected,
        source: 'disconnected',
        timestamp: DateTime.now(),
      );
      _statusMessage = 'Connection failed: $error';
      _recordEvent(
        direction: ActionDirection.system,
        title: 'WebSocket Connection Failed',
        detail: error.toString(),
      );
      _emitState();
    }
  }

  /// Launches offline local DualShock 4 Simulator Mode with real binary HID encoding.
  void startSimulatorMode() {
    unawaited(_closeSocketOnly());
    _cancelActiveTimers();

    _connectionMode = ConnectionMode.simulator;
    _state = Ds4State.initial().copyWith(
      connected: true,
      connectionMode: ConnectionMode.simulator,
      source: 'simulator',
      battery: 95,
      timestamp: DateTime.now(),
    );
    _statusMessage = 'Local DualShock 4 Simulator active';

    _recordEvent(
      direction: ActionDirection.system,
      title: 'Simulator Mode Active',
      detail: 'Virtual DualShock 4 HID codec running locally',
    );
    _emitState();
  }

  /// Disconnects any active WebSocket bridge or simulator session.
  Future<void> disconnect() async {
    _cancelActiveTimers();
    await _closeSocketOnly();

    _connectionMode = ConnectionMode.disconnected;
    _state = Ds4State.initial();
    _statusMessage = 'Disconnected';

    _recordEvent(
      direction: ActionDirection.system,
      title: 'Disconnected',
      detail: 'Controller session closed',
    );
    _emitState();
  }

  /// Presses or releases a named DualShock 4 button (`cross`, `circle`, `square`, `triangle`, etc.).
  void setButton(String buttonName, bool pressed) {
    final updatedButtons = _state.buttons.withButton(buttonName, pressed);
    _ensureActiveStateForLocalInput();

    _state = _state.copyWith(
      buttons: updatedButtons,
      source: _localSourceName,
      timestamp: DateTime.now(),
    );

    final reportHex = _encodeCurrentStateHexPreview();
    _recordEvent(
      direction: ActionDirection.sent,
      title: 'Button ${pressed ? 'Pressed' : 'Released'}: $buttonName',
      detail: '${buttonName.toUpperCase()} -> ${pressed ? 'DOWN' : 'UP'}',
      rawHex: reportHex,
    );

    _sendOverWebSocket(
      WsProtocol.encodeSendAction(
        action: 'button_press',
        payload: <String, dynamic>{
          'button': buttonName,
          'pressed': pressed,
          'buttons': _state.buttons.toJson(),
        },
      ),
    );

    _emitState();
  }

  /// Updates left analog stick deflection (`-1.0..1.0` for X and Y).
  void setLeftStick(double x, double y) {
    final cx = x.clamp(-1.0, 1.0);
    final cy = y.clamp(-1.0, 1.0);
    _ensureActiveStateForLocalInput();

    _state = _state.copyWith(
      axes: _state.axes.copyWith(leftStickX: cx, leftStickY: cy),
      source: _localSourceName,
      timestamp: DateTime.now(),
    );

    _maybeLogAnalogAction(
      isNeutral: cx == 0.0 && cy == 0.0,
      title: 'Left Stick Move',
      detail:
          'LX: ${cx.toStringAsFixed(2)}, LY: ${cy.toStringAsFixed(2)}',
    );

    _sendOverWebSocket(
      WsProtocol.encodeSendAction(
        action: 'axis_move',
        payload: <String, dynamic>{
          'stick': 'left',
          'leftStickX': cx,
          'leftStickY': cy,
          'axes': _state.axes.toJson(),
        },
      ),
    );

    _emitState();
  }

  /// Updates right analog stick deflection (`-1.0..1.0` for X and Y).
  void setRightStick(double x, double y) {
    final cx = x.clamp(-1.0, 1.0);
    final cy = y.clamp(-1.0, 1.0);
    _ensureActiveStateForLocalInput();

    _state = _state.copyWith(
      axes: _state.axes.copyWith(rightStickX: cx, rightStickY: cy),
      source: _localSourceName,
      timestamp: DateTime.now(),
    );

    _maybeLogAnalogAction(
      isNeutral: cx == 0.0 && cy == 0.0,
      title: 'Right Stick Move',
      detail:
          'RX: ${cx.toStringAsFixed(2)}, RY: ${cy.toStringAsFixed(2)}',
    );

    _sendOverWebSocket(
      WsProtocol.encodeSendAction(
        action: 'axis_move',
        payload: <String, dynamic>{
          'stick': 'right',
          'rightStickX': cx,
          'rightStickY': cy,
          'axes': _state.axes.toJson(),
        },
      ),
    );

    _emitState();
  }

  /// Updates proportional L2 / R2 analog triggers (`0.0..1.0`) and syncs digital trigger flags.
  void setTriggers({double? l2, double? r2}) {
    final nextL2 = l2 != null ? l2.clamp(0.0, 1.0) : _state.axes.l2;
    final nextR2 = r2 != null ? r2.clamp(0.0, 1.0) : _state.axes.r2;
    _ensureActiveStateForLocalInput();

    _state = _state.copyWith(
      axes: _state.axes.copyWith(l2: nextL2, r2: nextR2),
      buttons: _state.buttons.copyWith(
        l2Btn: l2 != null ? nextL2 > 0.05 : _state.buttons.l2Btn,
        r2Btn: r2 != null ? nextR2 > 0.05 : _state.buttons.r2Btn,
      ),
      source: _localSourceName,
      timestamp: DateTime.now(),
    );

    _maybeLogAnalogAction(
      isNeutral: nextL2 == 0.0 && nextR2 == 0.0,
      title: 'Trigger Pressure',
      detail:
          'L2: ${(nextL2 * 100).round()}% | R2: ${(nextR2 * 100).round()}%',
    );

    _sendOverWebSocket(
      WsProtocol.encodeSendAction(
        action: 'axis_move',
        payload: <String, dynamic>{
          'l2': nextL2,
          'r2': nextR2,
          'axes': _state.axes.toJson(),
        },
      ),
    );

    _emitState();
  }

  /// Updates capacitive touchpad finger 1 position (`0..1919` x `0..941`).
  void setTouchpad({
    required bool active,
    required int x,
    required int y,
  }) {
    final cx = x.clamp(0, Ds4Touchpad.maxX);
    final cy = y.clamp(0, Ds4Touchpad.maxY);
    final wasActive = _state.touchpad.touch1Active;
    _ensureActiveStateForLocalInput();

    _state = _state.copyWith(
      touchpad: _state.touchpad.copyWith(
        touch1Active: active,
        touch1X: cx,
        touch1Y: cy,
      ),
      source: _localSourceName,
      timestamp: DateTime.now(),
    );

    _maybeLogAnalogAction(
      isNeutral: !active || !wasActive,
      title: active ? 'Touchpad Contact' : 'Touchpad Release',
      detail: active ? 'Touch 1 @ ($cx, $cy)' : 'Touch 1 lifted',
    );

    _sendOverWebSocket(
      WsProtocol.encodeSendAction(
        action: 'state_update',
        payload: <String, dynamic>{
          'touchpad': _state.touchpad.toJson(),
          'touch1Active': active,
          'touch1X': cx,
          'touch1Y': cy,
        },
      ),
    );

    _emitState();
  }

  /// Sends DualShock 4 output report (`0x05` / `0x11`) for lightbar RGB, flash, and dual rumble motors.
  void sendFeedback(Ds4Feedback feedback) {
    _feedback = feedback;
    final usbReport = Ds4HidParser.encodeUsbOutputReport(feedback);
    final rawHex = Ds4HidParser.toHex(usbReport);

    _recordEvent(
      direction: ActionDirection.sent,
      title: 'DS4 Output Report (0x05)',
      detail:
          'RGB(${feedback.lightbarR}, ${feedback.lightbarG}, ${feedback.lightbarB}) | '
          'Rumble W:${feedback.rumbleWeak} S:${feedback.rumbleStrong} | '
          'Flash ${feedback.flashOn}/${feedback.flashOff}',
      rawHex: rawHex,
    );

    _sendOverWebSocket(WsProtocol.encodeFeedbackCommand(feedback));
    _safeNotify();
  }

  /// Executes a built-in DualShock 4 quick action macro (`hadouken`, `ps_home_tap`,
  /// `rumble_pulse`, `rainbow_lightbar`) locally and over WebSocket.
  Future<void> triggerMacro(String macroName) async {
    final normalized = macroName.trim().toLowerCase();
    _ensureActiveStateForLocalInput();

    _recordEvent(
      direction: ActionDirection.sent,
      title: 'Macro Triggered: $normalized',
      detail: 'Executing DualShock 4 sequence "$normalized"',
    );

    _sendOverWebSocket(
      WsProtocol.encodeSendAction(
        action: 'macro',
        payload: <String, dynamic>{
          'macro': normalized,
          'name': normalized,
        },
      ),
    );

    switch (normalized) {
      case 'hadouken':
        _applyMacroButtons(const Ds4Buttons(dpadDown: true));
        _scheduleStep(const Duration(milliseconds: 70), () {
          _applyMacroButtons(
            const Ds4Buttons(dpadDown: true, dpadRight: true),
          );
        });
        _scheduleStep(const Duration(milliseconds: 140), () {
          _applyMacroButtons(const Ds4Buttons(dpadRight: true));
        });
        _scheduleStep(const Duration(milliseconds: 210), () {
          _applyMacroButtons(
            const Ds4Buttons(dpadRight: true, square: true),
          );
        });
        _scheduleStep(const Duration(milliseconds: 340), () {
          _applyMacroButtons(const Ds4Buttons());
        });

      case 'ps_home_tap':
        setButton('ps', true);
        _scheduleStep(const Duration(milliseconds: 140), () {
          setButton('ps', false);
        });

      case 'rumble_pulse':
        sendFeedback(
          _feedback.copyWith(rumbleStrong: 220, rumbleWeak: 180),
        );
        _scheduleStep(const Duration(milliseconds: 280), () {
          sendFeedback(
            _feedback.copyWith(rumbleStrong: 0, rumbleWeak: 0),
          );
        });

      case 'rainbow_lightbar':
        const colors = <(int, int, int)>[
          (255, 46, 99),
          (255, 184, 0),
          (46, 229, 157),
          (79, 172, 254),
          (240, 147, 251),
          (0, 82, 204),
        ];
        for (int i = 0; i < colors.length; i++) {
          final (r, g, b) = colors[i];
          _scheduleStep(Duration(milliseconds: i * 110), () {
            sendFeedback(
              _feedback.copyWith(lightbarR: r, lightbarG: g, lightbarB: b),
            );
          });
        }

      default:
        break;
    }
  }

  /// Injects a raw binary DualShock 4 USB (`0x01`, 64-byte) or Bluetooth (`0x11`, 78-byte)
  /// HID input report, updating live telemetry state and relaying to the WebSocket bridge.
  void injectRawHidReport(List<int> bytes, {bool bluetooth = false}) {
    final parsed = Ds4HidParser.parseInputReport(bytes, bluetooth: bluetooth);

    final effectiveMode = switch (_connectionMode) {
      ConnectionMode.websocket => ConnectionMode.websocket,
      ConnectionMode.simulator => ConnectionMode.simulator,
      _ => parsed.connectionMode,
    };
    _connectionMode = effectiveMode;
    _state = parsed.copyWith(
      connected: true,
      connectionMode: effectiveMode,
    );

    if (_statusMessage.startsWith('Disconnected')) {
      _statusMessage = bluetooth
          ? 'Receiving DualShock 4 Bluetooth HID (0x11)'
          : 'Receiving DualShock 4 USB HID (0x01)';
    }

    _recordEvent(
      direction: ActionDirection.received,
      title: bluetooth
          ? 'Received DS4 BT HID Report (0x11)'
          : 'Received DS4 USB HID Report (0x01)',
      detail: _summarizeState(_state),
      rawHex: Ds4HidParser.toHex(bytes),
    );

    _sendOverWebSocket(
      WsProtocol.encodeInjectHidReport(bytes, bluetooth: bluetooth),
    );

    _emitState();
  }

  /// Clears all recorded [ActionEvent] items from [actionLog].
  void clearActionLog() {
    _actionLog.clear();
    _safeNotify();
  }

  void _handleIncomingFrame(dynamic frame) {
    if (_disposed) {
      return;
    }

    String rawText;
    if (frame is String) {
      rawText = frame;
    } else if (frame is List<int>) {
      // Binary frame: if it matches a raw DS4 HID report, decode directly; else UTF-8 JSON.
      if ((frame.length == Ds4HidParser.usbInputReportLength &&
              frame.first == Ds4HidParser.usbInputReportId) ||
          (frame.length == Ds4HidParser.btInputReportLength &&
              frame.first == Ds4HidParser.btReportId)) {
        final parsed = Ds4HidParser.parseInputReport(frame);
        _state = parsed.copyWith(connected: true);
        _recordEvent(
          direction: ActionDirection.received,
          title: 'Received Binary DS4 HID Frame',
          detail: _summarizeState(_state),
          rawHex: Ds4HidParser.toHex(frame),
        );
        _emitState();
        return;
      }
      rawText = utf8.decode(frame, allowMalformed: true);
    } else {
      return;
    }

    try {
      final msg = WsProtocol.decode(rawText);
      switch (msg.type) {
        case WsMessageType.controllerState:
          final incoming = msg.controllerState!;
          _state = incoming.copyWith(
            connected: true,
            connectionMode: incoming.connectionMode ==
                    ConnectionMode.disconnected
                ? ConnectionMode.websocket
                : incoming.connectionMode,
          );

          final now = DateTime.now();
          if (incoming.source != 'virtual_app' &&
              now.difference(_lastReceivedStateLogTime).inMilliseconds >= 180) {
            _lastReceivedStateLogTime = now;
            final syntheticReport = Ds4HidParser.encodeUsbInputReport(_state);
            _recordEvent(
              direction: ActionDirection.received,
              title: 'Controller Telemetry (${incoming.source})',
              detail: _summarizeState(_state),
              rawHex: Ds4HidParser.toHex(syntheticReport.sublist(0, 16)),
            );
          }
          _emitState();

        case WsMessageType.feedbackCommand:
          _feedback = msg.feedback!;
          final outBytes = Ds4HidParser.encodeUsbOutputReport(_feedback);
          _recordEvent(
            direction: ActionDirection.received,
            title: 'Received DS4 Feedback Command',
            detail:
                'RGB(${_feedback.lightbarR}, ${_feedback.lightbarG}, ${_feedback.lightbarB}) | '
                'Rumble W:${_feedback.rumbleWeak} S:${_feedback.rumbleStrong}',
            rawHex: Ds4HidParser.toHex(outBytes),
          );
          _safeNotify();

        case WsMessageType.actionAck:
          final ack = msg.actionEvent;
          if (ack != null) {
            _pushEvent(ack);
            _safeNotify();
          }

        case WsMessageType.connectionInfo:
          if (msg.infoMessage != null && msg.infoMessage!.isNotEmpty) {
            _statusMessage = msg.infoMessage!;
            _recordEvent(
              direction: ActionDirection.system,
              title: 'Bridge Status',
              detail: _statusMessage,
            );
            _safeNotify();
          }

        case WsMessageType.error:
          _recordEvent(
            direction: ActionDirection.system,
            title: 'Bridge Error',
            detail: msg.infoMessage ?? 'Unknown bridge error',
          );
          _safeNotify();

        case WsMessageType.sendAction:
        case WsMessageType.injectHidReport:
        case WsMessageType.unknown:
          break;
      }
    } catch (error) {
      _recordEvent(
        direction: ActionDirection.system,
        title: 'Malformed Bridge Packet',
        detail: error.toString(),
      );
      _safeNotify();
    }
  }

  void _handleSocketError(Object error) {
    if (_disposed) {
      return;
    }
    _statusMessage = 'WebSocket error: $error';
    _recordEvent(
      direction: ActionDirection.system,
      title: 'WebSocket Stream Error',
      detail: error.toString(),
    );
    _safeNotify();
  }

  void _handleSocketClosed() {
    if (_disposed || _connectionMode != ConnectionMode.websocket) {
      return;
    }
    _channel = null;
    _wsSubscription = null;
    _connectionMode = ConnectionMode.disconnected;
    _state = _state.copyWith(
      connected: false,
      connectionMode: ConnectionMode.disconnected,
      source: 'disconnected',
      timestamp: DateTime.now(),
    );
    _statusMessage = 'Bridge connection closed';
    _recordEvent(
      direction: ActionDirection.system,
      title: 'WebSocket Disconnected',
      detail: 'Remote bridge closed the connection',
    );
    _emitState();
  }

  void _applyMacroButtons(Ds4Buttons buttons) {
    _state = _state.copyWith(
      buttons: buttons,
      source: _localSourceName,
      timestamp: DateTime.now(),
    );
    _sendOverWebSocket(
      WsProtocol.encodeControllerState(_state, source: _localSourceName),
    );
    _emitState();
  }

  void _scheduleStep(Duration delay, VoidCallback action) {
    late final Timer timer;
    timer = Timer(delay, () {
      _activeTimers.remove(timer);
      if (!_disposed) {
        action();
      }
    });
    _activeTimers.add(timer);
  }

  void _cancelActiveTimers() {
    for (final timer in _activeTimers) {
      timer.cancel();
    }
    _activeTimers.clear();
  }

  Future<void> _closeSocketOnly() async {
    final sub = _wsSubscription;
    final ch = _channel;
    _wsSubscription = null;
    _channel = null;
    await sub?.cancel();
    try {
      await ch?.sink.close();
    } catch (_) {
      // Ignore close errors on already-terminated channels.
    }
  }

  void _ensureActiveStateForLocalInput() {
    if (_connectionMode == ConnectionMode.disconnected) {
      _connectionMode = ConnectionMode.simulator;
      _state = _state.copyWith(
        connected: true,
        connectionMode: ConnectionMode.simulator,
        battery: 95,
      );
      _statusMessage = 'Local DualShock 4 Simulator active';
    }
  }

  String get _localSourceName =>
      _connectionMode == ConnectionMode.websocket ? 'virtual_app' : 'simulator';

  void _sendOverWebSocket(String encodedJson) {
    if (_connectionMode == ConnectionMode.websocket && _channel != null) {
      try {
        _channel!.sink.add(encodedJson);
      } catch (error) {
        _statusMessage = 'Send failed: $error';
      }
    }
  }

  String _encodeCurrentStateHexPreview() {
    _reportCounter = (_reportCounter + 1) & 0x3F;
    final report = Ds4HidParser.encodeUsbInputReport(
      _state,
      counter: _reportCounter,
    );
    return Ds4HidParser.toHex(report.sublist(0, 16));
  }

  void _maybeLogAnalogAction({
    required bool isNeutral,
    required String title,
    required String detail,
  }) {
    final now = DateTime.now();
    if (isNeutral ||
        now.difference(_lastAnalogLogTime).inMilliseconds >= 90) {
      _lastAnalogLogTime = now;
      _recordEvent(
        direction: ActionDirection.sent,
        title: title,
        detail: detail,
        rawHex: _encodeCurrentStateHexPreview(),
      );
    }
  }

  void _recordEvent({
    required ActionDirection direction,
    required String title,
    required String detail,
    String? rawHex,
  }) {
    _eventSequence++;
    final event = ActionEvent(
      id: 'evt_${DateTime.now().millisecondsSinceEpoch}_$_eventSequence',
      direction: direction,
      title: title,
      detail: detail,
      timestamp: DateTime.now(),
      rawHex: rawHex,
    );
    _pushEvent(event);
  }

  void _pushEvent(ActionEvent event) {
    _actionLog.insert(0, event);
    if (_actionLog.length > _maxActionLogEntries) {
      _actionLog.removeRange(_maxActionLogEntries, _actionLog.length);
    }
    if (!_disposed && !_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  void _emitState() {
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(_state);
    }
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  static String _normalizeWsUrl(String input) {
    if (input.startsWith('http://')) {
      return 'ws://${input.substring('http://'.length)}';
    }
    if (input.startsWith('https://')) {
      return 'wss://${input.substring('https://'.length)}';
    }
    if (!input.startsWith('ws://') && !input.startsWith('wss://')) {
      return 'ws://$input';
    }
    return input;
  }

  static String _summarizeState(Ds4State s) {
    final pressed = <String>[];
    final map = s.buttons.toJson();
    for (final entry in map.entries) {
      if (entry.value == true) {
        pressed.add(entry.key);
      }
    }
    final btnSummary =
        pressed.isEmpty ? 'Buttons: none' : 'Buttons: ${pressed.join(', ')}';
    return '$btnSummary | '
        'L(${s.axes.leftStickX.toStringAsFixed(2)}, ${s.axes.leftStickY.toStringAsFixed(2)}) '
        'R(${s.axes.rightStickX.toStringAsFixed(2)}, ${s.axes.rightStickY.toStringAsFixed(2)}) | '
        'Bat: ${s.battery}%';
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelActiveTimers();
    unawaited(_closeSocketOnly());
    unawaited(_stateController.close());
    unawaited(_eventController.close());
    super.dispose();
  }
}
