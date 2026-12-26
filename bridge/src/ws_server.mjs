/**
 * Zero-Dependency RFC-6455 WebSocket Server & Client Codec (Node.js Standard Library Only)
 *
 * Implements:
 * - HTTP Upgrade handshake with SHA-1 GUID 258EAFA5-E914-47DA-95CA-C5AB0DC85B11
 * - Text (0x1) & Binary (0x2) frames, Continuation (0x0) fragment assembly
 * - Masked client-to-server frames & unmasked server-to-client frames
 * - 7-bit, 16-bit (126), and 64-bit (127) extended payload lengths
 * - Control frames: Close (0x8), Ping (0x9), Pong (0xA)
 * - Lightweight RFC-6455 client helper for automated Node integration tests
 */

import crypto from 'node:crypto';
import { EventEmitter } from 'node:events';
import http from 'node:http';

export const WS_MAGIC_GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

const OPCODE_CONTINUATION = 0x0;
const OPCODE_TEXT = 0x1;
const OPCODE_BINARY = 0x2;
const OPCODE_CLOSE = 0x8;
const OPCODE_PING = 0x9;
const OPCODE_PONG = 0xa;

export function computeWebSocketAccept(secWebSocketKey) {
  return crypto
    .createHash('sha1')
    .update(String(secWebSocketKey).trim() + WS_MAGIC_GUID)
    .digest('base64');
}

/**
 * Encode an RFC-6455 WebSocket frame.
 *
 * @param {Buffer | Uint8Array | string} payload
 * @param {{ opcode?: number, fin?: boolean, mask?: boolean }} [options]
 * @returns {Buffer}
 */
export function encodeWsFrame(payload, options = {}) {
  const isString = typeof payload === 'string';
  const data = isString ? Buffer.from(payload, 'utf8') : Buffer.from(payload);
  const opcode = options.opcode ?? (isString ? OPCODE_TEXT : OPCODE_BINARY);
  const fin = options.fin !== false;
  const masked = Boolean(options.mask);

  const length = data.length;
  let headerLen = 2;
  if (length >= 126 && length < 65536) {
    headerLen += 2;
  } else if (length >= 65536) {
    headerLen += 8;
  }

  const maskKey = masked ? crypto.randomBytes(4) : null;
  const frame = Buffer.allocUnsafe(headerLen + (masked ? 4 : 0) + length);

  frame[0] = (fin ? 0x80 : 0x00) | (opcode & 0x0f);

  let offset = 2;
  if (length < 126) {
    frame[1] = (masked ? 0x80 : 0x00) | length;
  } else if (length < 65536) {
    frame[1] = (masked ? 0x80 : 0x00) | 126;
    frame.writeUInt16BE(length, 2);
    offset = 4;
  } else {
    frame[1] = (masked ? 0x80 : 0x00) | 127;
    frame.writeBigUInt64BE(BigInt(length), 2);
    offset = 10;
  }

  if (masked && maskKey) {
    maskKey.copy(frame, offset);
    offset += 4;
    for (let i = 0; i < length; i++) {
      frame[offset + i] = data[i] ^ maskKey[i & 3];
    }
  } else {
    data.copy(frame, offset);
  }

  return frame;
}

/**
 * Streaming RFC-6455 frame decoder handling split chunks, back-to-back frames,
 * masking, fragmentation, and control frames.
 */
class WsFrameStreamDecoder {
  constructor(onFrame, onProtocolError) {
    this.buffer = Buffer.alloc(0);
    this.fragments = [];
    this.fragmentOpcode = null;
    this.onFrame = onFrame;
    this.onProtocolError = onProtocolError;
    this.maxPayloadBytes = 4 * 1024 * 1024; // 4 MiB safety cap
  }

