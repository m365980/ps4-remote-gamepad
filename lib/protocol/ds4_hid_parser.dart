import 'dart:typed_data';

import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/models/ds4_state.dart';

/// Real Sony DualShock 4 (VID `0x054C`, PID `0x05C4` / `0x09CC`) binary HID codec.
///
/// Supports:
/// - Decoding 64-byte USB input reports (`0x01`) and 78-byte Bluetooth input reports (`0x11`)
/// - Encoding synthetic 64-byte USB (`0x01`) and 78-byte Bluetooth (`0x11`) input reports from [Ds4State]
/// - Encoding 32-byte USB output reports (`0x05`) and 78-byte Bluetooth output reports (`0x11`
///   with IEEE 802.3 CRC-32 over `[0xA2, ...payload]`) from [Ds4Feedback]
class Ds4HidParser {
  static const int usbInputReportId = 0x01;
  static const int usbOutputReportId = 0x05;
  static const int btReportId = 0x11;

  static const int usbInputReportLength = 64;
  static const int btInputReportLength = 78;
  static const int usbOutputReportLength = 32;
  static const int btOutputReportLength = 78;

  static const int btInputSeed = 0xA1;
  static const int btOutputSeed = 0xA2;

  static const double gyroScale = 16.0;
  static const double accelScale = 8192.0;

  const Ds4HidParser._();

  /// Decodes a DualShock 4 USB (`0x01`, 64-byte) or Bluetooth (`0x11`, 78-byte) input report.
  static Ds4State parseInputReport(
    List<int> bytes, {
    bool? bluetooth,
    bool verifyCrc = false,
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('Empty DS4 HID input report.');
    }

    final reportId = bytes[0] & 0xFF;
    final isBt = bluetooth ?? (reportId == btReportId);

    if (isBt) {
      if (reportId != btReportId) {
        throw FormatException(
          'Expected Bluetooth report ID 0x11, got 0x${reportId.toRadixString(16).padLeft(2, '0')}.',
        );
      }
      if (bytes.length < btInputReportLength) {
        throw FormatException(
          'Bluetooth DS4 input report requires at least $btInputReportLength bytes, got ${bytes.length}.',
        );
      }
      if (verifyCrc && !verifyBluetoothInputCrc(bytes)) {
        throw const FormatException(
          'Invalid CRC-32 checksum on Bluetooth DS4 input report.',
        );
      }
    } else {
      if (reportId != usbInputReportId) {
        throw FormatException(
          'Expected USB report ID 0x01, got 0x${reportId.toRadixString(16).padLeft(2, '0')}.',
        );
      }
      if (bytes.length < usbInputReportLength) {
        throw FormatException(
          'USB DS4 input report requires at least $usbInputReportLength bytes, got ${bytes.length}.',
        );
      }
    }

    // Bluetooth 0x11 input report shifts the USB payload by +2 header bytes.
    final offset = isBt ? 2 : 0;

    final lx = decodeStickByte(bytes[offset + 1]);
    final ly = decodeStickByte(bytes[offset + 2]);
    final rx = decodeStickByte(bytes[offset + 3]);
    final ry = decodeStickByte(bytes[offset + 4]);

    final b5 = bytes[offset + 5] & 0xFF;
    final b6 = bytes[offset + 6] & 0xFF;
    final b7 = bytes[offset + 7] & 0xFF;

    final hat = b5 & 0x0F;
    final dpadUp = hat == 0 || hat == 1 || hat == 7;
    final dpadRight = hat == 1 || hat == 2 || hat == 3;
    final dpadDown = hat == 3 || hat == 4 || hat == 5;
    final dpadLeft = hat == 5 || hat == 6 || hat == 7;

    final buttons = Ds4Buttons(
      square: (b5 & 0x10) != 0,
      cross: (b5 & 0x20) != 0,
      circle: (b5 & 0x40) != 0,
      triangle: (b5 & 0x80) != 0,
      l1: (b6 & 0x01) != 0,
      r1: (b6 & 0x02) != 0,
      l2Btn: (b6 & 0x04) != 0,
      r2Btn: (b6 & 0x08) != 0,
      share: (b6 & 0x10) != 0,
      options: (b6 & 0x20) != 0,
      l3: (b6 & 0x40) != 0,
      r3: (b6 & 0x80) != 0,
      ps: (b7 & 0x01) != 0,
      touchpadClick: (b7 & 0x02) != 0,
      dpadUp: dpadUp,
      dpadDown: dpadDown,
      dpadLeft: dpadLeft,
      dpadRight: dpadRight,
    );

    final l2 = (bytes[offset + 8] & 0xFF) / 255.0;
    final r2 = (bytes[offset + 9] & 0xFF) / 255.0;

    final gyroX = _readInt16LE(bytes, offset + 13) / gyroScale;
    final gyroY = _readInt16LE(bytes, offset + 15) / gyroScale;
    final gyroZ = _readInt16LE(bytes, offset + 17) / gyroScale;

    final accelX = _readInt16LE(bytes, offset + 19) / accelScale;
    final accelY = _readInt16LE(bytes, offset + 21) / accelScale;
    final accelZ = _readInt16LE(bytes, offset + 23) / accelScale;

    final batteryNibble = bytes[offset + 30] & 0x0F;
    final battery = (batteryNibble * 10).clamp(0, 100);

    final touch1 = _decodeTouchPoint(bytes, offset + 35);
    final touch2 = _decodeTouchPoint(bytes, offset + 39);

    return Ds4State(
      connected: true,
      connectionMode: isBt ? ConnectionMode.bluetooth : ConnectionMode.usb,
      source: isBt ? 'physical_ds4_bt' : 'physical_ds4_usb',
      battery: battery,
      timestamp: DateTime.now(),
      buttons: buttons,
      axes: Ds4Axes(
        leftStickX: lx,
        leftStickY: ly,
        rightStickX: rx,
        rightStickY: ry,
        l2: l2,
        r2: r2,
      ),
      touchpad: Ds4Touchpad(
        touch1Active: touch1.active,
        touch1X: touch1.x,
        touch1Y: touch1.y,
        touch2Active: touch2.active,
        touch2X: touch2.x,
        touch2Y: touch2.y,
      ),
      imu: Ds4Imu(
        gyroX: gyroX,
        gyroY: gyroY,
        gyroZ: gyroZ,
        accelX: accelX,
        accelY: accelY,
        accelZ: accelZ,
      ),
    );
  }

