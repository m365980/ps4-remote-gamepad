/**
 * DualShock 4 (CUH-ZCT1 / CUH-ZCT2) Binary HID Protocol Codec
 *
 * Zero-dependency implementation of Sony PlayStation 4 DualShock 4 USB & Bluetooth
 * HID input report decoding and output report (rumble + RGB lightbar + flash) encoding.
 */

export const SONY_VENDOR_ID = 0x054c;
export const DS4_PRODUCT_IDS = [
  0x05c4, // DualShock 4 v1 (CUH-ZCT1x)
  0x09cc, // DualShock 4 v2 (CUH-ZCT2x)
  0x0ba0, // Sony DualShock 4 USB Wireless Adapter
];

export const USB_INPUT_REPORT_ID = 0x01;
export const USB_INPUT_REPORT_LENGTH = 64;

export const BT_INPUT_REPORT_ID = 0x11;
export const BT_INPUT_REPORT_LENGTH = 78;

export const USB_OUTPUT_REPORT_ID = 0x05;
export const USB_OUTPUT_REPORT_LENGTH = 32;

export const BT_OUTPUT_REPORT_ID = 0x11;
export const BT_OUTPUT_REPORT_LENGTH = 78;

export const TOUCHPAD_WIDTH = 1920;
export const TOUCHPAD_HEIGHT = 942;

const BUTTON_NAMES = [
  'cross',
  'circle',
  'square',
  'triangle',
  'l1',
  'r1',
  'l2Btn',
  'r2Btn',
  'share',
  'options',
  'l3',
  'r3',
  'ps',
  'touchpadClick',
  'dpadUp',
  'dpadDown',
  'dpadLeft',
  'dpadRight',
];

// Precomputed IEEE 802.3 CRC-32 lookup table (polynomial 0xEDB88320)
const CRC32_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) !== 0 ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table[i] = c >>> 0;
  }
  return table;
})();

/**
 * Compute IEEE 802.3 CRC-32 over a Uint8Array / Buffer / number[].
 * Used by DualShock 4 Bluetooth HID reports with seed prefix byte (0xA1 input, 0xA2 output).
 *
 * @param {Uint8Array | number[]} bytes
 * @param {number[]} [prefixBytes=[]]
 * @returns {number} Unsigned 32-bit CRC
 */
