/**
 * PS4 DualShock 4 Companion Bridge Server (HTTP + WebSocket + Optional Native USB/BT HID)
 *
 * - Serves interactive DualShock 4 Web Studio from bridge/public/ at http://127.0.0.1:8765/
 * - Exposes bidirectional WebSocket endpoint at ws://127.0.0.1:8765/ws
 * - Exposes REST API: GET /api/status, POST /api/send-action, POST /api/feedback
 * - Optionally attaches to physical Sony DualShock 4 hardware via dynamic import('node-hid')
 *   while operating 100% dependency-free out of the box.
 */

import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  DS4_PRODUCT_IDS,
  SONY_VENDOR_ID,
  TOUCHPAD_HEIGHT,
  TOUCHPAD_WIDTH,
  buildDs4BtOutputReport,
  buildDs4UsbInputReport,
  buildDs4UsbOutputReport,
  bytesToHex,
  clampByte,
  clampUnit,
  createInitialControllerState,
  createInitialFeedbackState,
  hexToBytes,
  parseDs4InputReport,
  summarizeControllerState,
} from './ds4_hid.mjs';
import { MinimalWebSocketServer } from './ws_server.mjs';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const DEFAULT_PUBLIC_DIR = path.resolve(__dirname, '../public');

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
};

/**
 * Create a self-contained DualShock 4 Bridge Server instance.
 *
 * @param {{ port?: number, host?: string, publicDir?: string, probeHid?: boolean, silent?: boolean }} [options]
 */
