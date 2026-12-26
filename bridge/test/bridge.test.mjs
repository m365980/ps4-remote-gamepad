/**
 * Automated Test Suite for PS4 DualShock 4 Companion Bridge & Binary HID Codec
 *
 * Uses 100% Node.js built-in `node:test` and `node:assert/strict`.
 */

import assert from 'node:assert/strict';
import test from 'node:test';

import {
  BT_INPUT_REPORT_LENGTH,
  BT_OUTPUT_REPORT_LENGTH,
  USB_INPUT_REPORT_LENGTH,
  USB_OUTPUT_REPORT_LENGTH,
  buildDs4BtInputReport,
  buildDs4BtOutputReport,
  buildDs4UsbInputReport,
  buildDs4UsbOutputReport,
  bytesToHex,
  computeCrc32,
  createInitialControllerState,
  parseDs4InputReport,
  verifyBtReportCrc32,
} from '../src/ds4_hid.mjs';
import { createBridgeServer } from '../src/server.mjs';
import { connectWebSocketClient } from '../src/ws_server.mjs';

function waitForMessage(conn, predicate, timeoutMs = 3000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      conn.off('message', onMsg);
      reject(new Error(`Timed out after ${timeoutMs}ms waiting for matching WebSocket message`));
    }, timeoutMs);

    function onMsg(raw) {
      let parsed;
      try {
        parsed = JSON.parse(raw);
      } catch {
        return;
      }
      if (predicate(parsed)) {
        clearTimeout(timer);
        conn.off('message', onMsg);
        resolve(parsed);
      }
    }

    conn.on('message', onMsg);
  });
}

test('DS4 USB 64-byte input report round-trip encoding & decoding (sticks, D-pad, buttons, triggers, touchpad, IMU, battery)', () => {
  const inputState = createInitialControllerState({
    battery: 80,
    buttons: {
      cross: true,
      triangle: true,
      l1: true,
      r2Btn: true,
      options: true,
      ps: true,
      touchpadClick: true,
      dpadDown: true,
      dpadRight: true, // South-East hat = 3
    },
    axes: {
      leftStickX: -0.75,
      leftStickY: 0.5,
      rightStickX: 1.0,
      rightStickY: -1.0,
      l2: 0.25,
      r2: 0.9,
    },
    touchpad: {
      touch1Active: true,
      touch1X: 1543,
      touch1Y: 719,
      touch2Active: true,
      touch2X: 312,
      touch2Y: 128,
    },
    imu: {
      gyroX: 1.25,
      gyroY: -0.75,
      gyroZ: 0.5,
      accelX: -0.25,
      accelY: 0.5,
      accelZ: 0.98,
    },
  });

  const usbBytes = buildDs4UsbInputReport(inputState, { frameCounter: 17 });
  assert.equal(usbBytes.length, USB_INPUT_REPORT_LENGTH);
  assert.equal(usbBytes[0], 0x01);

  const decoded = parseDs4InputReport(usbBytes);
  assert.equal(decoded.connectionMode, 'usb');
  assert.equal(decoded.dpadHat, 3);
  assert.equal(decoded.battery, 80);

  // Verify all 14 buttons + 4 D-pad booleans
  assert.equal(decoded.buttons.cross, true);
  assert.equal(decoded.buttons.triangle, true);
  assert.equal(decoded.buttons.circle, false);
  assert.equal(decoded.buttons.square, false);
  assert.equal(decoded.buttons.l1, true);
  assert.equal(decoded.buttons.r1, false);
  assert.equal(decoded.buttons.r2Btn, true);
  assert.equal(decoded.buttons.options, true);
  assert.equal(decoded.buttons.share, false);
  assert.equal(decoded.buttons.ps, true);
  assert.equal(decoded.buttons.touchpadClick, true);
  assert.equal(decoded.buttons.dpadDown, true);
  assert.equal(decoded.buttons.dpadRight, true);
  assert.equal(decoded.buttons.dpadUp, false);
  assert.equal(decoded.buttons.dpadLeft, false);

  // Verify sticks & triggers within 8-bit quantization tolerance
  assert.ok(Math.abs(decoded.axes.leftStickX - -0.75) < 0.02);
  assert.ok(Math.abs(decoded.axes.leftStickY - 0.5) < 0.02);
  assert.equal(decoded.axes.rightStickX, 1);
  assert.equal(decoded.axes.rightStickY, -1);
  assert.ok(Math.abs(decoded.axes.l2 - 0.25) < 0.01);
  assert.ok(Math.abs(decoded.axes.r2 - 0.9) < 0.01);

  // Verify exact 12-bit packed 2-point touchpad coordinates (1920x942)
  assert.equal(decoded.touchpad.touch1Active, true);
  assert.equal(decoded.touchpad.touch1X, 1543);
  assert.equal(decoded.touchpad.touch1Y, 719);
  assert.equal(decoded.touchpad.touch2Active, true);
  assert.equal(decoded.touchpad.touch2X, 312);
  assert.equal(decoded.touchpad.touch2Y, 128);

  // Verify 16-bit signed LE IMU decoding
  assert.ok(Math.abs(decoded.imu.gyroX - 1.25) < 0.01);
  assert.ok(Math.abs(decoded.imu.gyroY - -0.75) < 0.01);
  assert.ok(Math.abs(decoded.imu.accelZ - 0.98) < 0.01);
});