export function computeCrc32(bytes, prefixBytes = []) {
  let crc = 0xffffffff;
  for (let i = 0; i < prefixBytes.length; i++) {
    const byte = prefixBytes[i] & 0xff;
    crc = CRC32_TABLE[(crc ^ byte) & 0xff] ^ (crc >>> 8);
  }
  for (let i = 0; i < bytes.length; i++) {
    const byte = bytes[i] & 0xff;
    crc = CRC32_TABLE[(crc ^ byte) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

/**
 * Verify the trailing 4-byte little-endian CRC-32 of a 78-byte DualShock 4 Bluetooth report.
 *
 * @param {Uint8Array | Buffer} report 78-byte report
 * @param {number} [seedByte=0xA2] 0xA2 for BT output reports, 0xA1 for BT input reports
 * @returns {boolean}
 */
export function verifyBtReportCrc32(report, seedByte = 0xa2) {
  const buf = toUint8Array(report);
  if (buf.length < BT_OUTPUT_REPORT_LENGTH) return false;
  const payload = buf.subarray(0, 74);
  const expected = computeCrc32(payload, [seedByte]);
  const actual =
    (buf[74] |
      (buf[75] << 8) |
      (buf[76] << 16) |
      ((buf[77] << 24) >>> 0)) >>>
    0;
  return expected === actual;
}

/**
 * Create a clean default normalized DualShock 4 state object matching the Flutter Ds4State schema.
 */
export function createInitialControllerState(overrides = {}) {
  const buttons = {};
  for (const name of BUTTON_NAMES) {
    buttons[name] = false;
  }
  return {
    connected: true,
    connectionMode: 'websocket',
    source: 'simulator',
    battery: 90,
    timestamp: Date.now(),
    buttons: {
      ...buttons,
      ...(overrides.buttons || {}),
    },
    axes: {
      leftStickX: 0,
      leftStickY: 0,
      rightStickX: 0,
      rightStickY: 0,
      l2: 0,
      r2: 0,
      ...(overrides.axes || {}),
    },
    touchpad: {
      touch1Active: false,
      touch2Active: false,
      touch1X: 960,
      touch1Y: 471,
      touch2X: 0,
      touch2Y: 0,
      ...(overrides.touchpad || {}),
    },
    imu: {
      gyroX: 0,
      gyroY: 0,
      gyroZ: 0,
      accelX: 0,
      accelY: 0,
      accelZ: 1,
      ...(overrides.imu || {}),
    },
    ...Object.fromEntries(
      Object.entries(overrides).filter(
        ([k]) => !['buttons', 'axes', 'touchpad', 'imu'].includes(k)
      )
    ),
  };
}

/**
 * Create default DualShock 4 feedback state (lightbar RGB + rumble + flash).
 */
export function createInitialFeedbackState(overrides = {}) {
  const lightbar = overrides.lightbar || {};
  const r = clampByte(lightbar.r ?? overrides.lightbarR ?? 0);
  const g = clampByte(lightbar.g ?? overrides.lightbarG ?? 82);
  const b = clampByte(lightbar.b ?? overrides.lightbarB ?? 204);
  return {
    rumbleWeak: clampByte(overrides.rumbleWeak ?? 0),
    rumbleStrong: clampByte(overrides.rumbleStrong ?? 0),
    lightbar: { r, g, b },
    lightbarR: r,
    lightbarG: g,
    lightbarB: b,
    flashOn: clampByte(overrides.flashOn ?? 0),
    flashOff: clampByte(overrides.flashOff ?? 0),
  };
}

export function clampByte(value) {
  const n = Number(value);
  if (!Number.isFinite(n)) return 0;
  return Math.max(0, Math.min(255, Math.round(n)));
}

export function clampUnit(value, min = -1, max = 1) {
  const n = Number(value);
  if (!Number.isFinite(n)) return 0;
  return Math.max(min, Math.min(max, n));
}

function byteToStickAxis(byteVal) {
  const b = byteVal & 0xff;
  if (b === 128) return 0;
  const normalized = b < 128 ? (b - 128) / 128 : (b - 128) / 127;
  return Number(clampUnit(normalized, -1, 1).toFixed(4));
}

function stickAxisToByte(axisVal) {
  const v = clampUnit(axisVal, -1, 1);
  if (Math.abs(v) < 0.002) return 128;
  return v < 0
    ? clampByte(Math.round(128 + v * 128))
    : clampByte(Math.round(128 + v * 127));
}

function decodeDpadHat(hat) {
  const h = hat & 0x0f;
  return {
    hat: h <= 7 ? h : 8,
    dpadUp: h === 0 || h === 1 || h === 7,
    dpadRight: h === 1 || h === 2 || h === 3,
    dpadDown: h === 3 || h === 4 || h === 5,
    dpadLeft: h === 5 || h === 6 || h === 7,
  };
}

function encodeDpadHat(buttons = {}) {
  const up = Boolean(buttons.dpadUp);
  const down = Boolean(buttons.dpadDown);
  const left = Boolean(buttons.dpadLeft);
  const right = Boolean(buttons.dpadRight);

  if (up && right) return 1;
  if (down && right) return 3;
  if (down && left) return 5;
  if (up && left) return 7;
  if (up) return 0;
  if (right) return 2;
  if (down) return 4;
  if (left) return 6;
  return 8; // Neutral
}

function readInt16LE(buf, offset) {
  if (offset + 1 >= buf.length) return 0;
  const val = buf[offset] | (buf[offset + 1] << 8);
  return val >= 0x8000 ? val - 0x10000 : val;
}

function writeInt16LE(buf, offset, value) {
  const clamped = Math.max(-32768, Math.min(32767, Math.round(value)));
  const unsigned = clamped < 0 ? clamped + 0x10000 : clamped;
  buf[offset] = unsigned & 0xff;
  buf[offset + 1] = (unsigned >>> 8) & 0xff;
}

function toUint8Array(input) {
  if (input instanceof Uint8Array) return input;
  if (Array.isArray(input)) return Uint8Array.from(input);
  if (typeof input === 'string') return hexToBytes(input);
  throw new TypeError('Expected Uint8Array, Buffer, Array, or hex string');
}

export function bytesToHex(bytes) {
  const arr = toUint8Array(bytes);
  let out = '';
  for (let i = 0; i < arr.length; i++) {
    out += arr[i].toString(16).padStart(2, '0');
  }
  return out;
}

export function hexToBytes(hex) {
  if (typeof hex !== 'string') {
    throw new TypeError('Hex input must be a string');
  }
  const cleaned = hex.replace(/0x/gi, '').replace(/[^0-9a-fA-F]/g, '');
  if (cleaned.length === 0 || cleaned.length % 2 !== 0) {
    throw new Error('Invalid hex string length');
  }
  const out = new Uint8Array(cleaned.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(cleaned.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

/**
 * Parse a raw DualShock 4 USB (64-byte, reportId 0x01) or Bluetooth (78-byte, reportId 0x11)
 * input report into a normalized controller state object.
 *
 * @param {Uint8Array | Buffer | number[] | string} rawReport
 * @param {{ bluetooth?: boolean, source?: string }} [options]
 */
export function parseDs4InputReport(rawReport, options = {}) {
  const buf = toUint8Array(rawReport);
  if (buf.length < 10) {
    throw new Error(`DS4 HID report too short (${buf.length} bytes)`);
  }

  const reportId = buf[0];
  const isBluetooth =
    options.bluetooth === true ||
    (options.bluetooth !== false &&
      reportId === BT_INPUT_REPORT_ID &&
      buf.length >= BT_INPUT_REPORT_LENGTH);

  if (!isBluetooth && reportId !== USB_INPUT_REPORT_ID && buf.length < USB_INPUT_REPORT_LENGTH) {
    throw new Error(
      `Unsupported DS4 input report (id=0x${reportId.toString(16)}, len=${buf.length})`
    );
  }

  const minLength = isBluetooth ? BT_INPUT_REPORT_LENGTH : USB_INPUT_REPORT_LENGTH;
  if (buf.length < minLength) {
    throw new Error(
      `Expected at least ${minLength} bytes for ${isBluetooth ? 'Bluetooth' : 'USB'} DS4 report, got ${buf.length}`
    );
  }

  // Bluetooth report 0x11 shifts the standard USB 0x01 payload forward by +2 bytes.
  const base = isBluetooth ? 2 : 0;

  const leftStickX = byteToStickAxis(buf[base + 1]);
  const leftStickY = byteToStickAxis(buf[base + 2]);
  const rightStickX = byteToStickAxis(buf[base + 3]);
  const rightStickY = byteToStickAxis(buf[base + 4]);

  const b5 = buf[base + 5];
  const b6 = buf[base + 6];
  const b7 = buf[base + 7];

  const dpad = decodeDpadHat(b5 & 0x0f);

  const buttons = {
    cross: (b5 & 0x20) !== 0,
    circle: (b5 & 0x40) !== 0,
    square: (b5 & 0x10) !== 0,
    triangle: (b5 & 0x80) !== 0,
    l1: (b6 & 0x01) !== 0,
    r1: (b6 & 0x02) !== 0,
    l2Btn: (b6 & 0x04) !== 0,
    r2Btn: (b6 & 0x08) !== 0,
    share: (b6 & 0x10) !== 0,
    options: (b6 & 0x20) !== 0,
    l3: (b6 & 0x40) !== 0,
    r3: (b6 & 0x80) !== 0,
    ps: (b7 & 0x01) !== 0,
    touchpadClick: (b7 & 0x02) !== 0,
    dpadUp: dpad.dpadUp,
    dpadDown: dpad.dpadDown,
    dpadLeft: dpad.dpadLeft,
    dpadRight: dpad.dpadRight,
  };

  const l2 = Number((buf[base + 8] / 255).toFixed(4));
  const r2 = Number((buf[base + 9] / 255).toFixed(4));

  // Gyroscope (signed 16-bit LE at USB bytes 13..18) & Accelerometer (USB bytes 19..24)
  // Scale: 1024 LSB per unit for gyro (~rad/s * 100 or deg/s normalized), 8192 LSB per 1g for accel.
  const rawGyroX = readInt16LE(buf, base + 13);
  const rawGyroY = readInt16LE(buf, base + 15);
  const rawGyroZ = readInt16LE(buf, base + 17);
  const rawAccelX = readInt16LE(buf, base + 19);
  const rawAccelY = readInt16LE(buf, base + 21);
  const rawAccelZ = readInt16LE(buf, base + 23);

  const imu = {
    gyroX: Number((rawGyroX / 1024).toFixed(4)),
    gyroY: Number((rawGyroY / 1024).toFixed(4)),
    gyroZ: Number((rawGyroZ / 1024).toFixed(4)),
    accelX: Number((rawAccelX / 8192).toFixed(4)),
    accelY: Number((rawAccelY / 8192).toFixed(4)),
    accelZ: Number((rawAccelZ / 8192).toFixed(4)),
  };

  // Battery byte at USB offset 30: low nibble 0..10 (10 = 100%), bit 4 = cable connected
  const statusByte = buf[base + 30];
  const cableConnected = (statusByte & 0x10) !== 0;
  const batteryNibble = statusByte & 0x0f;
  const maxStep = cableConnected ? 10 : 8;
  const battery = Math.max(
    0,
    Math.min(100, Math.round((Math.min(batteryNibble, maxStep) / maxStep) * 100))
  );

  // 2-point 12-bit packed capacitive touchpad coordinates (USB bytes 35..42)
  // Finger 1: byte 35 (bit 7 = inactive, bits 0..6 = id), bytes 36..38 (12-bit X, 12-bit Y)
  const t1Info = buf[base + 35];
  const t1b1 = buf[base + 36];
  const t1b2 = buf[base + 37];
  const t1b3 = buf[base + 38];
  const touch1Active = (t1Info & 0x80) === 0;
  const touch1X = Math.min(TOUCHPAD_WIDTH - 1, t1b1 | ((t1b2 & 0x0f) << 8));
  const touch1Y = Math.min(TOUCHPAD_HEIGHT - 1, ((t1b2 & 0xf0) >>> 4) | (t1b3 << 4));

  // Finger 2: byte 39, bytes 40..42
  const t2Info = buf[base + 39];
  const t2b1 = buf[base + 40];
  const t2b2 = buf[base + 41];
  const t2b3 = buf[base + 42];
  const touch2Active = (t2Info & 0x80) === 0;
  const touch2X = Math.min(TOUCHPAD_WIDTH - 1, t2b1 | ((t2b2 & 0x0f) << 8));
  const touch2Y = Math.min(TOUCHPAD_HEIGHT - 1, ((t2b2 & 0xf0) >>> 4) | (t2b3 << 4));

  return {
    connected: true,
    connectionMode: isBluetooth ? 'bluetooth' : 'usb',
    source: options.source || 'physical_ds4',
    battery,
    cableConnected,
    dpadHat: dpad.hat,
    reportId,
    timestamp: Date.now(),
    buttons,
    axes: {
      leftStickX,
      leftStickY,
      rightStickX,
      rightStickY,
      l2,
      r2,
    },
    touchpad: {
      touch1Active,
      touch2Active,
      touch1X,
      touch1Y,
      touch2X,
      touch2Y,
    },
    imu,
  };
}

/**
 * Build a 64-byte DualShock 4 USB input report (0x01) from a normalized controller state object.
 *
 * @param {object} state Normalized controller state
 * @param {{ frameCounter?: number }} [options]
 * @returns {Uint8Array} 64-byte USB input report
 */
export function buildDs4UsbInputReport(state = {}, options = {}) {
  const report = new Uint8Array(USB_INPUT_REPORT_LENGTH);
  const buttons = state.buttons || {};
  const axes = state.axes || {};
  const touchpad = state.touchpad || {};
  const imu = state.imu || {};

  report[0] = USB_INPUT_REPORT_ID;
  report[1] = stickAxisToByte(axes.leftStickX ?? 0);
  report[2] = stickAxisToByte(axes.leftStickY ?? 0);
  report[3] = stickAxisToByte(axes.rightStickX ?? 0);
  report[4] = stickAxisToByte(axes.rightStickY ?? 0);

  let b5 = encodeDpadHat(buttons) & 0x0f;
  if (buttons.square) b5 |= 0x10;
  if (buttons.cross) b5 |= 0x20;
  if (buttons.circle) b5 |= 0x40;
  if (buttons.triangle) b5 |= 0x80;
  report[5] = b5;

  let b6 = 0;
  if (buttons.l1) b6 |= 0x01;
  if (buttons.r1) b6 |= 0x02;
  if (buttons.l2Btn || (axes.l2 ?? 0) > 0.99) b6 |= 0x04;
  if (buttons.r2Btn || (axes.r2 ?? 0) > 0.99) b6 |= 0x08;
  if (buttons.share) b6 |= 0x10;
  if (buttons.options) b6 |= 0x20;
  if (buttons.l3) b6 |= 0x40;
  if (buttons.r3) b6 |= 0x80;
  report[6] = b6;

  const frameCounter = (options.frameCounter ?? 0) & 0x3f;
  let b7 = frameCounter << 2;
  if (buttons.ps) b7 |= 0x01;
  if (buttons.touchpadClick) b7 |= 0x02;
  report[7] = b7;

  report[8] = clampByte(Math.round(clampUnit(axes.l2 ?? 0, 0, 1) * 255));
  report[9] = clampByte(Math.round(clampUnit(axes.r2 ?? 0, 0, 1) * 255));

  // Timestamp ticks (16-bit LE)
  const ticks = (Date.now() & 0xffff) >>> 0;
  report[10] = ticks & 0xff;
  report[11] = (ticks >>> 8) & 0xff;
  report[12] = 0x00;

  // Gyro & Accel (16-bit signed LE)
  writeInt16LE(report, 13, (imu.gyroX ?? 0) * 1024);
  writeInt16LE(report, 15, (imu.gyroY ?? 0) * 1024);
  writeInt16LE(report, 17, (imu.gyroZ ?? 0) * 1024);
  writeInt16LE(report, 19, (imu.accelX ?? 0) * 8192);
  writeInt16LE(report, 21, (imu.accelY ?? 0) * 8192);
  writeInt16LE(report, 23, (imu.accelZ ?? 1) * 8192);

  // Battery byte (USB cable bit 0x10 + 0..10 level)
  const batteryPct = Math.max(0, Math.min(100, Number(state.battery ?? 90)));
  const batteryLevel = Math.round((batteryPct / 100) * 10);
  report[30] = 0x10 | (batteryLevel & 0x0f);

  // Touchpad packet block
  report[33] = 0x01; // 1 touch packet frame
  report[34] = frameCounter;

  const t1Active = Boolean(touchpad.touch1Active);
  const t1X = Math.max(0, Math.min(TOUCHPAD_WIDTH - 1, Math.round(touchpad.touch1X ?? 0)));
  const t1Y = Math.max(0, Math.min(TOUCHPAD_HEIGHT - 1, Math.round(touchpad.touch1Y ?? 0)));
  report[35] = t1Active ? 0x01 : 0x80;
  report[36] = t1X & 0xff;
  report[37] = ((t1X >>> 8) & 0x0f) | ((t1Y & 0x0f) << 4);
  report[38] = (t1Y >>> 4) & 0xff;

  const t2Active = Boolean(touchpad.touch2Active);
  const t2X = Math.max(0, Math.min(TOUCHPAD_WIDTH - 1, Math.round(touchpad.touch2X ?? 0)));
  const t2Y = Math.max(0, Math.min(TOUCHPAD_HEIGHT - 1, Math.round(touchpad.touch2Y ?? 0)));
  report[39] = t2Active ? 0x02 : 0x80;
  report[40] = t2X & 0xff;
  report[41] = ((t2X >>> 8) & 0x0f) | ((t2Y & 0x0f) << 4);
  report[42] = (t2Y >>> 4) & 0xff;

  return report;
}

/**
 * Build a 78-byte DualShock 4 Bluetooth input report (0x11) with IEEE 802.3 CRC-32 (seed 0xA1).
 *
 * @param {object} state Normalized controller state
 * @param {{ frameCounter?: number }} [options]
 * @returns {Uint8Array} 78-byte Bluetooth input report
 */
export function buildDs4BtInputReport(state = {}, options = {}) {
  const usb = buildDs4UsbInputReport(state, options);
  const bt = new Uint8Array(BT_INPUT_REPORT_LENGTH);
  bt[0] = BT_INPUT_REPORT_ID;
  bt[1] = 0xc0;
  bt[2] = 0x00;
  // Copy USB payload (bytes 1..63) to BT bytes 3..65
  bt.set(usb.subarray(1), 3);

  // Override battery byte without USB cable flag for authentic BT battery nibble (0..8)
  const batteryPct = Math.max(0, Math.min(100, Number(state.battery ?? 85)));
  bt[32] = Math.round((batteryPct / 100) * 8) & 0x0f;

  const crc = computeCrc32(bt.subarray(0, 74), [0xa1]);
  bt[74] = crc & 0xff;
  bt[75] = (crc >>> 8) & 0xff;
  bt[76] = (crc >>> 16) & 0xff;
  bt[77] = (crc >>> 24) & 0xff;
  return bt;
}

/**
 * Build a 32-byte DualShock 4 USB output report (0x05) for rumble, RGB lightbar, and flash.
 *
 * @param {object} feedback
 * @returns {Uint8Array} 32-byte USB output report
 */
export function buildDs4UsbOutputReport(feedback = {}) {
  const fb = createInitialFeedbackState(feedback);
  const report = new Uint8Array(USB_OUTPUT_REPORT_LENGTH);
  report[0] = USB_OUTPUT_REPORT_ID;
  report[1] = 0x07; // Enable rumble (0x01) + lightbar color (0x02) + lightbar blink/flash (0x04)
  report[2] = 0x04;
  report[3] = 0x00;
  report[4] = fb.rumbleWeak;
  report[5] = fb.rumbleStrong;
  report[6] = fb.lightbar.r;
  report[7] = fb.lightbar.g;
  report[8] = fb.lightbar.b;
  report[9] = fb.flashOn;
  report[10] = fb.flashOff;
  return report;
}

/**
 * Build a 78-byte DualShock 4 Bluetooth output report (0x11) with IEEE 802.3 CRC-32
 * computed over [0xA2, ...report[0..73]].
 *
 * @param {object} feedback
 * @returns {Uint8Array} 78-byte Bluetooth output report
 */
export function buildDs4BtOutputReport(feedback = {}) {
  const fb = createInitialFeedbackState(feedback);
  const report = new Uint8Array(BT_OUTPUT_REPORT_LENGTH);
  report[0] = BT_OUTPUT_REPORT_ID;
  report[1] = 0xc0; // HID report + CRC enabled
  report[2] = 0x20;
  report[3] = 0x07; // Enable rumble + lightbar + flash
  report[4] = 0x04;
  report[5] = 0x00;
  report[6] = fb.rumbleWeak;
  report[7] = fb.rumbleStrong;
  report[8] = fb.lightbar.r;
  report[9] = fb.lightbar.g;
  report[10] = fb.lightbar.b;
  report[11] = fb.flashOn;
  report[12] = fb.flashOff;

  const crc = computeCrc32(report.subarray(0, 74), [0xa2]);
  report[74] = crc & 0xff;
  report[75] = (crc >>> 8) & 0xff;
  report[76] = (crc >>> 16) & 0xff;
  report[77] = (crc >>> 24) & 0xff;
  return report;
}

/**
 * Summarize active buttons and axes of a controller state for human-readable action logs.
 */
export function summarizeControllerState(state) {
  const pressed = Object.entries(state.buttons || {})
    .filter(([, v]) => Boolean(v))
    .map(([k]) => k);
  const parts = [];
  if (pressed.length > 0) {
    parts.push(`Buttons: [${pressed.join(', ')}]`);
  }
  const axes = state.axes || {};
  if (Math.abs(axes.leftStickX || 0) > 0.05 || Math.abs(axes.leftStickY || 0) > 0.05) {
    parts.push(`LS(${Number(axes.leftStickX).toFixed(2)}, ${Number(axes.leftStickY).toFixed(2)})`);
  }
  if (Math.abs(axes.rightStickX || 0) > 0.05 || Math.abs(axes.rightStickY || 0) > 0.05) {
    parts.push(`RS(${Number(axes.rightStickX).toFixed(2)}, ${Number(axes.rightStickY).toFixed(2)})`);
  }
  if ((axes.l2 || 0) > 0.02 || (axes.r2 || 0) > 0.02) {
    parts.push(`L2:${Math.round((axes.l2 || 0) * 100)}% R2:${Math.round((axes.r2 || 0) * 100)}%`);
  }
  if (state.touchpad?.touch1Active) {
    parts.push(`Touch1(${state.touchpad.touch1X}, ${state.touchpad.touch1Y})`);
  }
  return parts.length > 0 ? parts.join(' | ') : 'Neutral DS4 State';
}
