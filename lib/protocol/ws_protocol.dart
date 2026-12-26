import 'dart:convert';

import 'package:ps4_remote_gamepad/models/action_event.dart';
import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';
import 'package:ps4_remote_gamepad/protocol/ds4_hid_parser.dart';

/// Supported JSON frame types on the DualShock 4 WebSocket bridge (`ws://<host>:8765/ws`).
enum WsMessageType {
  controllerState,
  sendAction,
  feedbackCommand,
  injectHidReport,
  connectionInfo,
  actionAck,
  error,
  unknown,
}

/// Parsed representation of a bidirectional WebSocket bridge frame.
class WsMessage {
  final WsMessageType type;
  final String rawType;
  final Map<String, dynamic> data;
  final Ds4State? controllerState;
  final Ds4Feedback? feedback;
  final ActionEvent? actionEvent;
  final String? infoMessage;

  const WsMessage({
    required this.type,
    required this.rawType,
    required this.data,
    this.controllerState,
    this.feedback,
    this.actionEvent,
    this.infoMessage,
  });
}

/// JSON WebSocket wire protocol shared between Flutter and the Node.js DS4 Bridge.
class WsProtocol {
  const WsProtocol._();

  /// Encodes a `controller_state` JSON message matching [Ds4State] fields.
  static String encodeControllerState(Ds4State state, {String? source}) {
    final json = <String, dynamic>{
      'type': 'controller_state',
      ...state.toJson(),
      if (source != null) 'source': source,
    };
    return jsonEncode(json);
  }

  /// Encodes an outgoing `send_action` command (`button_press`, `axis_move`, `macro`, `state_update`).
  static String encodeSendAction({
    required String action,
    required Map<String, dynamic> payload,
  }) {
    return jsonEncode(<String, dynamic>{
      'type': 'send_action',
      'action': action,
      'payload': payload,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Encodes an outgoing/incoming `feedback_command` for DualShock 4 rumble & RGB lightbar.
  static String encodeFeedbackCommand(Ds4Feedback feedback) {
    return jsonEncode(<String, dynamic>{
      'type': 'feedback_command',
      'rumbleWeak': feedback.rumbleWeak.clamp(0, 255),
      'rumbleStrong': feedback.rumbleStrong.clamp(0, 255),
      'lightbar': <String, int>{
        'r': feedback.lightbarR.clamp(0, 255),
        'g': feedback.lightbarG.clamp(0, 255),
        'b': feedback.lightbarB.clamp(0, 255),
      },
      'flashOn': feedback.flashOn.clamp(0, 255),
      'flashOff': feedback.flashOff.clamp(0, 255),
    });
  }

  /// Encodes an `inject_hid_report` packet containing raw DualShock 4 HID bytes as hex.
  static String encodeInjectHidReport(
    List<int> bytes, {
    bool bluetooth = false,
  }) {
    return jsonEncode(<String, dynamic>{
      'type': 'inject_hid_report',
      'hex': Ds4HidParser.toHex(bytes, separator: ''),
      'bluetooth': bluetooth,
    });
  }

  /// Decodes an incoming JSON WebSocket text frame into a typed [WsMessage].
  static WsMessage decode(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('WebSocket JSON message must be an object.');
    }
    final map = Map<String, dynamic>.from(decoded);
    final rawType = (map['type'] ?? '').toString();

    switch (rawType) {
      case 'controller_state':
        final stateMap = map['state'] is Map
            ? Map<String, dynamic>.from(map['state'] as Map)
            : map;
        return WsMessage(
          type: WsMessageType.controllerState,
          rawType: rawType,
          data: map,
          controllerState: Ds4State.fromJson(stateMap),
        );

      case 'feedback_command':
        final feedbackMap = map['feedback'] is Map
            ? Map<String, dynamic>.from(map['feedback'] as Map)
            : map;
        return WsMessage(
          type: WsMessageType.feedbackCommand,
          rawType: rawType,
          data: map,
          feedback: Ds4Feedback.fromJson(feedbackMap),
        );

      case 'send_action':
        return WsMessage(
          type: WsMessageType.sendAction,
          rawType: rawType,
          data: map,
        );

      case 'inject_hid_report':
        return WsMessage(
          type: WsMessageType.injectHidReport,
          rawType: rawType,
          data: map,
        );

      case 'connection_info':
        final message = (map['message'] ??
                map['status'] ??
                map['deviceName'] ??
                'Connected to DualShock 4 Bridge')
            .toString();
        return WsMessage(
          type: WsMessageType.connectionInfo,
          rawType: rawType,
          data: map,
          infoMessage: message,
        );

      case 'action_ack':
        final rawDir = map['direction']?.toString().toLowerCase();
        final direction = switch (rawDir) {
          'received' => ActionDirection.received,
          'sent' => ActionDirection.sent,
          _ => ActionDirection.system,
        };
        final summary =
            (map['summary'] ?? map['title'] ?? 'Bridge Action Ack').toString();
        final rawHex = (map['rawReportHex'] ?? map['rawHex'])?.toString();
        return WsMessage(
          type: WsMessageType.actionAck,
          rawType: rawType,
          data: map,
          actionEvent: ActionEvent(
            id: (map['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
            direction: direction,
            title: summary,
            detail: (map['detail'] ?? summary).toString(),
            rawHex: rawHex,
          ),
        );

      case 'error':
        return WsMessage(
          type: WsMessageType.error,
          rawType: rawType,
          data: map,
          infoMessage: (map['message'] ?? map['error'] ?? 'Bridge error')
              .toString(),
        );

      default:
        return WsMessage(
          type: WsMessageType.unknown,
          rawType: rawType,
          data: map,
        );
    }
  }
}