export function createBridgeServer(options = {}) {
  const publicDir = options.publicDir || DEFAULT_PUBLIC_DIR;
  const silent = Boolean(options.silent);

  let frameCounter = 0;
  let activeState = createInitialControllerState({
    source: 'simulator',
    connectionMode: 'websocket',
    connected: true,
    battery: 92,
  });
  let activeFeedback = createInitialFeedbackState({
    lightbar: { r: 0, g: 82, b: 204 },
    rumbleWeak: 0,
    rumbleStrong: 0,
    flashOn: 0,
    flashOff: 0,
  });

  let physicalHidDevice = null;
  let physicalHidInfo = null;
  const macroTimers = new Set();

  const log = (...args) => {
    if (!silent) {
      console.log('[DS4-Bridge]', ...args);
    }
  };

  const nextFrameCounter = () => {
    frameCounter = (frameCounter + 1) & 0x3f;
    return frameCounter;
  };

  const scheduleStep = (fn, delayMs) => {
    const timer = setTimeout(() => {
      macroTimers.delete(timer);
      fn();
    }, delayMs);
    macroTimers.add(timer);
    return timer;
  };

  // HTTP Server (Static Web Studio + REST API)
  const httpServer = http.createServer(async (req, res) => {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }

    const reqUrl = new URL(req.url || '/', `http://${req.headers.host || '127.0.0.1'}`);

    try {
      if (req.method === 'GET' && reqUrl.pathname === '/api/status') {
        sendJson(res, 200, {
          ok: true,
          bridgeVersion: '1.0.0',
          connectedClients: wss.clients.size,
          physicalHidConnected: Boolean(physicalHidDevice),
          physicalHidInfo,
          state: activeState,
          feedback: activeFeedback,
        });
        return;
      }

      if (req.method === 'POST' && reqUrl.pathname === '/api/send-action') {
        const body = await readJsonBody(req);
        const result = handleSendAction(body);
        sendJson(res, 200, { ok: true, ...result });
        return;
      }

      if (req.method === 'POST' && reqUrl.pathname === '/api/feedback') {
        const body = await readJsonBody(req);
        const result = handleFeedbackCommand(body);
        sendJson(res, 200, { ok: true, ...result });
        return;
      }

      if (req.method === 'GET' || req.method === 'HEAD') {
        serveStaticFile(reqUrl.pathname, publicDir, req.method === 'HEAD', res);
        return;
      }

      sendJson(res, 405, { ok: false, error: 'Method Not Allowed' });
    } catch (err) {
      sendJson(res, 400, { ok: false, error: err.message || 'Bad Request' });
    }
  });

  // RFC-6455 WebSocket Server at /ws
  const wss = new MinimalWebSocketServer({ server: httpServer, path: '/ws' });

  function buildStatePacket() {
    return {
      type: 'controller_state',
      ...activeState,
      timestamp: Date.now(),
    };
  }

  function buildFeedbackPacket(extra = {}) {
    return {
      type: 'feedback_command',
      rumbleWeak: activeFeedback.rumbleWeak,
      rumbleStrong: activeFeedback.rumbleStrong,
      lightbar: { ...activeFeedback.lightbar },
      lightbarR: activeFeedback.lightbar.r,
      lightbarG: activeFeedback.lightbar.g,
      lightbarB: activeFeedback.lightbar.b,
      flashOn: activeFeedback.flashOn,
      flashOff: activeFeedback.flashOff,
      timestamp: Date.now(),
      ...extra,
    };
  }

  function buildActionAck({ id, direction, summary, rawReportHex, action }) {
    return {
      type: 'action_ack',
      id: id || crypto.randomUUID(),
      direction,
      action: action || 'state_update',
      title: summary,
      summary,
      detail: summary,
      rawReportHex,
      rawHex: rawReportHex,
      timestamp: Date.now(),
    };
  }

  /**
   * Apply a send_action payload to activeState, encode raw 64-byte DS4 input report,
   * and broadcast action_ack + controller_state to all connected clients.
   */
  function handleSendAction(msg = {}, senderConn = null) {
    const action = msg.action || 'state_update';
    const payload = msg.payload || msg;
    const source = msg.source || payload.source || 'virtual_app';

    if (action === 'macro') {
      const macroName = payload.macro || payload.name || msg.macro || 'hadouken';
      return executeMacro(macroName, msg.id);
    }

    const nextButtons = { ...activeState.buttons };
    const nextAxes = { ...activeState.axes };
    const nextTouchpad = { ...activeState.touchpad };
    const nextImu = { ...activeState.imu };

    if (action === 'button_press' || action === 'button') {
      const btnName = payload.button || payload.name;
      const pressed = Boolean(payload.pressed ?? payload.value);
      if (btnName && Object.prototype.hasOwnProperty.call(nextButtons, btnName)) {
        nextButtons[btnName] = pressed;
        if (btnName === 'l2Btn' && payload.l2 === undefined) {
          nextAxes.l2 = pressed ? 1 : 0;
        }
        if (btnName === 'r2Btn' && payload.r2 === undefined) {
          nextAxes.r2 = pressed ? 1 : 0;
        }
      }
      if (payload.buttons && typeof payload.buttons === 'object') {
        applyButtonsPatch(nextButtons, payload.buttons);
      }
    } else if (action === 'axis_move' || action === 'axes' || action === 'stick') {
      if (typeof payload.axis === 'string' && payload.value !== undefined) {
        applyAxisValue(nextAxes, nextButtons, payload.axis, payload.value);
      }
      if (payload.stick === 'left') {
        if (payload.x !== undefined) nextAxes.leftStickX = clampUnit(payload.x, -1, 1);
        if (payload.y !== undefined) nextAxes.leftStickY = clampUnit(payload.y, -1, 1);
      } else if (payload.stick === 'right') {
        if (payload.x !== undefined) nextAxes.rightStickX = clampUnit(payload.x, -1, 1);
        if (payload.y !== undefined) nextAxes.rightStickY = clampUnit(payload.y, -1, 1);
      }
      applyAxesPatch(nextAxes, nextButtons, payload.axes || payload);
      if (payload.touchpad || payload.x !== undefined && payload.active !== undefined) {
        applyTouchpadPatch(nextTouchpad, payload.touchpad || payload);
      }
    } else if (action === 'touchpad' || action === 'touchpad_move') {
      applyTouchpadPatch(nextTouchpad, payload.touchpad || payload);
    } else {
      // General state_update
      if (payload.buttons) applyButtonsPatch(nextButtons, payload.buttons);
      if (payload.axes) applyAxesPatch(nextAxes, nextButtons, payload.axes);
      else applyAxesPatch(nextAxes, nextButtons, payload);
      if (payload.touchpad) applyTouchpadPatch(nextTouchpad, payload.touchpad);
      if (payload.imu) applyImuPatch(nextImu, payload.imu);
    }

    activeState = {
      ...activeState,
      connected: true,
      source,
      connectionMode: payload.connectionMode || activeState.connectionMode || 'websocket',
      battery:
        payload.battery !== undefined
          ? Math.max(0, Math.min(100, Number(payload.battery)))
          : activeState.battery,
      timestamp: Date.now(),
      buttons: nextButtons,
      axes: nextAxes,
      touchpad: nextTouchpad,
      imu: nextImu,
    };

    const rawReport = buildDs4UsbInputReport(activeState, {
      frameCounter: nextFrameCounter(),
    });
    const rawReportHex = bytesToHex(rawReport);
    const summary = `${action}: ${summarizeControllerState(activeState)}`;

    const ack = buildActionAck({
      id: msg.id,
      direction: 'sent',
      action,
      summary,
      rawReportHex,
    });
    const statePacket = buildStatePacket();

    wss.broadcast(ack);
    wss.broadcast(statePacket);

    return { ack, state: statePacket };
  }

  /**
   * Execute built-in DualShock 4 quick action macros with timed multi-frame updates.
   */
  function executeMacro(macroName, reqId) {
    const normalized = String(macroName).toLowerCase();

    if (normalized === 'hadouken') {
      const steps = [
        { delay: 0, buttons: { dpadDown: true, dpadRight: false, square: false } },
        { delay: 75, buttons: { dpadDown: true, dpadRight: true, square: false } },
        { delay: 150, buttons: { dpadDown: false, dpadRight: true, square: true } },
        { delay: 280, buttons: { dpadDown: false, dpadRight: false, square: false } },
      ];
      for (const step of steps) {
        if (step.delay === 0) {
          handleSendAction({
            id: reqId,
            action: 'state_update',
            source: 'virtual_app',
            payload: { buttons: step.buttons },
          });
        } else {
          scheduleStep(() => {
            handleSendAction({
              action: 'state_update',
              source: 'virtual_app',
              payload: { buttons: step.buttons },
            });
          }, step.delay);
        }
      }
      return { macro: 'hadouken', scheduledFrames: steps.length };
    }

    if (normalized === 'ps_home_tap') {
      const first = handleSendAction({
        id: reqId,
        action: 'button_press',
        source: 'virtual_app',
        payload: { button: 'ps', pressed: true },
      });
      scheduleStep(() => {
        handleSendAction({
          action: 'button_press',
          source: 'virtual_app',
          payload: { button: 'ps', pressed: false },
        });
      }, 180);
      return first;
    }

    if (normalized === 'rumble_pulse') {
      const first = handleFeedbackCommand({
        id: reqId,
        rumbleWeak: 210,
        rumbleStrong: 255,
      });
      scheduleStep(() => {
        handleFeedbackCommand({
          rumbleWeak: 0,
          rumbleStrong: 0,
        });
      }, 360);
      return first;
    }

    if (normalized === 'rainbow_lightbar') {
      const colors = [
        { r: 46, g: 229, b: 157 },
        { r: 240, g: 147, b: 251 },
        { r: 255, g: 94, b: 98 },
        { r: 79, g: 172, b: 254 },
        { r: 0, g: 82, b: 204 },
      ];
      let firstResult = null;
      colors.forEach((rgb, idx) => {
        if (idx === 0) {
          firstResult = handleFeedbackCommand({ id: reqId, lightbar: rgb });
        } else {
          scheduleStep(() => {
            handleFeedbackCommand({ lightbar: rgb });
          }, idx * 140);
        }
      });
      return firstResult;
    }

    return handleSendAction({
      id: reqId,
      action: 'state_update',
      payload: {},
    });
  }

  /**
   * Encode real DS4 USB (0x05) and Bluetooth (0x11 + CRC-32) output reports,
   * write to physical DualShock 4 if attached, and broadcast feedback_command + action_ack.
   */
  function handleFeedbackCommand(msg = {}) {
    const payload = msg.payload || msg;
    const lightbarObj = payload.lightbar || {};
    const r = clampByte(
      lightbarObj.r ?? payload.lightbarR ?? activeFeedback.lightbar.r
    );
    const g = clampByte(
      lightbarObj.g ?? payload.lightbarG ?? activeFeedback.lightbar.g
    );
    const b = clampByte(
      lightbarObj.b ?? payload.lightbarB ?? activeFeedback.lightbar.b
    );

    activeFeedback = createInitialFeedbackState({
      rumbleWeak:
        payload.rumbleWeak !== undefined ? payload.rumbleWeak : activeFeedback.rumbleWeak,
      rumbleStrong:
        payload.rumbleStrong !== undefined
          ? payload.rumbleStrong
          : activeFeedback.rumbleStrong,
      lightbar: { r, g, b },
      flashOn: payload.flashOn !== undefined ? payload.flashOn : activeFeedback.flashOn,
      flashOff: payload.flashOff !== undefined ? payload.flashOff : activeFeedback.flashOff,
    });

    const isBt = physicalHidInfo?.bluetooth === true || Boolean(payload.bluetooth);
    const usbReport = buildDs4UsbOutputReport(activeFeedback);
    const btReport = buildDs4BtOutputReport(activeFeedback);
    const chosenReport = isBt ? btReport : usbReport;
    const rawReportHex = bytesToHex(chosenReport);

    if (physicalHidDevice) {
      try {
        physicalHidDevice.write(Array.from(chosenReport));
      } catch (err) {
        log('Warning: Failed writing output report to physical DS4:', err.message);
      }
    }

    const summary = `Feedback -> RGB(${r}, ${g}, ${b}) | Rumble(W:${activeFeedback.rumbleWeak}, S:${activeFeedback.rumbleStrong})`;
    const feedbackPacket = buildFeedbackPacket({
      rawReportHex,
      usbReportHex: bytesToHex(usbReport),
      btReportHex: bytesToHex(btReport),
    });
    const ack = buildActionAck({
      id: msg.id,
      direction: 'sent',
      action: 'feedback_command',
      summary,
      rawReportHex,
    });

    wss.broadcast(feedbackPacket);
    wss.broadcast(ack);

    return { ack, feedback: feedbackPacket, usbReport, btReport };
  }

  /**
   * Decode an incoming raw DualShock 4 binary HID report (from physical USB/BT device or hex injector)
   * and broadcast controller_state + action_ack (direction: 'received').
   */
  function handleIncomingHidReport(rawBytesOrHex, { bluetooth, source = 'physical_ds4', id } = {}) {
    const rawBytes =
      typeof rawBytesOrHex === 'string' ? hexToBytes(rawBytesOrHex) : rawBytesOrHex;
    const parsed = parseDs4InputReport(rawBytes, { bluetooth, source });
    activeState = {
      ...parsed,
      timestamp: Date.now(),
    };

    const rawReportHex = bytesToHex(rawBytes);
    const summary = `DS4 HID (${parsed.connectionMode.toUpperCase()}) -> ${summarizeControllerState(activeState)}`;
    const statePacket = buildStatePacket();
    const ack = buildActionAck({
      id,
      direction: 'received',
      action: 'hid_input_report',
      summary,
      rawReportHex,
    });

    wss.broadcast(statePacket);
    wss.broadcast(ack);

    return { state: statePacket, ack };
  }

  wss.on('connection', (conn) => {
    conn.sendJson({
      type: 'connection_info',
      clientId: conn.id,
      bridgeVersion: '1.0.0',
      physicalHidConnected: Boolean(physicalHidDevice),
      hidDriver: physicalHidDevice ? 'node-hid' : 'virtual-ds4-codec',
      connectedClients: wss.clients.size,
      timestamp: Date.now(),
    });
    conn.sendJson(buildStatePacket());
    conn.sendJson(buildFeedbackPacket());

    conn.on('message', (data, isBinary) => {
      try {
        if (isBinary) {
          handleIncomingHidReport(new Uint8Array(data), { source: 'physical_ds4' });
          return;
        }
        const msg = JSON.parse(data);
        if (!msg || typeof msg !== 'object') return;

        switch (msg.type) {
          case 'send_action':
            handleSendAction(msg, conn);
            break;

          case 'feedback_command':
            handleFeedbackCommand(msg);
            break;

          case 'inject_hid_report':
            handleIncomingHidReport(msg.hex || msg.bytes, {
              bluetooth: msg.bluetooth,
              source: msg.source || 'physical_ds4',
              id: msg.id,
            });
            break;

          case 'controller_state': {
            // Relay direct controller_state telemetry (e.g. from Browser Gamepad/WebHID or Flutter peer)
            activeState = createInitialControllerState({
              ...activeState,
              ...msg,
              buttons: { ...activeState.buttons, ...(msg.buttons || {}) },
              axes: { ...activeState.axes, ...(msg.axes || {}) },
              touchpad: { ...activeState.touchpad, ...(msg.touchpad || {}) },
              imu: { ...activeState.imu, ...(msg.imu || {}) },
              timestamp: Date.now(),
            });
            const rawHex = bytesToHex(
              buildDs4UsbInputReport(activeState, { frameCounter: nextFrameCounter() })
            );
            const statePacket = buildStatePacket();
            const ack = buildActionAck({
              id: msg.id,
              direction: msg.source === 'physical_ds4' ? 'received' : 'sent',
              action: 'controller_state',
              summary: `${activeState.source}: ${summarizeControllerState(activeState)}`,
              rawReportHex: rawHex,
            });
            wss.broadcast(statePacket, { exclude: conn });
            wss.broadcast(ack);
            break;
          }

          case 'ping':
            conn.sendJson({ type: 'pong', timestamp: Date.now() });
            break;

          default:
            conn.sendJson({
              type: 'error',
              error: `Unknown message type: ${String(msg.type)}`,
            });
        }
      } catch (err) {
        conn.sendJson({
          type: 'error',
          error: err.message || 'Invalid WebSocket message',
        });
      }
    });
  });

  /**
   * Optional auto-discovery of physical DualShock 4 controller if `node-hid` is installed locally.
   */
  async function tryAttachPhysicalDs4() {
    if (options.probeHid === false) return false;
    try {
      const hidModule = await import('node-hid');
      const HID = hidModule.default || hidModule;
      const devices = HID.devices();
      const match = devices.find(
        (d) => d.vendorId === SONY_VENDOR_ID && DS4_PRODUCT_IDS.includes(d.productId)
      );
      if (!match || !match.path) {
        return false;
      }
      physicalHidDevice = new HID.HID(match.path);
      physicalHidInfo = {
        product: match.product || 'Sony DualShock 4',
        vendorId: match.vendorId,
        productId: match.productId,
        bluetooth: match.interface === -1,
      };
      physicalHidDevice.on('data', (buf) => {
        try {
          handleIncomingHidReport(new Uint8Array(buf), {
            bluetooth: buf[0] === 0x11 && buf.length >= 78,
            source: 'physical_ds4',
          });
        } catch {
          // Ignore malformed transient HID packet
        }
      });
      physicalHidDevice.on('error', (err) => {
        log('Physical DS4 disconnected:', err.message);
        physicalHidDevice = null;
        physicalHidInfo = null;
      });
      log(`Attached physical DualShock 4: ${physicalHidInfo.product}`);
      return true;
    } catch {
      // node-hid is optional; zero-dependency virtual/WebHID/Gamepad bridge remains active
      return false;
    }
  }

  async function start(listenPort = options.port ?? Number(process.env.PORT || 8765), host = options.host || '127.0.0.1') {
    await tryAttachPhysicalDs4();
    return new Promise((resolve, reject) => {
      httpServer.once('error', reject);
      httpServer.listen(listenPort, host, () => {
        const addr = httpServer.address();
        const actualPort = typeof addr === 'object' && addr ? addr.port : listenPort;
        log(`DualShock 4 Studio & Bridge listening at http://${host}:${actualPort}`);
        log(`WebSocket endpoint ready at ws://${host}:${actualPort}/ws`);
        resolve({ port: actualPort, host });
      });
    });
  }

  async function stop() {
    for (const timer of macroTimers) {
      clearTimeout(timer);
    }
    macroTimers.clear();
    if (physicalHidDevice) {
      try {
        physicalHidDevice.close();
      } catch {
        // Ignore close error
      }
      physicalHidDevice = null;
    }
    wss.close();
    return new Promise((resolve) => {
      if (!httpServer.listening) {
        resolve();
        return;
      }
      httpServer.close(() => resolve());
    });
  }

  return {
    httpServer,
    wss,
    start,
    stop,
    getState: () => activeState,
    getFeedback: () => activeFeedback,
    handleSendAction,
    handleFeedbackCommand,
    handleIncomingHidReport,
  };
}

