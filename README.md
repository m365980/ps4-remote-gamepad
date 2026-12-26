# PS4 Remote Gamepad

Bidirectional PlayStation 4 DualShock 4 virtual mobile gamepad, binary HID protocol codec, and zero-dependency WebSocket & WebHID companion studio built with Flutter and Node.js.

[![CI](https://github.com/m365980/ps4-remote-gamepad/actions/workflows/ci.yml/badge.svg)](https://github.com/m365980/ps4-remote-gamepad/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.2%2B-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Node.js Bridge](https://img.shields.io/badge/Node.js-18%2B%20Zero--Dep-339933?logo=nodedotjs&logoColor=white)](bridge/)

## Overview

**PS4 Remote Gamepad** combines a cross-platform **Flutter Mobile & Desktop App** with a zero-dependency **Node.js Companion Bridge & Browser Studio** to both **send** and **receive** Sony PlayStation 4 DualShock 4 (`CUH-ZCT1` / `CUH-ZCT2`) controller actions in real time.

Whether you are using an Android/iOS phone as a low-latency multi-touch DualShock 4 gamepad over Wi-Fi, inspecting raw 64-byte USB and 78-byte Bluetooth HID packets, driving RGB lightbar & dual-motor rumble output reports on physical DualShock 4 hardware, or running offline in the built-in simulator, every component speaks the same normalized state and binary HID specification.

## Architecture

```mermaid
flowchart LR
  subgraph Hardware["Physical PS4 DualShock 4 (VID 0x054c)"]
    DS4["USB (0x01 / 0x05) & Bluetooth (0x11 + CRC-32)"]
  end

  subgraph Companion["Companion Bridge & Web Studio (bridge/)"]
    Studio["Browser Studio (http://127.0.0.1:8765)\nWebHID API + W3C Gamepad API"]
    Server["Node.js HTTP + RFC-6455 WS Bridge\n(ws://127.0.0.1:8765/ws + REST API)"]
    NodeCodec["DS4 Binary HID Codec\n(bridge/src/ds4_hid.mjs)"]
  end

  subgraph Mobile["Flutter Mobile & Desktop App (lib/)"]
    UI["Interactive Multi-Touch DualShock 4 UI\nRGB/Rumble Console & Packet Stream"]
    Service["ControllerConnectionService\nWebSocket Client + Local Simulator"]
    DartCodec["Ds4HidParser & WsProtocol\n(lib/protocol/)"]
  end

  DS4 <-->|"WebHID / Gamepad API"| Studio
  DS4 <-->|"Optional node-hid"| Server
  Studio <-->|"Bidirectional JSON /ws"| Server
  Server <--> NodeCodec
  Server <-->|"controller_state / send_action /\nfeedback_command / action_ack"| Service
  Service <--> DartCodec
  Service <--> UI
```

### How Sending & Receiving Works

1. **Sending Virtual Controller Actions & Output Feedback**
   - Touching controls on the Flutter DualShock 4 pad (or Browser Studio SVG pad) dispatches `send_action` frames (`button_press`, `axis_move`, `touchpad`, `macro`, `state_update`) and synthesizes spec-accurate **64-byte USB (`0x01`)** input reports.
   - Adjusting RGB Lightbar colors, flash duty cycles, or Weak/Strong rumble sliders dispatches `feedback_command` frames and encodes real **32-byte USB (`0x05`)** and **78-byte Bluetooth (`0x11` with `[0xA2, ...]` IEEE 802.3 CRC-32)** DualShock 4 output reports—forwarded directly to physical controllers via WebHID (`0x054c`), W3C Gamepad `dual-rumble`, or `node-hid`.
2. **Receiving Physical DualShock 4 Telemetry**
   - Incoming raw USB (`0x01`) or Bluetooth (`0x11`) HID input reports from a physical DualShock 4 (or injected hex packets) are decoded into normalized `controller_state` frames and streamed over WebSocket (`ws://<host>:8765/ws`).
   - Both the Flutter app and Browser Studio render live stick deflections, proportional trigger bars, `1920×942` multi-touch coordinates, IMU gyroscope/accelerometer readings, battery level, and timestamped hex packets in real time.

## Features

- **Physical DualShock 4 USB & Bluetooth HID Codec** — Full binary decoder and encoder in both Dart (`lib/protocol/ds4_hid_parser.dart`) and JavaScript (`bridge/src/ds4_hid.mjs`) supporting 64-byte USB (`0x01`) and 78-byte Bluetooth (`0x11`) input reports: left/right analog sticks (`-1.0..1.0`), 8-way D-pad hat switch, 14 digital buttons (`Cross`, `Circle`, `Square`, `Triangle`, `L1`, `R1`, `L2`, `R2`, `Share`, `Options`, `L3`, `R3`, `PS`, `Touchpad Click`), analog `L2`/`R2` triggers (`0.0..1.0`), 2-point 12-bit packed touchpad coordinates (`1920×942`), 16-bit signed little-endian gyroscope & accelerometer IMU, and battery percentage.
- **Interactive Virtual DualShock 4 Multi-Touch Gamepad** — Authentic PlayStation dark obsidian (`#0A0E1A`) studio interface with dynamic glowing RGB lightbar header, 2D spring-back analog thumbsticks with `L3`/`R3` clicks, 8-way slide D-pad, custom vector PlayStation symbol buttons (`△ ○ × □`), proportional `L2`/`R2` triggers & `L1`/`R1` bumpers, scaled `1920×942` multi-point touchpad surface with CUH-ZCT2 lightbar slit, haptic touch feedback, and live incoming telemetry reflection.
- **Lightbar RGB & Dual-Motor Rumble Output Reports** — Encodes 32-byte USB (`0x05`) and 78-byte Bluetooth (`0x11` with IEEE 802.3 CRC-32 over `[0xA2, ...payload]`) hardware output reports with RGB color presets, custom channel sliders (`0..255`), Weak/Strong rumble motor controls, and Flash On/Off blink intervals.
- **Built-In Action Macros** — One-tap multi-frame sequences across both the Flutter app and Node.js bridge:
  - `hadouken` (`↓` → `↘` → `→ + □` → neutral release)
  - `ps_home_tap` (timed `PS` home button press & release)
  - `rumble_pulse` (dual-motor high/low frequency vibration burst)
  - `rainbow_lightbar` (smooth multi-color DualShock 4 lightbar transition)
- **Live Bidirectional Packet Inspector** — Real-time filterable event log (`All` / `Sent` / `Received`) with copyable raw HID hex payloads and a built-in 64-byte USB DualShock 4 packet simulator/injector.
- **Zero-Dependency Node.js Bridge & Offline Browser Studio** — Built exclusively on Node.js standard library modules (`node:http`, `node:crypto`, `node:fs`) with an RFC-6455 WebSocket server (`/ws`), REST endpoints (`GET /api/status`, `POST /api/send-action`, `POST /api/feedback`), offline SVG DualShock 4 Browser Studio (`bridge/public/`) with W3C Gamepad API & WebHID (`0x054c`) hardware integration, and optional dynamic `node-hid` discovery (`PID 0x05c4` DS4 v1, `0x09cc` DS4 v2, `0x0ba0` Sony USB Wireless Adapter).

## Tech Stack

| Layer | Technology |
| :--- | :--- |
| **Mobile & Desktop App** | [Flutter](https://flutter.dev/) (Material 3, Custom Painters, Multi-Touch Gestures, Haptics) |
| **Core & Binary Codec** | [Dart](https://dart.dev/) (`>=3.2.0 <4.0.0`), [`web_socket_channel`](https://pub.dev/packages/web_socket_channel) |
| **Companion Bridge Server** | [Node.js](https://nodejs.org/) (`>=18.0.0`, 100% built-in `node:http`, `node:crypto`, `node:fs`, `node:test`) |
| **Browser Companion Studio** | Vanilla ES Modules, Interactive SVG, WebHID API, W3C Gamepad API, WebSocket |
| **Mobile Permissions** | Android (`BLUETOOTH_CONNECT`, `BLUETOOTH_SCAN`, `INTERNET`) & iOS (`NSBluetoothAlwaysUsageDescription`, `NSLocalNetworkUsageDescription`) |
| **Continuous Integration** | GitHub Actions (`flutter analyze`, `flutter test`, `node --test`) |

## Getting Started

Clone the repository first:

```bash
git clone https://github.com/m365980/ps4-remote-gamepad.git
cd ps4-remote-gamepad
```

### 1. Run the DualShock 4 Companion Bridge & Web Studio

The companion bridge requires **Node.js 18+** and **zero `npm install` steps**:

```bash
# Run the automated HID codec & WebSocket relay test suite
node --test bridge/test/bridge.test.mjs

# Start the HTTP Studio & WebSocket Bridge (default: 127.0.0.1:8765)
node bridge/src/server.mjs
```

- Open **`http://127.0.0.1:8765`** in Chrome, Edge, or any modern browser to launch the **DualShock 4 Web Companion Studio** (use a Chromium-based browser for direct USB/Bluetooth hardware output reports via **WebHID**).
- To accept connections from a smartphone running the Flutter app on the same Wi-Fi LAN, bind to all interfaces:
  ```bash
  HOST=0.0.0.0 PORT=8765 node bridge/src/server.mjs
  ```
- *(Optional)* If you want the Node.js server itself to capture a physical USB/Bluetooth DualShock 4 directly at the OS level without opening a browser tab, install the optional `node-hid` driver inside `bridge/`:
  ```bash
  cd bridge && npm install node-hid
  ```

### 2. Run the Flutter Mobile / Desktop App

Ensure the [Flutter SDK](https://docs.flutter.dev/get-started/install) (`3.16+` / Dart `3.2+`) is installed and available on your `PATH`:

```bash
# Generate platform runner scaffolding if not already generated in your checkout
flutter create . --project-name ps4_remote_gamepad

# Install dependencies, run static analysis & unit tests, and launch the app
flutter pub get
flutter analyze
flutter test
flutter run
```

Inside the app, tap the **Connection** pill in the top lightbar header to choose a transport:
- **Local DS4 Simulator Mode** — Enabled on startup for instant offline multi-touch gamepad, RGB lightbar, macro, and raw HID injection testing.
- **WebSocket Bridge** — Connect to `ws://127.0.0.1:8765/ws` (desktop / iOS Simulator), `ws://10.0.2.2:8765/ws` (Android Emulator), or `ws://<YOUR-COMPUTER-LAN-IP>:8765/ws` (physical Android or iOS device on the same Wi-Fi network).

## Bridge Wire Protocol Reference

- **WebSocket Endpoint:** `ws://<host>:8765/ws`
  - `controller_state` — Full normalized DualShock 4 state (`buttons`, `axes`, `touchpad`, `imu`, `battery`, `connectionMode`, `source`).
  - `send_action` — Outgoing virtual gamepad input (`button_press`, `axis_move`, `touchpad`, `macro`, `state_update`).
  - `feedback_command` — Rumble (`rumbleWeak`, `rumbleStrong`) and lightbar (`lightbar: { r, g, b }`, `flashOn`, `flashOff`) output command.
  - `inject_hid_report` — Raw 64-byte USB (`0x01`) or 78-byte Bluetooth (`0x11`) hex report decoded and broadcast to all peers.
  - `action_ack` & `connection_info` — Real-time acknowledgement frames including encoded DualShock 4 HID report hex payloads.
- **REST Endpoints:** `GET /api/status`, `POST /api/send-action`, `POST /api/feedback`.

## Project Structure

```text
ps4-remote-gamepad/
├── .github/
│   └── workflows/
│       └── ci.yml                                   # GitHub Actions CI (Flutter analyze/test + Node bridge tests)
├── android/
│   └── app/src/main/
│       └── AndroidManifest.xml                      # Android Bluetooth/BLE HID & LAN permissions
├── ios/
│   └── Runner/
│       └── Info.plist                               # iOS Bluetooth & Local Network usage descriptions
├── bridge/
│   ├── package.json                                 # Zero-dependency Node ESM package metadata
│   ├── public/
│   │   ├── index.html                               # DualShock 4 Web Companion & Simulator Studio markup
│   │   ├── styles.css                               # Dark PlayStation studio styling
│   │   └── app.js                                   # Interactive SVG controller, WebHID, Gamepad API & WS client
│   ├── src/
│   │   ├── ds4_hid.mjs                              # 64B USB & 78B BT DualShock 4 binary HID codec + CRC-32
│   │   ├── ws_server.mjs                            # Zero-dependency RFC-6455 WebSocket server & client codec
│   │   └── server.mjs                               # HTTP static studio, REST API, /ws relay & optional node-hid
│   └── test/
│       └── bridge.test.mjs                          # Automated node:test suite for HID codec & live WS relay
├── lib/
│   ├── main.dart                                    # Ps4RemoteGamepadApp entrypoint & dynamic lightbar theme
│   ├── models/
│   │   ├── action_event.dart                        # Timestamped sent/received/system packet log model
│   │   ├── ds4_feedback.dart                        # Rumble motors, lightbar RGB & flash duty cycle model
│   │   └── ds4_state.dart                           # Normalized buttons, axes, 1920x942 touchpad & IMU state
│   ├── protocol/
│   │   ├── ds4_hid_parser.dart                      # Dart DualShock 4 USB (0x01/0x05) & BT (0x11 + CRC-32) codec
│   │   └── ws_protocol.dart                         # Shared JSON WebSocket frame encoder/decoder
│   ├── screens/
│   │   └── home_screen.dart                         # Responsive split-studio & mobile navigation HUD
│   ├── services/
│   │   └── controller_connection_service.dart       # ChangeNotifier WS client, simulator, macros & HID injector
│   ├── theme/
│   │   └── ps4_theme.dart                           # PlayStation obsidian palette & Material 3 theme builder
│   └── widgets/
│       ├── action_stream_panel.dart                 # Filterable live packet inspector with copyable raw hex
│       ├── analog_stick.dart                        # 2D spring-back thumbstick with live telemetry deflection
│       ├── connection_dialog.dart                   # WebSocket endpoint presets & Local Simulator modal
│       ├── dpad_widget.dart                         # 8-way multi-direction DualShock 4 D-pad
│       ├── dualshock_pad.dart                       # Composite interactive DualShock 4 controller assembly
│       ├── face_buttons_widget.dart                 # Custom vector Triangle, Circle, Cross & Square buttons
│       ├── lightbar_rumble_panel.dart               # RGB presets/sliders, rumble actuators, macros & HID injector
│       ├── shoulder_triggers_bar.dart               # L1/R1 bumpers & proportional L2/R2 analog trigger bars
│       └── touchpad_surface.dart                    # Interactive 1920x942 multi-point touchpad & v2 lightbar slit
├── test/
│   ├── ds4_hid_parser_test.dart                     # Unit tests for USB/BT HID input/output reports & CRC-32
│   └── ws_protocol_test.dart                        # Unit tests for WebSocket protocol & connection service
├── .gitignore
├── LICENSE
├── README.md
├── analysis_options.yaml
└── pubspec.yaml
```

## License

Distributed under the [MIT License](LICENSE).

## Author

- **m365980** — [@m365980](https://github.com/m365980)