  push(chunk) {
    this.buffer = this.buffer.length === 0 ? chunk : Buffer.concat([this.buffer, chunk]);

    while (this.buffer.length >= 2) {
      const b0 = this.buffer[0];
      const b1 = this.buffer[1];
      const fin = (b0 & 0x80) !== 0;
      const opcode = b0 & 0x0f;
      const masked = (b1 & 0x80) !== 0;
      let payloadLen = b1 & 0x7f;
      let offset = 2;

      if (payloadLen === 126) {
        if (this.buffer.length < 4) return;
        payloadLen = this.buffer.readUInt16BE(2);
        offset = 4;
      } else if (payloadLen === 127) {
        if (this.buffer.length < 10) return;
        const bigLen = this.buffer.readBigUInt64BE(2);
        if (bigLen > BigInt(this.maxPayloadBytes)) {
          this.onProtocolError(new Error('WebSocket frame exceeds maximum payload limit'));
          return;
        }
        payloadLen = Number(bigLen);
        offset = 10;
      }

      if (payloadLen > this.maxPayloadBytes) {
        this.onProtocolError(new Error('WebSocket frame exceeds maximum payload limit'));
        return;
      }

      const maskLen = masked ? 4 : 0;
      const totalFrameLen = offset + maskLen + payloadLen;
      if (this.buffer.length < totalFrameLen) {
        return; // Wait for remaining bytes
      }

      let payload;
      if (masked) {
        const maskKey = this.buffer.subarray(offset, offset + 4);
        const start = offset + 4;
        payload = Buffer.allocUnsafe(payloadLen);
        for (let i = 0; i < payloadLen; i++) {
          payload[i] = this.buffer[start + i] ^ maskKey[i & 3];
        }
      } else {
        payload = Buffer.from(this.buffer.subarray(offset, offset + payloadLen));
      }

      this.buffer = this.buffer.subarray(totalFrameLen);

      // Control frames (Close, Ping, Pong) can arrive mid-fragmentation
      if ((opcode & 0x08) !== 0) {
        this.onFrame(opcode, payload);
        continue;
      }

      if (opcode === OPCODE_CONTINUATION) {
        if (this.fragmentOpcode === null) {
          this.onProtocolError(new Error('Unexpected WebSocket continuation frame'));
          return;
        }
        this.fragments.push(payload);
        if (fin) {
          const fullPayload = Buffer.concat(this.fragments);
          const doneOpcode = this.fragmentOpcode;
          this.fragments = [];
          this.fragmentOpcode = null;
          this.onFrame(doneOpcode, fullPayload);
        }
      } else if (opcode === OPCODE_TEXT || opcode === OPCODE_BINARY) {
        if (!fin) {
          this.fragmentOpcode = opcode;
          this.fragments = [payload];
        } else {
          this.onFrame(opcode, payload);
        }
      } else {
        this.onProtocolError(new Error(`Unsupported WebSocket opcode: 0x${opcode.toString(16)}`));
        return;
      }
    }
  }
}

/**
 * Represents a single connected WebSocket peer (server-side or client-side).
 */
export class WsConnection extends EventEmitter {
  constructor(socket, { id, maskOutgoing = false, request = null } = {}) {
    super();
    this.id = id || crypto.randomUUID();
    this.socket = socket;
    this.maskOutgoing = maskOutgoing;
    this.request = request;
    this.readyState = 1; // OPEN
    this.lastPongAt = Date.now();
    this._closeSent = false;
    this._pendingMessages = [];

    this.on('newListener', (event) => {
      if (event === 'message' && this._pendingMessages.length > 0) {
        queueMicrotask(() => {
          if (this.listenerCount('message') === 0) return;
          const queued = this._pendingMessages.splice(0);
          for (const [msgData, isBin] of queued) {
            this.emit('message', msgData, isBin);
          }
        });
      }
    });

    socket.setNoDelay(true);

    this.decoder = new WsFrameStreamDecoder(
      (opcode, payload) => this._handleFrame(opcode, payload),
      (err) => {
        this.emit('error', err);
        this.close(1002, err.message);
      }
    );

    socket.on('data', (chunk) => {
      this.decoder.push(chunk);
    });

    socket.on('error', (err) => {
      if (this.listenerCount('error') > 0) {
        this.emit('error', err);
      }
    });

    socket.on('close', () => {
      const wasOpen = this.readyState !== 3;
      this.readyState = 3; // CLOSED
      if (wasOpen) {
        this.emit('close', 1000, '');
      }
    });
  }