  /// Alias for [parseInputReport].
  static Ds4State decodeInputReport(
    List<int> bytes, {
    bool? bluetooth,
    bool verifyCrc = false,
  }) {
    return parseInputReport(
      bytes,
      bluetooth: bluetooth,
      verifyCrc: verifyCrc,
    );
  }

  /// Encodes a synthetic 64-byte DualShock 4 USB input report (`0x01`) from [state].
  static Uint8List encodeUsbInputReport(Ds4State state, {int counter = 0}) {
    final buf = Uint8List(usbInputReportLength);
    buf[0] = usbInputReportId;
    _writeInputPayload(buf, 0, state, counter: counter, usbCable: true);
    return buf;
  }

  /// Encodes a synthetic 78-byte DualShock 4 Bluetooth input report (`0x11`) from [state],
  /// appending the IEEE 802.3 CRC-32 computed over `[0xA1, ...report[0..73]]`.
  static Uint8List encodeBluetoothInputReport(
    Ds4State state, {
    int counter = 0,
  }) {
    final buf = Uint8List(btInputReportLength);
    buf[0] = btReportId;
    buf[1] = 0xC0;
    buf[2] = 0x00;
    _writeInputPayload(buf, 2, state, counter: counter, usbCable: false);

    final crc = computeCrc32WithSeed(btInputSeed, buf.sublist(0, 74));
    _writeUint32LE(buf, 74, crc);
    return buf;
  }