test('DS4 Bluetooth 78-byte input report (0x11) decoding & CRC-32 validation', () => {
  const state = createInitialControllerState({
    battery: 75,
    buttons: {
      circle: true,
      square: true,
      r1: true,
      l3: true,
      dpadUp: true,
      dpadLeft: true, // North-West hat = 7
    },
    axes: {
      leftStickX: 0.4,
      leftStickY: -0.6,
      rightStickX: -0.25,
      rightStickY: 0.8,
      l2: 0.6,
      r2: 0.1,
    },
    touchpad: {
      touch1Active: true,
      touch1X: 1919,
      touch1Y: 941,
      touch2Active: false,
    },
  });

  const btReport = buildDs4BtInputReport(state);
  assert.equal(btReport.length, BT_INPUT_REPORT_LENGTH);
  assert.equal(btReport[0], 0x11);
  assert.equal(verifyBtReportCrc32(btReport, 0xa1), true);

  const decoded = parseDs4InputReport(btReport);
  assert.equal(decoded.connectionMode, 'bluetooth');
  assert.equal(decoded.dpadHat, 7);
  assert.equal(decoded.buttons.circle, true);
  assert.equal(decoded.buttons.square, true);
  assert.equal(decoded.buttons.r1, true);
  assert.equal(decoded.buttons.l3, true);
  assert.equal(decoded.buttons.dpadUp, true);
  assert.equal(decoded.buttons.dpadLeft, true);
  assert.equal(decoded.touchpad.touch1Active, true);
  assert.equal(decoded.touchpad.touch1X, 1919);
  assert.equal(decoded.touchpad.touch1Y, 941);
  assert.equal(decoded.touchpad.touch2Active, false);
});