  _handleFrame(opcode, payload) {
    if (opcode === OPCODE_TEXT) {
      const text = payload.toString('utf8');
      if (this.listenerCount('message') === 0 && this._pendingMessages.length < 64) {
        this._pendingMessages.push([text, false]);
      } else {
        this.emit('message', text, false);
      }
    } else if (opcode === OPCODE_BINARY) {
      if (this.listenerCount('message') === 0 && this._pendingMessages.length < 64) {
        this._pendingMessages.push([payload, true]);
      } else {
        this.emit('message', payload, true);
      }
    } else if (opcode === OPCODE_PING) {
      this.pong(payload);
      this.emit('ping', payload);
    } else if (opcode === OPCODE_PONG) {
      this.lastPongAt = Date.now();
      this.emit('pong', payload);
    } else if (opcode === OPCODE_CLOSE) {
      let code = 1000;
      let reason = '';
      if (payload.length >= 2) {
        code = payload.readUInt16BE(0);
        reason = payload.subarray(2).toString('utf8');
      }
      if (!this._closeSent && !this.socket.destroyed && this.socket.writable) {
        this._closeSent = true;
        const reply = Buffer.allocUnsafe(2);
        reply.writeUInt16BE(code, 0);
        this.socket.write(
          encodeWsFrame(reply, { opcode: OPCODE_CLOSE, mask: this.maskOutgoing })
        );
      }
      this.readyState = 3;
      this.socket.end();
      this.emit('close', code, reason);
    }
  }

  send(data) {
    if (this.readyState !== 1 || this.socket.destroyed || !this.socket.writable) {
      return false;
    }
    const payload =
      typeof data === 'string' || data instanceof Uint8Array || Buffer.isBuffer(data)
        ? data
        : JSON.stringify(data);
    const frame = encodeWsFrame(payload, { mask: this.maskOutgoing });
    return this.socket.write(frame);
  }

  sendJson(obj) {
    return this.send(JSON.stringify(obj));
  }

  ping(payload = Buffer.alloc(0)) {
    if (this.readyState !== 1 || this.socket.destroyed || !this.socket.writable) return;
    this.socket.write(
      encodeWsFrame(payload, { opcode: OPCODE_PING, mask: this.maskOutgoing })
    );
  }

  pong(payload = Buffer.alloc(0)) {
    if (this.readyState !== 1 || this.socket.destroyed || !this.socket.writable) return;
    this.socket.write(
      encodeWsFrame(payload, { opcode: OPCODE_PONG, mask: this.maskOutgoing })
    );
  }

  close(code = 1000, reason = '') {
    if (this.readyState === 3) return;
    this.readyState = 2; // CLOSING
    if (!this._closeSent && !this.socket.destroyed && this.socket.writable) {
      this._closeSent = true;
      const reasonBuf = Buffer.from(String(reason).slice(0, 120), 'utf8');
      const payload = Buffer.allocUnsafe(2 + reasonBuf.length);
      payload.writeUInt16BE(code, 0);
      reasonBuf.copy(payload, 2);
      this.socket.write(
        encodeWsFrame(payload, { opcode: OPCODE_CLOSE, mask: this.maskOutgoing })
      );
    }
    this.readyState = 3;
    this.socket.end();
  }
}

/**
 * RFC-6455 WebSocket Server attached to a Node http.Server.
 */