  static void _writeInputPayload(
    Uint8List buf,
    int offset,
    Ds4State state, {
    required int counter,
    required bool usbCable,
  }) {
    buf[offset + 1] = encodeStickByte(state.axes.leftStickX);
    buf[offset + 2] = encodeStickByte(state.axes.leftStickY);
    buf[offset + 3] = encodeStickByte(state.axes.rightStickX);
    buf[offset + 4] = encodeStickByte(state.axes.rightStickY);

    final b = state.buttons;
    final hat = _encodeDpadHat(b);
    int b5 = hat & 0x0F;
    if (b.square) {
      b5 |= 0x10;
    }
    if (b.cross) {
      b5 |= 0x20;
    }
    if (b.circle) {
      b5 |= 0x40;
    }
    if (b.triangle) {
      b5 |= 0x80;
    }
    buf[offset + 5] = b5;

    int b6 = 0;
    if (b.l1) {
      b6 |= 0x01;
    }
    if (b.r1) {
      b6 |= 0x02;
    }
    if (b.l2Btn) {
      b6 |= 0x04;
    }
    if (b.r2Btn) {
      b6 |= 0x08;
    }
    if (b.share) {
      b6 |= 0x10;
    }
    if (b.options) {
      b6 |= 0x20;
    }
    if (b.l3) {
      b6 |= 0x40;
    }
    if (b.r3) {
      b6 |= 0x80;
    }
    buf[offset + 6] = b6;

    int b7 = ((counter & 0x3F) << 2);
    if (b.ps) {
      b7 |= 0x01;
    }
    if (b.touchpadClick) {
      b7 |= 0x02;
    }
    buf[offset + 7] = b7;

    buf[offset + 8] = (state.axes.l2.clamp(0.0, 1.0) * 255.0).round();
    buf[offset + 9] = (state.axes.r2.clamp(0.0, 1.0) * 255.0).round();

    _writeInt16LE(buf, offset + 13, (state.imu.gyroX * gyroScale).round());
    _writeInt16LE(buf, offset + 15, (state.imu.gyroY * gyroScale).round());
    _writeInt16LE(buf, offset + 17, (state.imu.gyroZ * gyroScale).round());

    _writeInt16LE(buf, offset + 19, (state.imu.accelX * accelScale).round());
    _writeInt16LE(buf, offset + 21, (state.imu.accelY * accelScale).round());
    _writeInt16LE(buf, offset + 23, (state.imu.accelZ * accelScale).round());

    final batteryNibble = (state.battery.clamp(0, 100) / 10.0).round().clamp(
          0,
          10,
        );
    buf[offset + 30] = (usbCable ? 0x10 : 0x00) | batteryNibble;

    buf[offset + 33] = 0x01; // 1 touch frame
    buf[offset + 34] = counter & 0xFF;

    _encodeTouchPoint(
      buf,
      offset + 35,
      active: state.touchpad.touch1Active,
      x: state.touchpad.touch1X,
      y: state.touchpad.touch1Y,
      trackingId: 1,
    );
    _encodeTouchPoint(
      buf,
      offset + 39,
      active: state.touchpad.touch2Active,
      x: state.touchpad.touch2X,
      y: state.touchpad.touch2Y,
      trackingId: 2,
    );
  }

  /// Encodes a 32-byte DualShock 4 USB output report (`0x05`) for rumble and lightbar RGB.
  static Uint8List encodeUsbOutputReport(Ds4Feedback feedback) {
    final out = Uint8List(usbOutputReportLength);
    out[0] = usbOutputReportId;
    out[1] = 0xFF; // Enable rumble + lightbar + flash update
    out[2] = 0x04;
    out[3] = 0x00;
    out[4] = feedback.rumbleWeak.clamp(0, 255);
    out[5] = feedback.rumbleStrong.clamp(0, 255);
    out[6] = feedback.lightbarR.clamp(0, 255);
    out[7] = feedback.lightbarG.clamp(0, 255);
    out[8] = feedback.lightbarB.clamp(0, 255);
    out[9] = feedback.flashOn.clamp(0, 255);
    out[10] = feedback.flashOff.clamp(0, 255);
    return out;
  }

  /// Encodes a 78-byte DualShock 4 Bluetooth output report (`0x11`) with IEEE 802.3
  /// CRC-32 appended over `[0xA2, ...payload[0..73]]`.
  static Uint8List encodeBluetoothOutputReport(Ds4Feedback feedback) {
    final out = Uint8List(btOutputReportLength);
    out[0] = btReportId;
    out[1] = 0xC0;
    out[2] = 0x00;
    out[3] = 0x07; // Enable rumble (0x01) | lightbar (0x02) | flash (0x04)
    out[4] = 0x00;
    out[5] = 0x00;
    out[6] = feedback.rumbleWeak.clamp(0, 255);
    out[7] = feedback.rumbleStrong.clamp(0, 255);
    out[8] = feedback.lightbarR.clamp(0, 255);
    out[9] = feedback.lightbarG.clamp(0, 255);
    out[10] = feedback.lightbarB.clamp(0, 255);
    out[11] = feedback.flashOn.clamp(0, 255);
    out[12] = feedback.flashOff.clamp(0, 255);

    final crc = computeCrc32WithSeed(btOutputSeed, out.sublist(0, 74));
    _writeUint32LE(out, 74, crc);
    return out;
  }