function applyButtonsPatch(target, patch) {
  for (const [k, v] of Object.entries(patch)) {
    if (Object.prototype.hasOwnProperty.call(target, k)) {
      target[k] = Boolean(v);
    }
  }
}

function applyAxisValue(targetAxes, targetButtons, axisName, rawVal) {
  if (['leftStickX', 'leftStickY', 'rightStickX', 'rightStickY'].includes(axisName)) {
    targetAxes[axisName] = Number(clampUnit(rawVal, -1, 1).toFixed(4));
  } else if (axisName === 'l2' || axisName === 'r2') {
    const v = Number(clampUnit(rawVal, 0, 1).toFixed(4));
    targetAxes[axisName] = v;
    targetButtons[axisName === 'l2' ? 'l2Btn' : 'r2Btn'] = v > 0.1;
  }
}

function applyAxesPatch(targetAxes, targetButtons, patch) {
  if (!patch || typeof patch !== 'object') return;
  for (const key of ['leftStickX', 'leftStickY', 'rightStickX', 'rightStickY', 'l2', 'r2']) {
    if (patch[key] !== undefined) {
      applyAxisValue(targetAxes, targetButtons, key, patch[key]);
    }
  }
}

function applyTouchpadPatch(targetTouchpad, patch) {
  if (!patch || typeof patch !== 'object') return;
  if (patch.active !== undefined) targetTouchpad.touch1Active = Boolean(patch.active);
  if (patch.touch1Active !== undefined) targetTouchpad.touch1Active = Boolean(patch.touch1Active);
  if (patch.touch2Active !== undefined) targetTouchpad.touch2Active = Boolean(patch.touch2Active);
  if (patch.x !== undefined) {
    targetTouchpad.touch1X = Math.max(0, Math.min(TOUCHPAD_WIDTH - 1, Math.round(Number(patch.x) || 0)));
  }
  if (patch.y !== undefined) {
    targetTouchpad.touch1Y = Math.max(0, Math.min(TOUCHPAD_HEIGHT - 1, Math.round(Number(patch.y) || 0)));
  }
  if (patch.touch1X !== undefined) {
    targetTouchpad.touch1X = Math.max(0, Math.min(TOUCHPAD_WIDTH - 1, Math.round(Number(patch.touch1X) || 0)));
  }
  if (patch.touch1Y !== undefined) {
    targetTouchpad.touch1Y = Math.max(0, Math.min(TOUCHPAD_HEIGHT - 1, Math.round(Number(patch.touch1Y) || 0)));
  }
  if (patch.touch2X !== undefined) {
    targetTouchpad.touch2X = Math.max(0, Math.min(TOUCHPAD_WIDTH - 1, Math.round(Number(patch.touch2X) || 0)));
  }
  if (patch.touch2Y !== undefined) {
    targetTouchpad.touch2Y = Math.max(0, Math.min(TOUCHPAD_HEIGHT - 1, Math.round(Number(patch.touch2Y) || 0)));
  }
}

