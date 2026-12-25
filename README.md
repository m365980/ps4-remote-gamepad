# PS4 Remote Gamepad

Mobile companion app for controlling a PlayStation 4 from a smartphone using a virtual DualShock 4 interface.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)](https://dart.dev)

## Overview

**PS4 Remote Gamepad** turns an Android or iOS smartphone into a wireless controller for a PlayStation 4 console over a local network. Built with Flutter and Dart, the project focuses on responsive touch controls, haptic feedback, and a clean DualShock 4 control layout.

> **Status:** Initial repository setup. Application source code initialization is the next step (see [Getting Started](#getting-started)).

## Planned Features

- **Virtual DualShock 4 Layout** — On-screen D-pad, action buttons, dual analog sticks, shoulder/trigger buttons (`L1`/`L2`, `R1`/`R2`), `SHARE`, `OPTIONS`, and `PS` button.
- **Touchpad & Motion Input** — Multi-touch gesture area and device gyroscope integration.
- **Low-Latency Local Connection** — Discovery and pairing with a PlayStation 4 console on the same Wi-Fi network.
- **Haptic Feedback & Customization** — Configurable vibration response and adjustable control layout sizing.

## Tech Stack

- **Framework:** [Flutter](https://flutter.dev/)
- **Language:** [Dart](https://dart.dev/)
- **Target Platforms:** Android & iOS
- **License:** [MIT](LICENSE)

## Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) installed and available on your `PATH`
- Android Studio / Xcode configured for mobile device deployment

### Clone & Initialize

Clone the repository and bootstrap the Flutter project scaffold inside this directory:

```bash
git clone https://github.com/m365980/ps4-remote-gamepad.git
cd ps4-remote-gamepad
flutter create . --project-name ps4_remote_gamepad
flutter pub get
flutter run
```

## License

Distributed under the [MIT License](LICENSE).

## Author

- **m365980** — [@m365980](https://github.com/m365980)