export class MinimalWebSocketServer extends EventEmitter {
  constructor({ server, path = '/ws', heartbeatMs = 25000 } = {}) {
    super();
    this.path = path;
    this.clients = new Set();
    this._heartbeatTimer = null;

    if (server) {
      this.attach(server);
    }

    if (heartbeatMs > 0) {
      this._heartbeatTimer = setInterval(() => {
        for (const client of this.clients) {
          client.ping();
        }
      }, heartbeatMs);
      this._heartbeatTimer.unref?.();
    }
  }

  attach(server) {
    server.on('upgrade', (req, socket, head) => {
      this.handleUpgrade(req, socket, head);
    });
  }

  handleUpgrade(req, socket, head) {
    const reqUrl = new URL(req.url || '/', 'http://localhost');
    if (this.path && reqUrl.pathname !== this.path) {
      socket.write('HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n');
      socket.destroy();
      return;
    }

    const upgrade = String(req.headers.upgrade || '').toLowerCase();
    const key = req.headers['sec-websocket-key'];
    if (upgrade !== 'websocket' || !key) {
      socket.write('HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n');
      socket.destroy();
      return;
    }

    const accept = computeWebSocketAccept(key);
    const responseHeaders = [
      'HTTP/1.1 101 Switching Protocols',
      'Upgrade: websocket',
      'Connection: Upgrade',
      `Sec-WebSocket-Accept: ${accept}`,
      '\r\n',
    ];
    socket.write(responseHeaders.join('\r\n'));

    const conn = new WsConnection(socket, { maskOutgoing: false, request: req });
    this.clients.add(conn);

    conn.on('close', () => {
      this.clients.delete(conn);
    });

    if (head && head.length > 0) {
      conn.decoder.push(head);
    }

    this.emit('connection', conn, req);
  }

  broadcast(message, { exclude = null } = {}) {
    const serialized = typeof message === 'string' ? message : JSON.stringify(message);
    for (const client of this.clients) {
      if (client !== exclude && client.readyState === 1) {
        client.send(serialized);
      }
    }
  }

  close() {
    if (this._heartbeatTimer) {
      clearInterval(this._heartbeatTimer);
      this._heartbeatTimer = null;
    }
    for (const client of this.clients) {
      client.close(1001, 'Server shutting down');
    }
    this.clients.clear();
  }
}

/**
 * Pure Node.js RFC-6455 WebSocket Client (uses masked frames per RFC-6455 section 5.3).
 * Ideal for deterministic integration testing with zero external packages.
 *
 * @param {string} url e.g. "ws://127.0.0.1:8765/ws"
 * @returns {Promise<WsConnection>}
 */
export function connectWebSocketClient(url) {
  return new Promise((resolve, reject) => {
    const parsed = new URL(url);
    const key = crypto.randomBytes(16).toString('base64');
    const expectedAccept = computeWebSocketAccept(key);

    const req = http.request({
      hostname: parsed.hostname,
      port: parsed.port || 80,
      path: parsed.pathname + parsed.search,
      method: 'GET',
      headers: {
        Connection: 'Upgrade',
        Upgrade: 'websocket',
        'Sec-WebSocket-Version': '13',
        'Sec-WebSocket-Key': key,
      },
    });

    req.on('upgrade', (res, socket, head) => {
      const actualAccept = res.headers['sec-websocket-accept'];
      if (actualAccept !== expectedAccept) {
        socket.destroy();
        reject(
          new Error(
            `Invalid Sec-WebSocket-Accept: expected ${expectedAccept}, got ${actualAccept}`
          )
        );
        return;
      }

      const conn = new WsConnection(socket, { maskOutgoing: true });
      if (head && head.length > 0) {
        conn.decoder.push(head);
      }
      resolve(conn);
    });

    req.on('response', (res) => {
      reject(new Error(`Unexpected HTTP status ${res.statusCode} instead of 101 Upgrade`));
    });

    req.on('error', reject);
    req.end();
  });
}
