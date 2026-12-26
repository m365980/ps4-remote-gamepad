/**
 * PS4 DualShock 4 Web Companion & Simulator Studio Client
 *
 * Connects simultaneously to:
 * 1. Bridge WebSocket (`ws://<host>/ws`) for bidirectional sync with the Flutter mobile app & Node HID bridge
 * 2. W3C Gamepad API (`navigator.getGamepads()` + `vibrationActuator.playEffect('dual-rumble', ...)`)
 * 3. Browser WebHID API (`navigator.hid.requestDevice({ filters: [{ vendorId: 0x054c }] })`)
 *    for direct browser-to-DualShock 4 raw 0x01/0x11 input & 0x05/0x11 lightbar/rumble output reports!
 */

const TOUCHPAD_W = 1920;
const TOUCHPAD_H = 942;

// Authentic 64-byte USB (0x01) & 78-byte Bluetooth (0x11) DualShock 4 sample packets
const SAMPLE_HID_PACKETS = {
  // USB 0x01: Cross + R1 + R2(85%) + LeftStick(0.65, -0.45) + Battery 90% + Touch1(1180, 420)
  usb_combat: buildSampleUsbHex({
    lx: 210,
    ly: 70,
    rx: 128,
    ry: 128,
    b5: 0x28, // Cross (0x20) + Neutral Hat (0x08)
    b6: 0x0a, // R1 (0x02) + R2Btn (0x08)
    b7: 0x04,
    l2: 0,
    r2: 218,
    gyroX: 320,
    gyroY: -180,
    gyroZ: 95,
    accelX: 950,
    accelY: -410,
    accelZ: 7900,
    battery: 0x19,
    t1Active: true,
    t1X: 1180,
    t1Y: 420,
  }),
  // USB 0x01: Triangle + Circle + Two-Finger Multi-Touch (480,260) & (1420,680)
  usb_touch: buildSampleUsbHex({
    lx: 128,
    ly: 128,
    rx: 64,
    ry: 192,
    b5: 0xc0, // Triangle (0x80) + Circle (0x40) + D-Pad Up (0x00)
    b6: 0x00,
    b7: 0x02, // Touchpad click
    l2: 140,
    r2: 40,
    gyroX: -240,
    gyroY: 510,
    gyroZ: -110,
    accelX: -1200,
    accelY: 1650,
    accelZ: 7600,
    battery: 0x1a,
    t1Active: true,
    t1X: 480,
    t1Y: 260,
    t2Active: true,
    t2X: 1420,
    t2Y: 680,
  }),
  // Bluetooth 0x11 (78 bytes): Square + L1 + D-Pad Left (hat=6) + RightStick
  bt_packet: buildSampleBtHex(),
};

function buildSampleUsbHex(cfg) {
  const b = new Uint8Array(64);
  b[0] = 0x01;
  b[1] = cfg.lx ?? 128;
  b[2] = cfg.ly ?? 128;
  b[3] = cfg.rx ?? 128;
  b[4] = cfg.ry ?? 128;
  b[5] = cfg.b5 ?? 0x08;
  b[6] = cfg.b6 ?? 0x00;
  b[7] = cfg.b7 ?? 0x00;
  b[8] = cfg.l2 ?? 0;
  b[9] = cfg.r2 ?? 0;
  writeI16(b, 13, cfg.gyroX ?? 0);
  writeI16(b, 15, cfg.gyroY ?? 0);
  writeI16(b, 17, cfg.gyroZ ?? 0);
  writeI16(b, 19, cfg.accelX ?? 0);
  writeI16(b, 21, cfg.accelY ?? 0);
  writeI16(b, 23, cfg.accelZ ?? 8192);
  b[30] = cfg.battery ?? 0x19;
  b[33] = 0x01;
  const t1X = cfg.t1X ?? 960;
  const t1Y = cfg.t1Y ?? 471;
  b[35] = cfg.t1Active ? 0x01 : 0x80;
  b[36] = t1X & 0xff;
  b[37] = ((t1X >>> 8) & 0x0f) | ((t1Y & 0x0f) << 4);
  b[38] = (t1Y >>> 4) & 0xff;
  const t2X = cfg.t2X ?? 0;
  const t2Y = cfg.t2Y ?? 0;
  b[39] = cfg.t2Active ? 0x02 : 0x80;
  b[40] = t2X & 0xff;
  b[41] = ((t2X >>> 8) & 0x0f) | ((t2Y & 0x0f) << 4);
  b[42] = (t2Y >>> 4) & 0xff;
  return toHex(b);
}

function buildSampleBtHex() {
  const b = new Uint8Array(78);
  b[0] = 0x11;
  b[1] = 0xc0;
  b[2] = 0x00;
  b[3] = 90;  // LX
  b[4] = 128; // LY
  b[5] = 195; // RX
  b[6] = 105; // RY
  b[7] = 0x16; // Square (0x10) + D-Pad Left hat=6
  b[8] = 0x01; // L1
  b[9] = 0x00;
  b[10] = 180; // L2
  b[11] = 0;
  writeI16(b, 25, 8192); // Accel Z at USB 23 + 2
  b[32] = 0x07; // BT battery ~88%
  b[37] = 0x80;
  b[41] = 0x80;
  const crc = crc32Bytes(b.subarray(0, 74), 0xa1);
  b[74] = crc & 0xff;
  b[75] = (crc >>> 8) & 0xff;
  b[76] = (crc >>> 16) & 0xff;
  b[77] = (crc >>> 24) & 0xff;
  return toHex(b);
}

