import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';
import 'package:ps4_remote_gamepad/protocol/ds4_hid_parser.dart';

void main() {
  group('Ds4HidParser — IEEE 802.3 CRC-32', () {
    test('matches standard IEEE 802.3 check vector for "123456789"', () {
      final ascii = utf8.encode('123456789');
      expect(Ds4HidParser.computeCrc32(ascii), equals(0xCBF43926));
    });

    test('validates and detects corruption on 78-byte Bluetooth output report', () {
      const feedback = Ds4Feedback(
        rumbleWeak: 120,
        rumbleStrong: 240,
        lightbarR: 46,
        lightbarG: 229,
        lightbarB: 157,
        flashOn: 20,
        flashOff: 40,
      );

      final report = Ds4HidParser.encodeBluetoothOutputReport(feedback);
      expect(report.length, equals(78));
      expect(report[0], equals(0x11));
      expect(Ds4HidParser.verifyBluetoothOutputCrc(report), isTrue);

      final corrupted = Uint8List.fromList(report);
      corrupted[8] ^= 0xFF;
      expect(Ds4HidParser.verifyBluetoothOutputCrc(corrupted), isFalse);
      expect(
        () => Ds4HidParser.decodeOutputReport(corrupted, verifyCrc: true),
        throwsFormatException,
      );
    });
  });

  group('Ds4HidParser — 64-byte USB Input Report (0x01)', () {
    test('decodes neutral resting DualShock 4 USB report accurately', () {
      final packet = Uint8List(64);
      packet[0] = 0x01;
      packet[1] = 0x80; // LX center
      packet[2] = 0x80; // LY center
      packet[3] = 0x80; // RX center
      packet[4] = 0x80; // RY center
      packet[5] = 0x08; // D-pad neutral (8)
      packet[23] = 0x00; // accelZ = 8192 (0x2000 LE) -> 1.0g
      packet[24] = 0x20;
      packet[30] = 0x1A; // USB cable + battery nibble 10 -> 100%
      packet[35] = 0x80; // Touch 1 inactive
      packet[39] = 0x80; // Touch 2 inactive

      final state = Ds4HidParser.parseInputReport(packet);
      expect(state.connected, isTrue);
      expect(state.connectionMode, equals(ConnectionMode.usb));
      expect(state.battery, equals(100));
      expect(state.axes.leftStickX, equals(0.0));
      expect(state.axes.leftStickY, equals(0.0));
      expect(state.axes.rightStickX, equals(0.0));
      expect(state.axes.rightStickY, equals(0.0));
      expect(state.axes.l2, equals(0.0));
      expect(state.axes.r2, equals(0.0));
      expect(state.imu.accelZ, closeTo(1.0, 1e-6));
      expect(state.touchpad.touch1Active, isFalse);
      expect(state.touchpad.touch2Active, isFalse);
      expect(state.buttons, equals(const Ds4Buttons()));
    });

    test('decodes sticks, all buttons, D-pad diagonals, triggers, IMU, and 12-bit touchpad', () {
      final original = Ds4State(
        connected: true,
        connectionMode: ConnectionMode.usb,
        source: 'physical_ds4_usb',
        battery: 80,
        buttons: const Ds4Buttons(
          cross: true,
          triangle: true,
          l1: true,
          r2Btn: true,
          options: true,
          r3: true,
          ps: true,
          touchpadClick: true,
          dpadDown: true,
          dpadRight: true, // hat = 3 (down-right)
        ),
        axes: const Ds4Axes(
          leftStickX: -1.0,
          leftStickY: 1.0,
          rightStickX: -0.5,
          rightStickY: 0.0,
          l2: 0.0,
          r2: 1.0,
        ),
        touchpad: const Ds4Touchpad(
          touch1Active: true,
          touch1X: 1543,
          touch1Y: 729,
          touch2Active: true,
          touch2X: 1919,
          touch2Y: 941,
        ),
        imu: const Ds4Imu(
          gyroX: 15.5,
          gyroY: -32.0,
          gyroZ: 4.25,
          accelX: -0.25,
          accelY: 0.5,
          accelZ: 1.0,
        ),
      );

      final encoded = Ds4HidParser.encodeUsbInputReport(original, counter: 7);
      expect(encoded.length, equals(64));
      expect(encoded[0], equals(0x01));

      final decoded = Ds4HidParser.parseInputReport(encoded);
      expect(decoded.connectionMode, equals(ConnectionMode.usb));
      expect(decoded.battery, equals(80));
      expect(decoded.buttons, equals(original.buttons));
      expect(decoded.axes.leftStickX, closeTo(-1.0, 0.01));
      expect(decoded.axes.leftStickY, closeTo(1.0, 0.01));
      expect(decoded.axes.rightStickX, closeTo(-0.5, 0.01));
      expect(decoded.axes.rightStickY, equals(0.0));
      expect(decoded.axes.l2, equals(0.0));
      expect(decoded.axes.r2, closeTo(1.0, 0.001));

      expect(decoded.touchpad.touch1Active, isTrue);
      expect(decoded.touchpad.touch1X, equals(1543));
      expect(decoded.touchpad.touch1Y, equals(729));
      expect(decoded.touchpad.touch2Active, isTrue);
      expect(decoded.touchpad.touch2X, equals(1919));
      expect(decoded.touchpad.touch2Y, equals(941));

      expect(decoded.imu.gyroX, closeTo(15.5, 0.1));
      expect(decoded.imu.gyroY, closeTo(-32.0, 0.1));
      expect(decoded.imu.gyroZ, closeTo(4.25, 0.1));
      expect(decoded.imu.accelX, closeTo(-0.25, 0.001));
      expect(decoded.imu.accelY, closeTo(0.5, 0.001));
      expect(decoded.imu.accelZ, closeTo(1.0, 0.001));
    });

    test('decodes all 8 D-pad hat directions plus neutral', () {
      const expectedDirections = <int, (bool, bool, bool, bool)>{
        0: (true, false, false, false), // Up
        1: (true, false, false, true), // Up-Right
        2: (false, false, false, true), // Right
        3: (false, true, false, true), // Down-Right
        4: (false, true, false, false), // Down
        5: (false, true, true, false), // Down-Left
        6: (false, false, true, false), // Left
        7: (true, false, true, false), // Up-Left
        8: (false, false, false, false), // Neutral
      };

      for (final entry in expectedDirections.entries) {
        final packet = Uint8List(64);
        packet[0] = 0x01;
        packet[1] = 0x80;
        packet[2] = 0x80;
        packet[3] = 0x80;
        packet[4] = 0x80;
        packet[5] = entry.key;
        packet[35] = 0x80;
        packet[39] = 0x80;

        final parsed = Ds4HidParser.parseInputReport(packet);
        final (up, down, left, right) = entry.value;
        expect(parsed.buttons.dpadUp, equals(up), reason: 'hat=${entry.key}');
        expect(parsed.buttons.dpadDown, equals(down), reason: 'hat=${entry.key}');
        expect(parsed.buttons.dpadLeft, equals(left), reason: 'hat=${entry.key}');
        expect(parsed.buttons.dpadRight, equals(right), reason: 'hat=${entry.key}');
      }
    });
  });

  group('Ds4HidParser — 78-byte Bluetooth Input Report (0x11)', () {
    test('round-trips 78-byte Bluetooth input report with 2-byte header offset and CRC-32', () {
      final state = Ds4State(
        connected: true,
        connectionMode: ConnectionMode.bluetooth,
        battery: 70,
        buttons: const Ds4Buttons(
          circle: true,
          square: true,
          l2Btn: true,
          share: true,
          l3: true,
          dpadUp: true,
          dpadLeft: true,
        ),
        axes: const Ds4Axes(
          leftStickX: 1.0,
          leftStickY: -1.0,
          rightStickX: 0.0,
          rightStickY: 1.0,
          l2: 0.5,
          r2: 0.2,
        ),
        touchpad: const Ds4Touchpad(
          touch1Active: true,
          touch1X: 960,
          touch1Y: 471,
        ),
      );

      final btPacket = Ds4HidParser.encodeBluetoothInputReport(state);
      expect(btPacket.length, equals(78));
      expect(btPacket[0], equals(0x11));
      expect(Ds4HidParser.verifyBluetoothInputCrc(btPacket), isTrue);

      final parsed = Ds4HidParser.parseInputReport(
        btPacket,
        bluetooth: true,
        verifyCrc: true,
      );
      expect(parsed.connectionMode, equals(ConnectionMode.bluetooth));
      expect(parsed.battery, equals(70));
      expect(parsed.buttons, equals(state.buttons));
      expect(parsed.axes.leftStickX, closeTo(1.0, 0.01));
      expect(parsed.axes.leftStickY, closeTo(-1.0, 0.01));
      expect(parsed.axes.l2, closeTo(0.5, 0.01));
      expect(parsed.touchpad.touch1Active, isTrue);
      expect(parsed.touchpad.touch1X, equals(960));
      expect(parsed.touchpad.touch1Y, equals(471));
    });
  });

  group('Ds4HidParser — Output Reports & Hex Utilities', () {
    test('encodes and decodes 32-byte USB (0x05) and 78-byte BT (0x11) output reports', () {
      const feedback = Ds4Feedback(
        rumbleWeak: 64,
        rumbleStrong: 192,
        lightbarR: 255,
        lightbarG: 94,
        lightbarB: 98,
        flashOn: 15,
        flashOff: 30,
      );

      final usbOut = Ds4HidParser.encodeUsbOutputReport(feedback);
      expect(usbOut.length, equals(32));
      expect(usbOut[0], equals(0x05));
      expect(Ds4HidParser.decodeOutputReport(usbOut), equals(feedback));

      final btOut = Ds4HidParser.encodeBluetoothOutputReport(feedback);
      expect(btOut.length, equals(78));
      expect(btOut[0], equals(0x11));
      expect(
        Ds4HidParser.decodeOutputReport(btOut, verifyCrc: true),
        equals(feedback),
      );
    });

    test('converts byte buffers to and from formatted hex strings', () {
      final original = Uint8List.fromList(<int>[0x05, 0xFF, 0x04, 0x00, 0xAB]);
      final hex = Ds4HidParser.toHex(original);
      expect(hex, equals('05 FF 04 00 AB'));
      expect(Ds4HidParser.fromHex(hex), equals(original));
      expect(Ds4HidParser.fromHex('0x05ff0400ab'), equals(original));
    });

    test('throws FormatException on truncated or invalid report IDs', () {
      expect(() => Ds4HidParser.parseInputReport(<int>[]), throwsFormatException);
      expect(
        () => Ds4HidParser.parseInputReport(Uint8List(10)..[0] = 0x01),
        throwsFormatException,
      );
      expect(
        () => Ds4HidParser.parseInputReport(Uint8List(64)..[0] = 0x99),
        throwsFormatException,
      );
    });
  });
}