function applyImuPatch(targetImu, patch) {
  if (!patch || typeof patch !== 'object') return;
  for (const key of ['gyroX', 'gyroY', 'gyroZ', 'accelX', 'accelY', 'accelZ']) {
    if (patch[key] !== undefined && Number.isFinite(Number(patch[key]))) {
      targetImu[key] = Number(Number(patch[key]).toFixed(4));
    }
  }
}

function sendJson(res, statusCode, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
  });
  res.end(body);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > 1024 * 1024) {
        reject(new Error('Request body too large'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (chunks.length === 0) {
        resolve({});
        return;
      }
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        reject(new Error('Invalid JSON payload'));
      }
    });
    req.on('error', reject);
  });
}

function serveStaticFile(urlPathname, publicDir, headOnly, res) {
  const relPath = urlPathname === '/' ? 'index.html' : urlPathname.replace(/^\/+/, '');
  const resolved = path.resolve(publicDir, relPath);
  const publicRoot = path.resolve(publicDir);

  if (!resolved.startsWith(publicRoot + path.sep) && resolved !== path.join(publicRoot, 'index.html')) {
    sendJson(res, 403, { ok: false, error: 'Forbidden' });
    return;
  }

  fs.stat(resolved, (err, stats) => {
    if (err || !stats.isFile()) {
      sendJson(res, 404, { ok: false, error: 'Not Found' });
      return;
    }
    const ext = path.extname(resolved).toLowerCase();
    const contentType = MIME_TYPES[ext] || 'application/octet-stream';
    res.writeHead(200, {
      'Content-Type': contentType,
      'Content-Length': stats.size,
      'Cache-Control': 'no-cache',
    });
    if (headOnly) {
      res.end();
      return;
    }
    fs.createReadStream(resolved).pipe(res);
  });
}

// Direct CLI entrypoint execution
if (process.argv[1] && path.resolve(process.argv[1]) === __filename) {
  const host = process.env.HOST || '127.0.0.1';
  const port = Number(process.env.PORT || 8765);
  const bridge = createBridgeServer();
  bridge.start(port, host).catch((err) => {
    console.error('[DS4-Bridge] Failed to start server:', err);
    process.exit(1);
  });

  const shutdown = async () => {
    await bridge.stop();
    process.exit(0);
  };
  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
}