function writeI16(buf, offset, val) {
  const v = val < 0 ? val + 0x10000 : val;
  buf[offset] = v & 0xff;
  buf[offset + 1] = (v >>> 8) & 0xff;
}

function toHex(uint8, spaced = false) {
  const parts = [];
  for (let i = 0; i < uint8.length; i++) {
    parts.push(uint8[i].toString(16).padStart(2, '0'));
  }
  return parts.join(spaced ? ' ' : '');
}

function formatSpacedHex(hexStr, maxBytes = 24) {
  if (!hexStr) return '';
  const clean = hexStr.replace(/[^0-9a-fA-F]/g, '');
  const pairs = [];
  const totalBytes = Math.floor(clean.length / 2);
  const count = Math.min(totalBytes, maxBytes);
  for (let i = 0; i < count; i++) {
    pairs.push(clean.slice(i * 2, i * 2 + 2).toUpperCase());
  }
  return totalBytes > maxBytes
    ? `${pairs.join(' ')} … (${totalBytes}B)`
    : `${pairs.join(' ')} (${totalBytes}B)`;
}

// IEEE 802.3 CRC-32 for WebHID Bluetooth 0x11 output reports
const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) {
      c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    t[i] = c >>> 0;
  }
  return t;
})();

function crc32Bytes(bytes, seedByte) {
  let crc = 0xffffffff;
  if (seedByte !== undefined) {
    crc = CRC_TABLE[(crc ^ seedByte) & 0xff] ^ (crc >>> 8);
  }
  for (let i = 0; i < bytes.length; i++) {
    crc = CRC_TABLE[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

// Studio Runtime State
const store = {
  ws: null,
  wsConnected: false,
  webHidDevice: null,
  activeGamepadIndex: null,
  filter: 'all',
  logs: [],
  demoTimer: null,
  demoPhase: 0,
  draggingStick: null,
  draggingTouchpad: false,
  state: {
    source: 'simulator',
    connectionMode: 'websocket',
    battery: 92,
    buttons: {},
    axes: { leftStickX: 0, leftStickY: 0, rightStickX: 0, rightStickY: 0, l2: 0, r2: 0 },
    touchpad: {
      touch1Active: false,
      touch2Active: false,
      touch1X: 960,
      touch1Y: 471,
      touch2X: 0,
      touch2Y: 0,
    },
    imu: { gyroX: 0, gyroY: 0, gyroZ: 0, accelX: 0, accelY: 0, accelZ: 1 },
  },
  feedback: {
    rumbleWeak: 0,
    rumbleStrong: 0,
    lightbar: { r: 0, g: 82, b: 204 },
    flashOn: 0,
    flashOff: 0,
  },
};

// DOM References
const dom = {
  wsBadge: document.getElementById('ws-status-badge'),
  wsText: document.getElementById('ws-status-text'),
  sourceLabel: document.getElementById('active-source-label'),
  batteryLabel: document.getElementById('battery-label'),
  gamepadPill: document.getElementById('gamepad-api-pill'),
  webhidPill: document.getElementById('webhid-api-pill'),
  btnWebHid: document.getElementById('btn-connect-webhid'),
  svgLightbarGlow: document.getElementById('svg-lightbar-glow'),
  svgLightbarCore: document.getElementById('svg-lightbar-core'),
  lightbarCode: document.getElementById('lightbar-rgb-code'),
  l2Slider: document.getElementById('l2-slider'),
  r2Slider: document.getElementById('r2-slider'),
  l2Meter: document.getElementById('l2-meter-fill'),
  r2Meter: document.getElementById('r2-meter-fill'),
  l2Pct: document.getElementById('l2-pct-label'),
  r2Pct: document.getElementById('r2-pct-label'),
  leftWell: document.getElementById('left-stick-well'),
  rightWell: document.getElementById('right-stick-well'),
  leftKnob: document.getElementById('left-stick-knob'),
  rightKnob: document.getElementById('right-stick-knob'),
  leftReadout: document.getElementById('left-stick-readout'),
  rightReadout: document.getElementById('right-stick-readout'),
  touchpad: document.getElementById('touchpad-surface'),
  touchCursor1: document.getElementById('touch-cursor-1'),
  touchCursor2: document.getElementById('touch-cursor-2'),
  touchCoords: document.getElementById('touchpad-coords-label'),
  gyroReadout: document.getElementById('gyro-readout'),
  accelReadout: document.getElementById('accel-readout'),
  gyroBars: [
    document.getElementById('gyro-x-bar'),
    document.getElementById('gyro-y-bar'),
    document.getElementById('gyro-z-bar'),
  ],
  accelBars: [
    document.getElementById('accel-x-bar'),
    document.getElementById('accel-y-bar'),
    document.getElementById('accel-z-bar'),
  ],
  activeBtnsCount: document.getElementById('active-buttons-count'),
  liveHidPreview: document.getElementById('live-hid-preview'),
  rgbR: document.getElementById('rgb-r'),
  rgbG: document.getElementById('rgb-g'),
  rgbB: document.getElementById('rgb-b'),
  rgbRVal: document.getElementById('rgb-r-val'),
  rgbGVal: document.getElementById('rgb-g-val'),
  rgbBVal: document.getElementById('rgb-b-val'),
  rumbleWeak: document.getElementById('rumble-weak'),
  rumbleStrong: document.getElementById('rumble-strong'),
  rumbleWeakVal: document.getElementById('rumble-weak-val'),
  rumbleStrongVal: document.getElementById('rumble-strong-val'),
  flashOn: document.getElementById('flash-on'),
  flashOff: document.getElementById('flash-off'),
  flashOnVal: document.getElementById('flash-on-val'),
  flashOffVal: document.getElementById('flash-off-val'),
  btnSendFeedback: document.getElementById('btn-send-feedback'),
  btnTelemetryDemo: document.getElementById('btn-telemetry-demo'),
  hidHexInput: document.getElementById('hid-hex-input'),
  btnInjectHid: document.getElementById('btn-inject-hid'),
  streamList: document.getElementById('action-stream-list'),
  btnClearLog: document.getElementById('btn-clear-log'),
};

dom.hidHexInput.value = SAMPLE_HID_PACKETS.usb_combat;

/* ---------------- WebSocket Connection ---------------- */
function connectBridgeWebSocket() {
  const proto = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
  const wsUrl = `${proto}//${window.location.host}/ws`;
  const ws = new WebSocket(wsUrl);
  store.ws = ws;

  ws.addEventListener('open', () => {
    store.wsConnected = true;
    dom.wsBadge.classList.remove('badge-offline');
    dom.wsBadge.classList.add('badge-online');
    dom.wsText.textContent = `Connected • ${wsUrl}`;
  });

  ws.addEventListener('message', (ev) => {
    try {
      const msg = JSON.parse(ev.data);
      handleBridgeMessage(msg);
    } catch {
      // Ignore non-JSON frames
    }
  });

  ws.addEventListener('close', () => {
    store.wsConnected = false;
    dom.wsBadge.classList.remove('badge-online');
    dom.wsBadge.classList.add('badge-offline');
    dom.wsText.textContent = 'Bridge Disconnected — Retrying…';
    setTimeout(connectBridgeWebSocket, 1800);
  });
}

function sendWs(payload) {
  if (store.ws && store.ws.readyState === WebSocket.OPEN) {
    store.ws.send(JSON.stringify(payload));
  }
}

function handleBridgeMessage(msg) {
  if (msg.type === 'connection_info') {
    appendLog({
      direction: 'received',
      summary: `Bridge Ready (${msg.hidDriver}) • Client ${String(msg.clientId).slice(0, 8)}`,
      rawReportHex: '',
      timestamp: msg.timestamp,
    });
    return;
  }

  if (msg.type === 'controller_state') {
    store.state = {
      ...store.state,
      ...msg,
      buttons: { ...(msg.buttons || {}) },
      axes: { ...store.state.axes, ...(msg.axes || {}) },
      touchpad: { ...store.state.touchpad, ...(msg.touchpad || {}) },
      imu: { ...store.state.imu, ...(msg.imu || {}) },
    };
    renderControllerState();
    return;
  }

  if (msg.type === 'feedback_command') {
    const lb = msg.lightbar || {
      r: msg.lightbarR ?? 0,
      g: msg.lightbarG ?? 82,
      b: msg.lightbarB ?? 204,
    };
    store.feedback = {
      rumbleWeak: msg.rumbleWeak ?? 0,
      rumbleStrong: msg.rumbleStrong ?? 0,
      lightbar: lb,
      flashOn: msg.flashOn ?? 0,
      flashOff: msg.flashOff ?? 0,
    };
    renderFeedbackState();
    applyLocalBrowserHaptics(store.feedback);
    return;
  }

  if (msg.type === 'action_ack') {
    appendLog({
      id: msg.id,
      direction: msg.direction || 'sent',
      summary: msg.summary || msg.title || 'DS4 Action',
      rawReportHex: msg.rawReportHex || msg.rawHex || '',
      timestamp: msg.timestamp || Date.now(),
    });
    if (msg.rawReportHex && msg.action !== 'feedback_command') {
      dom.liveHidPreview.textContent = formatSpacedHex(msg.rawReportHex, 18);
    }
  }
}

/* ---------------- Rendering DualShock 4 State & Lightbar ---------------- */
function renderControllerState() {
  const { buttons, axes, touchpad, imu, battery, source } = store.state;

  dom.sourceLabel.textContent = source || 'simulator';
  dom.batteryLabel.textContent = `${battery ?? 90}%`;

  // Highlight active buttons
  let pressedCount = 0;
  document.querySelectorAll('.ds4-btn[data-button]').forEach((btnEl) => {
    const key = btnEl.dataset.button;
    const isPressed = Boolean(buttons[key]);
    if (isPressed) pressedCount++;
    btnEl.classList.toggle('pressed', isPressed);
  });
  dom.activeBtnsCount.textContent = `${pressedCount} pressed`;

  // Triggers L2 / R2
  const l2Pct = Math.round((axes.l2 || 0) * 100);
  const r2Pct = Math.round((axes.r2 || 0) * 100);
  dom.l2Pct.textContent = `${l2Pct}%`;
  dom.r2Pct.textContent = `${r2Pct}%`;
  dom.l2Meter.style.width = `${l2Pct}%`;
  dom.r2Meter.style.width = `${r2Pct}%`;
  if (document.activeElement !== dom.l2Slider) dom.l2Slider.value = String(l2Pct);
  if (document.activeElement !== dom.r2Slider) dom.r2Slider.value = String(r2Pct);

  // Left & Right Analog Sticks
  if (store.draggingStick !== 'left') {
    positionStickKnob(dom.leftKnob, axes.leftStickX || 0, axes.leftStickY || 0);
  }
  if (store.draggingStick !== 'right') {
    positionStickKnob(dom.rightKnob, axes.rightStickX || 0, axes.rightStickY || 0);
  }
  dom.leftReadout.textContent = `${(axes.leftStickX || 0).toFixed(2)}, ${(axes.leftStickY || 0).toFixed(2)}`;
  dom.rightReadout.textContent = `${(axes.rightStickX || 0).toFixed(2)}, ${(axes.rightStickY || 0).toFixed(2)}`;

  // Touchpad 1920x942
  dom.touchpad.classList.toggle(
    'active-touch',
    Boolean(touchpad.touch1Active || touchpad.touch2Active || buttons.touchpadClick)
  );
  if (touchpad.touch1Active) {
    dom.touchCursor1.classList.remove('hidden');
    dom.touchCursor1.style.left = `${(touchpad.touch1X / TOUCHPAD_W) * 100}%`;
    dom.touchCursor1.style.top = `${(touchpad.touch1Y / TOUCHPAD_H) * 100}%`;
    dom.touchCoords.textContent = `T1(${touchpad.touch1X}, ${touchpad.touch1Y})${
      touchpad.touch2Active ? ` • T2(${touchpad.touch2X}, ${touchpad.touch2Y})` : ''
    }`;
  } else {
    dom.touchCursor1.classList.add('hidden');
    dom.touchCoords.textContent = '1920×942 Touchpad';
  }

  if (touchpad.touch2Active) {
    dom.touchCursor2.classList.remove('hidden');
    dom.touchCursor2.style.left = `${(touchpad.touch2X / TOUCHPAD_W) * 100}%`;
    dom.touchCursor2.style.top = `${(touchpad.touch2Y / TOUCHPAD_H) * 100}%`;
  } else {
    dom.touchCursor2.classList.add('hidden');
  }

  // IMU Gyro & Accel
  const gx = imu.gyroX || 0;
  const gy = imu.gyroY || 0;
  const gz = imu.gyroZ || 0;
  const ax = imu.accelX || 0;
  const ay = imu.accelY || 0;
  const az = imu.accelZ ?? 1;
  dom.gyroReadout.textContent = `X:${gx.toFixed(2)} Y:${gy.toFixed(2)} Z:${gz.toFixed(2)}`;
  dom.accelReadout.textContent = `X:${ax.toFixed(2)} Y:${ay.toFixed(2)} Z:${az.toFixed(2)}`;

  [gx, gy, gz].forEach((val, idx) => {
    const pct = Math.max(4, Math.min(96, 50 + val * 35));
    dom.gyroBars[idx].style.width = `${pct}%`;
  });
  [ax, ay, az].forEach((val, idx) => {
    const pct = Math.max(4, Math.min(96, 50 + val * 35));
    dom.accelBars[idx].style.width = `${pct}%`;
  });
}

function positionStickKnob(knobEl, normX, normY) {
  const maxPx = 22;
  const dx = Math.max(-1, Math.min(1, normX)) * maxPx;
  const dy = Math.max(-1, Math.min(1, normY)) * maxPx;
  knobEl.style.transform = `translate(${dx.toFixed(1)}px, ${dy.toFixed(1)}px)`;
}

function renderFeedbackState() {
  const { r, g, b } = store.feedback.lightbar;
  const rgbCss = `${r}, ${g}, ${b}`;
  document.documentElement.style.setProperty('--lightbar-rgb', rgbCss);
  dom.svgLightbarGlow.setAttribute('fill', `rgb(${rgbCss})`);
  dom.svgLightbarCore.setAttribute('fill', `rgb(${rgbCss})`);
  dom.lightbarCode.textContent = `RGB(${r}, ${g}, ${b})`;

  dom.rgbR.value = String(r);
  dom.rgbG.value = String(g);
  dom.rgbB.value = String(b);
  dom.rgbRVal.textContent = String(r);
  dom.rgbGVal.textContent = String(g);
  dom.rgbBVal.textContent = String(b);

  dom.rumbleWeak.value = String(store.feedback.rumbleWeak);
  dom.rumbleStrong.value = String(store.feedback.rumbleStrong);
  dom.rumbleWeakVal.textContent = String(store.feedback.rumbleWeak);
  dom.rumbleStrongVal.textContent = String(store.feedback.rumbleStrong);

  dom.flashOn.value = String(store.feedback.flashOn);
  dom.flashOff.value = String(store.feedback.flashOff);
  dom.flashOnVal.textContent = String(store.feedback.flashOn);
  dom.flashOffVal.textContent = String(store.feedback.flashOff);
}

/* ---------------- Interactive DS4 Controls (Send Actions) ---------------- */
document.querySelectorAll('.ds4-btn[data-button]').forEach((btnEl) => {
  const buttonName = btnEl.dataset.button;
  let activePress = false;

  const press = (e) => {
    e.preventDefault();
    if (activePress) return;
    activePress = true;
    btnEl.classList.add('pressed');
    sendWs({
      type: 'send_action',
      action: 'button_press',
      source: 'virtual_app',
      payload: { button: buttonName, pressed: true },
    });
  };

  const release = () => {
    if (!activePress) return;
    activePress = false;
    btnEl.classList.remove('pressed');
    sendWs({
      type: 'send_action',
      action: 'button_press',
      source: 'virtual_app',
      payload: { button: buttonName, pressed: false },
    });
  };

  btnEl.addEventListener('pointerdown', press);
  btnEl.addEventListener('pointerup', release);
  btnEl.addEventListener('pointerleave', release);
  btnEl.addEventListener('pointercancel', release);
});

// Analog Trigger Sliders (L2 / R2)
dom.l2Slider.addEventListener('input', () => {
  const val = Number(dom.l2Slider.value) / 100;
  sendWs({
    type: 'send_action',
    action: 'axis_move',
    source: 'virtual_app',
    payload: { axis: 'l2', value: val },
  });
});

dom.r2Slider.addEventListener('input', () => {
  const val = Number(dom.r2Slider.value) / 100;
  sendWs({
    type: 'send_action',
    action: 'axis_move',
    source: 'virtual_app',
    payload: { axis: 'r2', value: val },
  });
});

// Draggable 2D Analog Sticks
function bindAnalogStick(wellEl, knobEl, stickSide) {
  const updateFromPointer = (ev) => {
    const rect = wellEl.getBoundingClientRect();
    const cx = rect.left + rect.width / 2;
    const cy = rect.top + rect.height / 2;
    const radius = rect.width / 2;
    let nx = (ev.clientX - cx) / radius;
    let ny = (ev.clientY - cy) / radius;
    const mag = Math.hypot(nx, ny);
    if (mag > 1) {
      nx /= mag;
      ny /= mag;
    }
    positionStickKnob(knobEl, nx, ny);
    sendWs({
      type: 'send_action',
      action: 'axis_move',
      source: 'virtual_app',
      payload: {
        stick: stickSide,
        x: Number(nx.toFixed(3)),
        y: Number(ny.toFixed(3)),
      },
    });
  };

  wellEl.addEventListener('pointerdown', (ev) => {
    ev.preventDefault();
    wellEl.setPointerCapture(ev.pointerId);
    store.draggingStick = stickSide;
    updateFromPointer(ev);
  });

  wellEl.addEventListener('pointermove', (ev) => {
    if (store.draggingStick === stickSide) {
      updateFromPointer(ev);
    }
  });

  const endDrag = () => {
    if (store.draggingStick !== stickSide) return;
    store.draggingStick = null;
    positionStickKnob(knobEl, 0, 0);
    sendWs({
      type: 'send_action',
      action: 'axis_move',
      source: 'virtual_app',
      payload: { stick: stickSide, x: 0, y: 0 },
    });
  };

  wellEl.addEventListener('pointerup', endDrag);
  wellEl.addEventListener('pointercancel', endDrag);
}

bindAnalogStick(dom.leftWell, dom.leftKnob, 'left');
bindAnalogStick(dom.rightWell, dom.rightKnob, 'right');

// Interactive Capacitive Touchpad Surface (1920 x 942)
function updateTouchpadFromEvent(ev, active) {
  const rect = dom.touchpad.getBoundingClientRect();
  const relX = Math.max(0, Math.min(1, (ev.clientX - rect.left) / rect.width));
  const relY = Math.max(0, Math.min(1, (ev.clientY - rect.top) / rect.height));
  const x = Math.round(relX * (TOUCHPAD_W - 1));
  const y = Math.round(relY * (TOUCHPAD_H - 1));
  sendWs({
    type: 'send_action',
    action: 'touchpad',
    source: 'virtual_app',
    payload: {
      touch1Active: active,
      touch1X: x,
      touch1Y: y,
    },
  });
}

dom.touchpad.addEventListener('pointerdown', (ev) => {
  if (ev.target.closest('button')) return;
  ev.preventDefault();
  dom.touchpad.setPointerCapture(ev.pointerId);
  store.draggingTouchpad = true;
  updateTouchpadFromEvent(ev, true);
});

dom.touchpad.addEventListener('pointermove', (ev) => {
  if (store.draggingTouchpad) {
    updateTouchpadFromEvent(ev, true);
  }
});

const releaseTouchpad = (ev) => {
  if (!store.draggingTouchpad) return;
  store.draggingTouchpad = false;
  updateTouchpadFromEvent(ev, false);
};
dom.touchpad.addEventListener('pointerup', releaseTouchpad);
dom.touchpad.addEventListener('pointercancel', releaseTouchpad);

/* ---------------- Lightbar RGB, Rumble & Macros Console ---------------- */
function syncLightbarPreviewFromInputs() {
  const r = Number(dom.rgbR.value);
  const g = Number(dom.rgbG.value);
  const b = Number(dom.rgbB.value);
  dom.rgbRVal.textContent = String(r);
  dom.rgbGVal.textContent = String(g);
  dom.rgbBVal.textContent = String(b);
  dom.rumbleWeakVal.textContent = dom.rumbleWeak.value;
  dom.rumbleStrongVal.textContent = dom.rumbleStrong.value;
  dom.flashOnVal.textContent = dom.flashOn.value;
  dom.flashOffVal.textContent = dom.flashOff.value;

  const rgbCss = `${r}, ${g}, ${b}`;
  document.documentElement.style.setProperty('--lightbar-rgb', rgbCss);
  dom.svgLightbarGlow.setAttribute('fill', `rgb(${rgbCss})`);
  dom.svgLightbarCore.setAttribute('fill', `rgb(${rgbCss})`);
  dom.lightbarCode.textContent = `RGB(${r}, ${g}, ${b})`;
}

[dom.rgbR, dom.rgbG, dom.rgbB, dom.rumbleWeak, dom.rumbleStrong, dom.flashOn, dom.flashOff].forEach(
  (el) => el.addEventListener('input', syncLightbarPreviewFromInputs)
);

document.querySelectorAll('.swatch-btn').forEach((swatch) => {
  swatch.addEventListener('click', () => {
    const [r, g, b] = swatch.dataset.rgb.split(',').map(Number);
    dom.rgbR.value = String(r);
    dom.rgbG.value = String(g);
    dom.rgbB.value = String(b);
    syncLightbarPreviewFromInputs();
    dispatchFeedbackToController();
  });
});

function dispatchFeedbackToController() {
  const payload = {
    type: 'feedback_command',
    rumbleWeak: Number(dom.rumbleWeak.value),
    rumbleStrong: Number(dom.rumbleStrong.value),
    lightbar: {
      r: Number(dom.rgbR.value),
      g: Number(dom.rgbG.value),
      b: Number(dom.rgbB.value),
    },
    flashOn: Number(dom.flashOn.value),
    flashOff: Number(dom.flashOff.value),
  };
  sendWs(payload);
}

dom.btnSendFeedback.addEventListener('click', dispatchFeedbackToController);

document.querySelectorAll('[data-macro]').forEach((btn) => {
  btn.addEventListener('click', () => {
    sendWs({
      type: 'send_action',
      action: 'macro',
      payload: { macro: btn.dataset.macro },
    });
  });
});

// Live DS4 Incoming Telemetry Demo (Simulates 64-byte physical DualShock 4 HID reports!)
dom.btnTelemetryDemo.addEventListener('click', () => {
  if (store.demoTimer) {
    clearInterval(store.demoTimer);
    store.demoTimer = null;
    dom.btnTelemetryDemo.classList.remove('running');
    dom.btnTelemetryDemo.textContent = 'Live DS4 Telemetry Demo: OFF';
    return;
  }

  dom.btnTelemetryDemo.classList.add('running');
  dom.btnTelemetryDemo.textContent = 'Live DS4 Telemetry Demo: STREAMING';

  store.demoTimer = setInterval(() => {
    store.demoPhase += 0.28;
    const t = store.demoPhase;
    const lx = Math.round(128 + Math.sin(t) * 96);
    const ly = Math.round(128 + Math.cos(t * 0.85) * 88);
    const rx = Math.round(128 + Math.cos(t * 1.15) * 92);
    const ry = Math.round(128 + Math.sin(t * 0.65) * 75);
    const r2 = Math.round(((Math.sin(t) + 1) / 2) * 240);
    const l2 = Math.round(((Math.cos(t) + 1) / 2) * 180);

    const cycle = Math.floor(t) % 4;
    const faceBit = [0x20, 0x40, 0x80, 0x10][cycle]; // Cross, Circle, Triangle, Square
    const hat = Math.floor(t * 1.5) % 9;

    const hex = buildSampleUsbHex({
      lx,
      ly,
      rx,
      ry,
      b5: faceBit | (hat & 0x0f),
      b6: r2 > 140 ? 0x0a : 0x01,
      b7: 0x00,
      l2,
      r2,
      gyroX: Math.round(Math.sin(t) * 650),
      gyroY: Math.round(Math.cos(t) * 540),
      gyroZ: Math.round(Math.sin(t * 0.5) * 380),
      accelX: Math.round(Math.sin(t * 0.7) * 2200),
      accelY: Math.round(Math.cos(t * 0.7) * 1800),
      accelZ: 7850,
      battery: 0x19,
      t1Active: true,
      t1X: Math.round(960 + Math.sin(t * 0.9) * 680),
      t1Y: Math.round(471 + Math.cos(t * 1.2) * 310),
    });

    sendWs({
      type: 'inject_hid_report',
      hex,
      bluetooth: false,
      source: 'physical_ds4',
    });
  }, 260);
});

// Raw DS4 HID Hex Packet Injector
document.querySelectorAll('[data-sample]').forEach((btn) => {
  btn.addEventListener('click', () => {
    const key = btn.dataset.sample;
    if (SAMPLE_HID_PACKETS[key]) {
      dom.hidHexInput.value = SAMPLE_HID_PACKETS[key];
    }
  });
});

dom.btnInjectHid.addEventListener('click', () => {
  const hex = dom.hidHexInput.value.trim();
  if (!hex) return;
  const cleanLen = hex.replace(/[^0-9a-fA-F]/g, '').length / 2;
  sendWs({
    type: 'inject_hid_report',
    hex,
    bluetooth: cleanLen >= 78 && hex.toLowerCase().startsWith('11'),
    source: 'physical_ds4',
  });
});

/* ---------------- Action Stream Log & Filtering ---------------- */
function appendLog(entry) {
  store.logs.unshift(entry);
  if (store.logs.length > 120) {
    store.logs.length = 120;
  }
  renderActionStream();
}

function renderActionStream() {
  const filtered = store.logs.filter(
    (item) => store.filter === 'all' || item.direction === store.filter
  );

  dom.streamList.innerHTML = '';
  for (const item of filtered.slice(0, 45)) {
    const row = document.createElement('div');
    row.className = 'stream-item';

    const top = document.createElement('div');
    top.className = 'stream-item-top';

    const pill = document.createElement('span');
    const dir = item.direction === 'received' ? 'received' : 'sent';
    pill.className = `dir-pill dir-${dir}`;
    pill.textContent = dir.toUpperCase();

    const time = document.createElement('span');
    time.className = 'stream-time';
    time.textContent = new Date(item.timestamp || Date.now()).toLocaleTimeString();

    top.append(pill, time);

    const summary = document.createElement('div');
    summary.className = 'stream-summary';
    summary.textContent = item.summary;

    row.append(top, summary);

    if (item.rawReportHex) {
      const hexEl = document.createElement('code');
      hexEl.className = 'stream-hex';
      hexEl.textContent = `HID Hex: ${formatSpacedHex(item.rawReportHex, 22)}`;
      row.append(hexEl);
    }

    dom.streamList.append(row);
  }
}

document.querySelectorAll('.tab-btn[data-filter]').forEach((tab) => {
  tab.addEventListener('click', () => {
    store.filter = tab.dataset.filter;
    document.querySelectorAll('.tab-btn[data-filter]').forEach((t) =>
      t.classList.toggle('active', t === tab)
    );
    renderActionStream();
  });
});

dom.btnClearLog.addEventListener('click', () => {
  store.logs = [];
  renderActionStream();
});

/* ---------------- Browser WebHID API Direct DualShock 4 Support ---------------- */
dom.btnWebHid.addEventListener('click', async () => {
  if (!('hid' in navigator)) {
    appendLog({
      direction: 'received',
      summary: 'WebHID API unavailable in this browser (use Chromium/Edge or Node HID Bridge)',
      timestamp: Date.now(),
    });
    return;
  }
  try {
    const devices = await navigator.hid.requestDevice({
      filters: [{ vendorId: 0x054c }],
    });
    if (!devices || devices.length === 0) return;
    const device = devices[0];
    if (!device.opened) {
      await device.open();
    }
    store.webHidDevice = device;
    dom.webhidPill.textContent = `WebHID: ${device.productName || 'DualShock 4'}`;
    dom.webhidPill.classList.add('active');

    device.addEventListener('inputreport', (event) => {
      const reportId = event.reportId;
      const body = new Uint8Array(event.data.buffer);
      const fullReport = new Uint8Array(body.length + 1);
      fullReport[0] = reportId;
      fullReport.set(body, 1);
      sendWs({
        type: 'inject_hid_report',
        hex: toHex(fullReport),
        bluetooth: reportId === 0x11 && fullReport.length >= 78,
        source: 'physical_ds4',
      });
    });
  } catch (err) {
    appendLog({
      direction: 'received',
      summary: `WebHID pairing cancelled or failed: ${err.message}`,
      timestamp: Date.now(),
    });
  }
});

/* ---------------- W3C Gamepad API Live Polling & Dual-Rumble ---------------- */
window.addEventListener('gamepadconnected', (ev) => {
  store.activeGamepadIndex = ev.gamepad.index;
  dom.gamepadPill.textContent = `Gamepad API: ${ev.gamepad.id.slice(0, 22)}`;
  dom.gamepadPill.classList.add('active');
});

window.addEventListener('gamepaddisconnected', (ev) => {
  if (store.activeGamepadIndex === ev.gamepad.index) {
    store.activeGamepadIndex = null;
    dom.gamepadPill.textContent = 'Gamepad API: Standby';
    dom.gamepadPill.classList.remove('active');
  }
});

let lastGamepadSignature = '';
function pollW3cGamepad() {
  if (store.activeGamepadIndex !== null && navigator.getGamepads) {
    const gp = navigator.getGamepads()[store.activeGamepadIndex];
    if (gp) {
      const b = (i) => Boolean(gp.buttons[i]?.pressed);
      const buttons = {
        cross: b(0),
        circle: b(1),
        square: b(2),
        triangle: b(3),
        l1: b(4),
        r1: b(5),
        l2Btn: b(6),
        r2Btn: b(7),
        share: b(8),
        options: b(9),
        l3: b(10),
        r3: b(11),
        dpadUp: b(12),
        dpadDown: b(13),
        dpadLeft: b(14),
        dpadRight: b(15),
        ps: b(16),
        touchpadClick: b(17),
      };
      const axes = {
        leftStickX: Number((gp.axes[0] || 0).toFixed(3)),
        leftStickY: Number((gp.axes[1] || 0).toFixed(3)),
        rightStickX: Number((gp.axes[2] || 0).toFixed(3)),
        rightStickY: Number((gp.axes[3] || 0).toFixed(3)),
        l2: Number((gp.buttons[6]?.value || 0).toFixed(3)),
        r2: Number((gp.buttons[7]?.value || 0).toFixed(3)),
      };
      const sig = JSON.stringify({ buttons, axes });
      if (sig !== lastGamepadSignature) {
        lastGamepadSignature = sig;
        sendWs({
          type: 'controller_state',
          source: 'physical_ds4',
          connectionMode: 'gamepad_api',
          connected: true,
          battery: 100,
          buttons,
          axes,
        });
      }
    }
  }
  requestAnimationFrame(pollW3cGamepad);
}

async function applyLocalBrowserHaptics(fb) {
  // 1. W3C Gamepad vibrationActuator dual-rumble
  if (store.activeGamepadIndex !== null && navigator.getGamepads) {
    const gp = navigator.getGamepads()[store.activeGamepadIndex];
    const actuator = gp?.vibrationActuator;
    if (actuator && typeof actuator.playEffect === 'function') {
      const weakMag = (fb.rumbleWeak || 0) / 255;
      const strongMag = (fb.rumbleStrong || 0) / 255;
      if (weakMag > 0 || strongMag > 0) {
        actuator
          .playEffect('dual-rumble', {
            startDelay: 0,
            duration: 380,
            weakMagnitude: weakMag,
            strongMagnitude: strongMag,
          })
          .catch(() => {});
      }
    }
  }

  // 2. Direct WebHID DualShock 4 Output Report (0x05 USB / 0x11 Bluetooth with CRC-32)
  if (store.webHidDevice && store.webHidDevice.opened) {
    try {
      const isBt = store.webHidDevice.collections?.some((c) =>
        c.outputReports?.some((r) => r.reportId === 0x11)
      );
      if (isBt) {
        const full = new Uint8Array(78);
        full[0] = 0x11;
        full[1] = 0xc0;
        full[2] = 0x20;
        full[3] = 0x07;
        full[4] = 0x04;
        full[6] = fb.rumbleWeak & 0xff;
        full[7] = fb.rumbleStrong & 0xff;
        full[8] = fb.lightbar.r & 0xff;
        full[9] = fb.lightbar.g & 0xff;
        full[10] = fb.lightbar.b & 0xff;
        full[11] = fb.flashOn & 0xff;
        full[12] = fb.flashOff & 0xff;
        const crc = crc32Bytes(full.subarray(0, 74), 0xa2);
        full[74] = crc & 0xff;
        full[75] = (crc >>> 8) & 0xff;
        full[76] = (crc >>> 16) & 0xff;
        full[77] = (crc >>> 24) & 0xff;
        await store.webHidDevice.sendReport(0x11, full.subarray(1));
      } else {
        const usbBody = new Uint8Array(31);
        usbBody[0] = 0x07;
        usbBody[1] = 0x04;
        usbBody[2] = 0x00;
        usbBody[3] = fb.rumbleWeak & 0xff;
        usbBody[4] = fb.rumbleStrong & 0xff;
        usbBody[5] = fb.lightbar.r & 0xff;
        usbBody[6] = fb.lightbar.g & 0xff;
        usbBody[7] = fb.lightbar.b & 0xff;
        usbBody[8] = fb.flashOn & 0xff;
        usbBody[9] = fb.flashOff & 0xff;
        await store.webHidDevice.sendReport(0x05, usbBody);
      }
    } catch {
      // Ignore transient WebHID write failures
    }
  }
}

// Initialize Studio
renderControllerState();
renderFeedbackState();
connectBridgeWebSocket();
requestAnimationFrame(pollW3cGamepad);