  /// Decodes a 32-byte USB (`0x05`) or 78-byte Bluetooth (`0x11`) output report back into [Ds4Feedback].
  static Ds4Feedback decodeOutputReport(
    List<int> bytes, {
    bool verifyCrc = false,
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('Empty DS4 output report.');
    }
    final reportId = bytes[0] & 0xFF;
    if (reportId == usbOutputReportId) {
      if (bytes.length < usbOutputReportLength) {
        throw FormatException(
          'USB output report requires $usbOutputReportLength bytes, got ${bytes.length}.',
        );
      }
      return Ds4Feedback(
        rumbleWeak: bytes[4] & 0xFF,
        rumbleStrong: bytes[5] & 0xFF,
        lightbarR: bytes[6] & 0xFF,
        lightbarG: bytes[7] & 0xFF,
        lightbarB: bytes[8] & 0xFF,
        flashOn: bytes[9] & 0xFF,
        flashOff: bytes[10] & 0xFF,
      );
    }
    if (reportId == btReportId) {
      if (bytes.length < btOutputReportLength) {
        throw FormatException(
          'Bluetooth output report requires $btOutputReportLength bytes, got ${bytes.length}.',
        );
      }
      if (verifyCrc && !verifyBluetoothOutputCrc(bytes)) {
        throw const FormatException(
          'Invalid CRC-32 checksum on Bluetooth DS4 output report.',
        );
      }
      return Ds4Feedback(
        rumbleWeak: bytes[6] & 0xFF,
        rumbleStrong: bytes[7] & 0xFF,
        lightbarR: bytes[8] & 0xFF,
        lightbarG: bytes[9] & 0xFF,
        lightbarB: bytes[10] & 0xFF,
        flashOn: bytes[11] & 0xFF,
        flashOff: bytes[12] & 0xFF,
      );
    }
    throw FormatException(
      'Unsupported DS4 output report ID: 0x${reportId.toRadixString(16).padLeft(2, '0')}.',
    );
  }

  /// Maps raw DS4 stick byte `0x00..0xFF` (`0x80` = center) to `-1.0..1.0`.
  static double decodeStickByte(int rawByte) {
    final b = rawByte & 0xFF;
    if (b == 0x80) {
      return 0.0;
    }
    if (b < 0x80) {
      return ((b - 128) / 128.0).clamp(-1.0, 1.0);
    }
    return ((b - 128) / 127.0).clamp(-1.0, 1.0);
  }

  /// Maps normalized stick value `-1.0..1.0` to raw DS4 byte `0x00..0xFF` (`0x80` = center).
  static int encodeStickByte(double normalized) {
    final clamped = normalized.clamp(-1.0, 1.0);
    if (clamped == 0.0) {
      return 0x80;
    }
    if (clamped < 0.0) {
      return (128 + clamped * 128.0).round().clamp(0, 128);
    }
    return (128 + clamped * 127.0).round().clamp(128, 255);
  }

