import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ps4_remote_gamepad/models/action_event.dart';
import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';
import 'package:ps4_remote_gamepad/protocol/ds4_hid_parser.dart';
import 'package:ps4_remote_gamepad/protocol/ws_protocol.dart';
import 'package:ps4_remote_gamepad/services/controller_connection_service.dart';

void main() {
  group('WsProtocol JSON Codec', () {
    test('encodes and decodes controller_state frames accurately', () {
      final state = Ds4State(
        connected: true,
        connectionMode: ConnectionMode.websocket,
        source: 'physical_ds4',
        battery: 85,
        timestamp: DateTime.fromMillisecondsSinceEpoch(1735200000000),
        buttons: const Ds4Buttons(cross: true, l1: true, ps: true),
        axes: const Ds4Axes(
          leftStickX: -0.75,
          leftStickY: 0.25,
          rightStickX: 0.5,
          rightStickY: -0.5,
          l2: 0.4,
          r2: 0.9,
        ),
        touchpad: const Ds4Touchpad(
          touch1Active: true,
          touch1X: 1200,
          touch1Y: 512,
        ),
        imu: const Ds4Imu(gyroZ: 8.5, accelZ: 0.98),
      );

      final encoded = WsProtocol.encodeControllerState(state);
      final msg = WsProtocol.decode(encoded);

      expect(msg.type, equals(WsMessageType.controllerState));
      expect(msg.controllerState, isNotNull);
      expect(msg.controllerState!.connected, isTrue);
      expect(msg.controllerState!.source, equals('physical_ds4'));
      expect(msg.controllerState!.battery, equals(85));
      expect(msg.controllerState!.buttons.cross, isTrue);
      expect(msg.controllerState!.buttons.l1, isTrue);
      expect(msg.controllerState!.buttons.ps, isTrue);
      expect(msg.controllerState!.axes.leftStickX, closeTo(-0.75, 1e-6));
      expect(msg.controllerState!.axes.r2, closeTo(0.9, 1e-6));
      expect(msg.controllerState!.touchpad.touch1Active, isTrue);
      expect(msg.controllerState!.touchpad.touch1X, equals(1200));
      expect(msg.controllerState!.imu.accelZ, closeTo(0.98, 1e-6));
    });

    test('maps bridge gamepad_api connectionMode cleanly to ConnectionMode.websocket', () {
      final raw = jsonEncode(<String, dynamic>{
        'type': 'controller_state',
        'connected': true,
        'connectionMode': 'gamepad_api',
        'source': 'physical_ds4',
        'battery': 90,
      });

      final decoded = WsProtocol.decode(raw);
      expect(decoded.type, equals(WsMessageType.controllerState));
      expect(
        decoded.controllerState!.connectionMode,
        equals(ConnectionMode.websocket),
      );
    });

    test('encodes and decodes feedback_command with nested lightbar RGB', () {
      const feedback = Ds4Feedback(
        rumbleWeak: 90,
        rumbleStrong: 210,
        lightbarR: 79,
        lightbarG: 172,
        lightbarB: 254,
        flashOn: 10,
        flashOff: 20,
      );

      final raw = WsProtocol.encodeFeedbackCommand(feedback);
      final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
      expect(jsonMap['type'], equals('feedback_command'));
      expect((jsonMap['lightbar'] as Map<String, dynamic>)['r'], equals(79));

      final msg = WsProtocol.decode(raw);
      expect(msg.type, equals(WsMessageType.feedbackCommand));
      expect(msg.feedback, equals(feedback));
    });

    test('decodes connection_info and action_ack messages', () {
      final info = WsProtocol.decode(
        jsonEncode(<String, dynamic>{
          'type': 'connection_info',
          'message': 'DualShock 4 Bridge Ready (v1.0)',
        }),
      );
      expect(info.type, equals(WsMessageType.connectionInfo));
      expect(info.infoMessage, equals('DualShock 4 Bridge Ready (v1.0)'));

      final ack = WsProtocol.decode(
        jsonEncode(<String, dynamic>{
          'type': 'action_ack',
          'id': 'ack_42',
          'direction': 'sent',
          'summary': 'Button cross pressed',
          'rawReportHex': '01 80 80 80 80 28',
        }),
      );
      expect(ack.type, equals(WsMessageType.actionAck));
      expect(ack.actionEvent, isNotNull);
      expect(ack.actionEvent!.id, equals('ack_42'));
      expect(ack.actionEvent!.direction, equals(ActionDirection.sent));
      expect(ack.actionEvent!.rawHex, equals('01 80 80 80 80 28'));
    });
  });

  group('ControllerConnectionService — Simulator & Bidirectional WebSocket', () {
    test('supports local simulator mode, button/stick/touchpad updates, and raw HID injection', () async {
      final service = ControllerConnectionService();
      addTearDown(service.dispose);

      service.startSimulatorMode();
      expect(service.isConnected, isTrue);
      expect(service.connectionMode, equals(ConnectionMode.simulator));

      service.setButton('triangle', true);
      expect(service.state.buttons.triangle, isTrue);
      expect(service.state.buttons.isPressed('triangle'), isTrue);

      service.setLeftStick(0.65, -0.45);
      service.setRightStick(-0.25, 0.85);
      service.setTriggers(l2: 0.3, r2: 0.8);
      service.setTouchpad(active: true, x: 950, y: 420);

      expect(service.state.axes.leftStickX, closeTo(0.65, 1e-6));
      expect(service.state.axes.rightStickY, closeTo(0.85, 1e-6));
      expect(service.state.axes.l2, closeTo(0.3, 1e-6));
      expect(service.state.axes.r2, closeTo(0.8, 1e-6));
      expect(service.state.buttons.l2Btn, isTrue);
      expect(service.state.buttons.r2Btn, isTrue);
      expect(service.state.touchpad.touch1Active, isTrue);
      expect(service.state.touchpad.touch1X, equals(950));
      expect(service.state.touchpad.touch1Y, equals(420));

      const customFeedback = Ds4Feedback(
        rumbleWeak: 100,
        rumbleStrong: 200,
        lightbarR: 46,
        lightbarG: 229,
        lightbarB: 157,
      );
      service.sendFeedback(customFeedback);
      expect(service.feedback, equals(customFeedback));

      final incomingReport = Ds4HidParser.encodeUsbInputReport(
        Ds4State(
          connected: true,
          battery: 60,
          buttons: const Ds4Buttons(circle: true, dpadLeft: true),
        ),
      );
      service.injectRawHidReport(incomingReport);
      expect(service.state.buttons.circle, isTrue);
      expect(service.state.buttons.dpadLeft, isTrue);
      expect(service.state.battery, equals(60));
      expect(
        service.actionLog.any((e) => e.direction == ActionDirection.received),
        isTrue,
      );

      service.clearActionLog();
      expect(service.actionLog, isEmpty);

      await service.disconnect();
      expect(service.isConnected, isFalse);
      expect(service.connectionMode, equals(ConnectionMode.disconnected));
    });

    test('relays bidirectional actions and telemetry over a live WebSocket server', () async {
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      final receivedByServer = <Map<String, dynamic>>[];
      final serverReadyForPush = Completer<WebSocket>();

      server.transform(WebSocketTransformer()).listen((WebSocket ws) {
        if (!serverReadyForPush.isCompleted) {
          serverReadyForPush.complete(ws);
        }
        ws.add(
          jsonEncode(<String, dynamic>{
            'type': 'connection_info',
            'message': 'Connected to Mock PS4 Bridge',
          }),
        );
        ws.listen((dynamic raw) {
          if (raw is String) {
            receivedByServer.add(
              Map<String, dynamic>.from(jsonDecode(raw) as Map),
            );
          }
        });
      });

      final service = ControllerConnectionService();
      addTearDown(service.dispose);

      await service.connectWebSocket('ws://127.0.0.1:${server.port}/ws');
      expect(service.isConnected, isTrue);
      expect(service.connectionMode, equals(ConnectionMode.websocket));

      final serverClientSocket = await serverReadyForPush.future;

      service.setButton('cross', true);
      service.sendFeedback(
        const Ds4Feedback(lightbarR: 240, lightbarG: 147, lightbarB: 251),
      );

      // Push incoming physical DS4 telemetry from the bridge back to the Flutter app.
      serverClientSocket.add(
        jsonEncode(<String, dynamic>{
          'type': 'controller_state',
          'connected': true,
          'connectionMode': 'usb',
          'source': 'physical_ds4',
          'battery': 75,
          'buttons': const Ds4Buttons(square: true, r1: true).toJson(),
          'axes': const Ds4Axes(leftStickX: -0.5, r2: 1.0).toJson(),
          'touchpad': const Ds4Touchpad(
            touch1Active: true,
            touch1X: 400,
            touch1Y: 300,
          ).toJson(),
          'imu': const Ds4Imu(accelZ: 1.0).toJson(),
        }),
      );

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(
        receivedByServer.any((m) => m['type'] == 'send_action'),
        isTrue,
      );
      expect(
        receivedByServer.any((m) => m['type'] == 'feedback_command'),
        isTrue,
      );

      expect(service.state.buttons.square, isTrue);
      expect(service.state.buttons.r1, isTrue);
      expect(service.state.axes.leftStickX, closeTo(-0.5, 1e-6));
      expect(service.state.axes.r2, closeTo(1.0, 1e-6));
      expect(service.state.battery, equals(75));
      expect(service.state.touchpad.touch1X, equals(400));
    });
  });
}