test('DS4 USB 32-byte (0x05) & Bluetooth 78-byte (0x11) output report encoding + IEEE 802.3 CRC-32 validation', () => {
  const feedback = {
    rumbleWeak: 140,
    rumbleStrong: 255,
    lightbar: { r: 46, g: 229, b: 157 },
    flashOn: 32,
    flashOff: 64,
  };

  const usbOut = buildDs4UsbOutputReport(feedback);
  assert.equal(usbOut.length, USB_OUTPUT_REPORT_LENGTH);
  assert.equal(usbOut[0], 0x05);
  assert.equal(usbOut[1], 0x07);
  assert.equal(usbOut[4], 140);
  assert.equal(usbOut[5], 255);
  assert.equal(usbOut[6], 46);
  assert.equal(usbOut[7], 229);
  assert.equal(usbOut[8], 157);
  assert.equal(usbOut[9], 32);
  assert.equal(usbOut[10], 64);

  const btOut = buildDs4BtOutputReport(feedback);
  assert.equal(btOut.length, BT_OUTPUT_REPORT_LENGTH);
  assert.equal(btOut[0], 0x11);
  assert.equal(btOut[6], 140);
  assert.equal(btOut[7], 255);
  assert.equal(btOut[8], 46);
  assert.equal(btOut[9], 229);
  assert.equal(btOut[10], 157);
  assert.equal(btOut[11], 32);
  assert.equal(btOut[12], 64);

  // Verify IEEE 802.3 CRC-32 over [0xA2, ...btOut[0..73]]
  assert.equal(verifyBtReportCrc32(btOut, 0xa2), true);
  const expectedCrc = computeCrc32(btOut.subarray(0, 74), [0xa2]);
  const storedCrc =
    (btOut[74] | (btOut[75] << 8) | (btOut[76] << 16) | ((btOut[77] << 24) >>> 0)) >>> 0;
  assert.equal(storedCrc, expectedCrc);

  // Mutating 1 byte must invalidate CRC-32
  const corrupted = new Uint8Array(btOut);
  corrupted[8] ^= 0xff;
  assert.equal(verifyBtReportCrc32(corrupted, 0xa2), false);
});