  /// Computes standard IEEE 802.3 CRC-32 over [bytes].
  static int computeCrc32(List<int> bytes) {
    int crc = 0xFFFFFFFF;
    for (final rawByte in bytes) {
      crc ^= (rawByte & 0xFF);
      for (int bit = 0; bit < 8; bit++) {
        if ((crc & 1) != 0) {
          crc = ((crc >>> 1) ^ 0xEDB88320) & 0xFFFFFFFF;
        } else {
          crc = (crc >>> 1) & 0xFFFFFFFF;
        }
      }
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  /// Computes IEEE 802.3 CRC-32 prefixed with a 1-byte Bluetooth HID transaction [seed]
  /// (`0xA1` for input reports, `0xA2` for output reports).
  static int computeCrc32WithSeed(int seed, List<int> payload) {
    final combined = Uint8List(payload.length + 1);
    combined[0] = seed & 0xFF;
    combined.setRange(1, combined.length, payload);
    return computeCrc32(combined);
  }

  /// Verifies the trailing little-endian CRC-32 of a 78-byte Bluetooth output report (`0xA2` seed).
  static bool verifyBluetoothOutputCrc(List<int> report) {
    if (report.length < btOutputReportLength) {
      return false;
    }
    final expected = computeCrc32WithSeed(btOutputSeed, report.sublist(0, 74));
    final actual = _readUint32LE(report, 74);
    return expected == actual;
  }

  /// Verifies the trailing little-endian CRC-32 of a 78-byte Bluetooth input report (`0xA1` seed).
  static bool verifyBluetoothInputCrc(List<int> report) {
    if (report.length < btInputReportLength) {
      return false;
    }
    final expected = computeCrc32WithSeed(btInputSeed, report.sublist(0, 74));
    final actual = _readUint32LE(report, 74);
    return expected == actual;
  }

  /// Formats bytes as uppercase hexadecimal string.
  static String toHex(List<int> bytes, {String separator = ' '}) {
    return bytes
        .map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(separator);
  }

  /// Parses a hex string (with optional spaces, colons, or `0x` prefixes) into a [Uint8List].
  static Uint8List fromHex(String hex) {
    final cleaned = hex
        .replaceAll('0x', '')
        .replaceAll('0X', '')
        .replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    if (cleaned.isEmpty) {
      return Uint8List(0);
    }
    if (cleaned.length.isOdd) {
      throw const FormatException('Hex string must have an even number of digits.');
    }
    final out = Uint8List(cleaned.length ~/ 2);
    for (int i = 0; i < out.length; i++) {
      out[i] = int.parse(cleaned.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static int _encodeDpadHat(Ds4Buttons b) {
    if (b.dpadUp && b.dpadRight) {
      return 1;
    }
    if (b.dpadDown && b.dpadRight) {
      return 3;
    }
    if (b.dpadDown && b.dpadLeft) {
      return 5;
    }
    if (b.dpadUp && b.dpadLeft) {
      return 7;
    }
    if (b.dpadUp) {
      return 0;
    }
    if (b.dpadRight) {
      return 2;
    }
    if (b.dpadDown) {
      return 4;
    }
    if (b.dpadLeft) {
      return 6;
    }
    return 8; // Neutral
  }

  static ({bool active, int x, int y}) _decodeTouchPoint(
    List<int> bytes,
    int index,
  ) {
    final b0 = bytes[index] & 0xFF;
    final b1 = bytes[index + 1] & 0xFF;
    final b2 = bytes[index + 2] & 0xFF;
    final b3 = bytes[index + 3] & 0xFF;

    final active = (b0 & 0x80) == 0;
    final rawX = b1 | ((b2 & 0x0F) << 8);
    final rawY = ((b2 & 0xF0) >> 4) | (b3 << 4);

    if (!active && (rawX > Ds4Touchpad.maxX || rawY > Ds4Touchpad.maxY)) {
      return (active: false, x: 0, y: 0);
    }

    return (
      active: active,
      x: rawX.clamp(0, Ds4Touchpad.maxX),
      y: rawY.clamp(0, Ds4Touchpad.maxY),
    );
  }

  static void _encodeTouchPoint(
    Uint8List buf,
    int index, {
    required bool active,
    required int x,
    required int y,
    required int trackingId,
  }) {
    final cx = x.clamp(0, Ds4Touchpad.maxX);
    final cy = y.clamp(0, Ds4Touchpad.maxY);
    buf[index] = active ? (trackingId & 0x7F) : 0x80;
    buf[index + 1] = cx & 0xFF;
    buf[index + 2] = ((cx >> 8) & 0x0F) | ((cy & 0x0F) << 4);
    buf[index + 3] = (cy >> 4) & 0xFF;
  }

  static int _readInt16LE(List<int> bytes, int index) {
    final low = bytes[index] & 0xFF;
    final high = bytes[index + 1] & 0xFF;
    final raw = low | (high << 8);
    return (raw & 0x8000) != 0 ? raw - 0x10000 : raw;
  }

  static void _writeInt16LE(Uint8List buf, int index, int value) {
    final clamped = value.clamp(-32768, 32767);
    final unsigned = clamped < 0 ? clamped + 0x10000 : clamped;
    buf[index] = unsigned & 0xFF;
    buf[index + 1] = (unsigned >> 8) & 0xFF;
  }

  static int _readUint32LE(List<int> bytes, int index) {
    return (bytes[index] & 0xFF) |
        ((bytes[index + 1] & 0xFF) << 8) |
        ((bytes[index + 2] & 0xFF) << 16) |
        ((bytes[index + 3] & 0xFF) << 24);
  }

  static void _writeUint32LE(Uint8List buf, int index, int value) {
    buf[index] = value & 0xFF;
    buf[index + 1] = (value >> 8) & 0xFF;
    buf[index + 2] = (value >> 16) & 0xFF;
    buf[index + 3] = (value >> 24) & 0xFF;
  }
}