test('Live HTTP + RFC-6455 WebSocket handshake, two-client send_action relay, feedback_command, and inject_hid_report', async (t) => {
  const bridge = createBridgeServer({ probeHid: false, silent: true });
  const { port, host } = await bridge.start(0, '127.0.0.1');

  let clientA = null;
  let clientB = null;
  t.after(async () => {
    clientA?.close();
    clientB?.close();
    await bridge.stop();
  });

  // 1. Verify HTTP static UI & GET /api/status
  const htmlRes = await fetch(`http://${host}:${port}/`);
  assert.equal(htmlRes.status, 200);
  const htmlText = await htmlRes.text();
  assert.ok(htmlText.includes('PS4 DualShock 4 Companion Studio'));

  const statusRes = await fetch(`http://${host}:${port}/api/status`);
  assert.equal(statusRes.status, 200);
  const statusJson = await statusRes.json();
  assert.equal(statusJson.ok, true);

  // 2. Connect two concurrent RFC-6455 WebSocket clients (simulating Flutter app + Web Studio)
  const wsUrl = `ws://${host}:${port}/ws`;
  clientA = await connectWebSocketClient(wsUrl);
  const infoA = await waitForMessage(clientA, (m) => m.type === 'connection_info');
  assert.equal(infoA.bridgeVersion, '1.0.0');

  clientB = await connectWebSocketClient(wsUrl);
  await waitForMessage(clientB, (m) => m.type === 'connection_info');

  // Verify Ping / Pong control frames
  const pongPromise = new Promise((resolve) => clientA.once('pong', resolve));
  clientA.ping(Buffer.from('ds4-ping'));
  const pongPayload = await pongPromise;
  assert.equal(pongPayload.toString('utf8'), 'ds4-ping');

  // 3. Client A sends `send_action` -> Client B receives relayed `controller_state` & `action_ack`
  const stateRelayPromise = waitForMessage(
    clientB,
    (m) => m.type === 'controller_state' && m.buttons?.cross === true
  );
  const ackRelayPromise = waitForMessage(
    clientA,
    (m) => m.type === 'action_ack' && m.id === 'act-cross-1'
  );

  clientA.sendJson({
    type: 'send_action',
    id: 'act-cross-1',
    action: 'button_press',
    source: 'virtual_app',
    payload: { button: 'cross', pressed: true },
  });

  const [relayedState, actionAck] = await Promise.all([stateRelayPromise, ackRelayPromise]);
  assert.equal(relayedState.buttons.cross, true);
  assert.equal(relayedState.source, 'virtual_app');
  assert.equal(actionAck.direction, 'sent');
  assert.equal(actionAck.rawReportHex.length, USB_INPUT_REPORT_LENGTH * 2);

  // 4. Client B sends `feedback_command` -> Both clients receive `feedback_command` + DS4 0x05/0x11 hex report
  const fbPromise = waitForMessage(
    clientA,
    (m) => m.type === 'feedback_command' && m.rumbleStrong === 220 && m.lightbar?.g === 229
  );
  const fbAckPromise = waitForMessage(
    clientB,
    (m) => m.type === 'action_ack' && m.id === 'fb-1'
  );

  clientB.sendJson({
    type: 'feedback_command',
    id: 'fb-1',
    rumbleWeak: 110,
    rumbleStrong: 220,
    lightbar: { r: 46, g: 229, b: 157 },
    flashOn: 10,
    flashOff: 20,
  });

  const [fbMsg, fbAck] = await Promise.all([fbPromise, fbAckPromise]);
  assert.equal(fbMsg.lightbar.r, 46);
  assert.equal(fbMsg.lightbarR, 46);
  assert.equal(fbMsg.usbReportHex.length, USB_OUTPUT_REPORT_LENGTH * 2);
  assert.equal(fbMsg.btReportHex.length, BT_OUTPUT_REPORT_LENGTH * 2);
  assert.equal(fbAck.rawReportHex.slice(0, 2), '05');

  // 5. Inject raw 64-byte DualShock 4 HID hex packet -> Decodes & broadcasts received state
  const rawSample = buildDs4UsbInputReport(
    createInitialControllerState({
      buttons: { triangle: true, r1: true },
      axes: { leftStickX: 0.5, r2: 1.0 },
      touchpad: { touch1Active: true, touch1X: 1234, touch1Y: 567 },
    })
  );

  const injectedStatePromise = waitForMessage(
    clientA,
    (m) =>
      m.type === 'controller_state' &&
      m.source === 'physical_ds4' &&
      m.buttons?.triangle === true &&
      m.touchpad?.touch1X === 1234
  );
  const injectedAckPromise = waitForMessage(
    clientB,
    (m) => m.type === 'action_ack' && m.id === 'hid-inj-1' && m.direction === 'received'
  );

  clientB.sendJson({
    type: 'inject_hid_report',
    id: 'hid-inj-1',
    hex: bytesToHex(rawSample),
    bluetooth: false,
  });

  const [injectedState, injectedAck] = await Promise.all([
    injectedStatePromise,
    injectedAckPromise,
  ]);
  assert.equal(injectedState.touchpad.touch1Y, 567);
  assert.equal(injectedAck.direction, 'received');

  // 6. Verify REST endpoints POST /api/send-action & POST /api/feedback + static assets
  const cssRes = await fetch(`http://${host}:${port}/styles.css`);
  assert.equal(cssRes.status, 200);
  const appJsRes = await fetch(`http://${host}:${port}/app.js`);
  assert.equal(appJsRes.status, 200);

  const restActionPromise = waitForMessage(
    clientA,
    (m) => m.type === 'controller_state' && m.buttons?.circle === true
  );
  const restActionRes = await fetch(`http://${host}:${port}/api/send-action`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      action: 'button_press',
      source: 'virtual_app',
      payload: { button: 'circle', pressed: true },
    }),
  });
  assert.equal(restActionRes.status, 200);
  const restActionJson = await restActionRes.json();
  assert.equal(restActionJson.ok, true);
  await restActionPromise;

  const restFbRes = await fetch(`http://${host}:${port}/api/feedback`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      rumbleWeak: 50,
      rumbleStrong: 100,
      lightbar: { r: 255, g: 94, b: 98 },
    }),
  });
  assert.equal(restFbRes.status, 200);
  const restFbJson = await restFbRes.json();
  assert.equal(restFbJson.ok, true);
  assert.equal(restFbJson.feedback.lightbar.r, 255);
});
