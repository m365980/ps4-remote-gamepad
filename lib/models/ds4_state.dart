/// Connection transport modes for the DualShock 4 controller session.
enum ConnectionMode {
  disconnected,
  usb,
  bluetooth,
  websocket,
  simulator,
}

/// Digital button states for a Sony DualShock 4 (CUH-ZCT1 / CUH-ZCT2) gamepad.
class Ds4Buttons {
  final bool cross;
  final bool circle;
  final bool square;
  final bool triangle;
  final bool l1;
  final bool r1;
  final bool l2Btn;
  final bool r2Btn;
  final bool share;
  final bool options;
  final bool l3;
  final bool r3;
  final bool ps;
  final bool touchpadClick;
  final bool dpadUp;
  final bool dpadDown;
  final bool dpadLeft;
  final bool dpadRight;

  const Ds4Buttons({
    this.cross = false,
    this.circle = false,
    this.square = false,
    this.triangle = false,
    this.l1 = false,
    this.r1 = false,
    this.l2Btn = false,
    this.r2Btn = false,
    this.share = false,
    this.options = false,
    this.l3 = false,
    this.r3 = false,
    this.ps = false,
    this.touchpadClick = false,
    this.dpadUp = false,
    this.dpadDown = false,
    this.dpadLeft = false,
    this.dpadRight = false,
  });

  Ds4Buttons copyWith({
    bool? cross,
    bool? circle,
    bool? square,
    bool? triangle,
    bool? l1,
    bool? r1,
    bool? l2Btn,
    bool? r2Btn,
    bool? share,
    bool? options,
    bool? l3,
    bool? r3,
    bool? ps,
    bool? touchpadClick,
    bool? dpadUp,
    bool? dpadDown,
    bool? dpadLeft,
    bool? dpadRight,
  }) {
    return Ds4Buttons(
      cross: cross ?? this.cross,
      circle: circle ?? this.circle,
      square: square ?? this.square,
      triangle: triangle ?? this.triangle,
      l1: l1 ?? this.l1,
      r1: r1 ?? this.r1,
      l2Btn: l2Btn ?? this.l2Btn,
      r2Btn: r2Btn ?? this.r2Btn,
      share: share ?? this.share,
      options: options ?? this.options,
      l3: l3 ?? this.l3,
      r3: r3 ?? this.r3,
      ps: ps ?? this.ps,
      touchpadClick: touchpadClick ?? this.touchpadClick,
      dpadUp: dpadUp ?? this.dpadUp,
      dpadDown: dpadDown ?? this.dpadDown,
      dpadLeft: dpadLeft ?? this.dpadLeft,
      dpadRight: dpadRight ?? this.dpadRight,
    );
  }

  /// Returns a new [Ds4Buttons] with the named button updated to [pressed].
  Ds4Buttons withButton(String name, bool pressed) {
    switch (_normalizeName(name)) {
      case 'cross':
      case 'x':
        return copyWith(cross: pressed);
      case 'circle':
      case 'o':
        return copyWith(circle: pressed);
      case 'square':
        return copyWith(square: pressed);
      case 'triangle':
        return copyWith(triangle: pressed);
      case 'l1':
        return copyWith(l1: pressed);
      case 'r1':
        return copyWith(r1: pressed);
      case 'l2btn':
      case 'l2':
        return copyWith(l2Btn: pressed);
      case 'r2btn':
      case 'r2':
        return copyWith(r2Btn: pressed);
      case 'share':
        return copyWith(share: pressed);
      case 'options':
        return copyWith(options: pressed);
      case 'l3':
        return copyWith(l3: pressed);
      case 'r3':
        return copyWith(r3: pressed);
      case 'ps':
      case 'home':
        return copyWith(ps: pressed);
      case 'touchpadclick':
      case 'touchpad':
        return copyWith(touchpadClick: pressed);
      case 'dpadup':
      case 'up':
        return copyWith(dpadUp: pressed);
      case 'dpaddown':
      case 'down':
        return copyWith(dpadDown: pressed);
      case 'dpadleft':
      case 'left':
        return copyWith(dpadLeft: pressed);
      case 'dpadright':
      case 'right':
        return copyWith(dpadRight: pressed);
      default:
        return this;
    }
  }

  /// Checks whether the button matching [name] is currently pressed.
  bool isPressed(String name) {
    switch (_normalizeName(name)) {
      case 'cross':
      case 'x':
        return cross;
      case 'circle':
      case 'o':
        return circle;
      case 'square':
        return square;
      case 'triangle':
        return triangle;
      case 'l1':
        return l1;
      case 'r1':
        return r1;
      case 'l2btn':
      case 'l2':
        return l2Btn;
      case 'r2btn':
      case 'r2':
        return r2Btn;
      case 'share':
        return share;
      case 'options':
        return options;
      case 'l3':
        return l3;
      case 'r3':
        return r3;
      case 'ps':
      case 'home':
        return ps;
      case 'touchpadclick':
      case 'touchpad':
        return touchpadClick;
      case 'dpadup':
      case 'up':
        return dpadUp;
      case 'dpaddown':
      case 'down':
        return dpadDown;
      case 'dpadleft':
      case 'left':
        return dpadLeft;
      case 'dpadright':
      case 'right':
        return dpadRight;
      default:
        return false;
    }
  }

  static String _normalizeName(String name) {
    return name.trim().toLowerCase().replaceAll('_', '').replaceAll('-', '');
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'cross': cross,
      'circle': circle,
      'square': square,
      'triangle': triangle,
      'l1': l1,
      'r1': r1,
      'l2Btn': l2Btn,
      'r2Btn': r2Btn,
      'share': share,
      'options': options,
      'l3': l3,
      'r3': r3,
      'ps': ps,
      'touchpadClick': touchpadClick,
      'dpadUp': dpadUp,
      'dpadDown': dpadDown,
      'dpadLeft': dpadLeft,
      'dpadRight': dpadRight,
    };
  }

  factory Ds4Buttons.fromJson(Map<String, dynamic> json) {
    return Ds4Buttons(
      cross: json['cross'] == true,
      circle: json['circle'] == true,
      square: json['square'] == true,
      triangle: json['triangle'] == true,
      l1: json['l1'] == true,
      r1: json['r1'] == true,
      l2Btn: json['l2Btn'] == true || json['l2_btn'] == true,
      r2Btn: json['r2Btn'] == true || json['r2_btn'] == true,
      share: json['share'] == true,
      options: json['options'] == true,
      l3: json['l3'] == true,
      r3: json['r3'] == true,
      ps: json['ps'] == true,
      touchpadClick:
          json['touchpadClick'] == true || json['touchpad'] == true,
      dpadUp: json['dpadUp'] == true,
      dpadDown: json['dpadDown'] == true,
      dpadLeft: json['dpadLeft'] == true,
      dpadRight: json['dpadRight'] == true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is Ds4Buttons &&
        other.cross == cross &&
        other.circle == circle &&
        other.square == square &&
        other.triangle == triangle &&
        other.l1 == l1 &&
        other.r1 == r1 &&
        other.l2Btn == l2Btn &&
        other.r2Btn == r2Btn &&
        other.share == share &&
        other.options == options &&
        other.l3 == l3 &&
        other.r3 == r3 &&
        other.ps == ps &&
        other.touchpadClick == touchpadClick &&
        other.dpadUp == dpadUp &&
        other.dpadDown == dpadDown &&
        other.dpadLeft == dpadLeft &&
        other.dpadRight == dpadRight;
  }

  @override
  int get hashCode => Object.hashAll(<Object>[
        cross,
        circle,
        square,
        triangle,
        l1,
        r1,
        l2Btn,
        r2Btn,
        share,
        options,
        l3,
        r3,
        ps,
        touchpadClick,
        dpadUp,
        dpadDown,
        dpadLeft,
        dpadRight,
      ]);
}

/// Normalized analog stick (`-1.0..1.0`) and trigger (`0.0..1.0`) axes.
class Ds4Axes {
  final double leftStickX;
  final double leftStickY;
  final double rightStickX;
  final double rightStickY;
  final double l2;
  final double r2;

  const Ds4Axes({
    this.leftStickX = 0.0,
    this.leftStickY = 0.0,
    this.rightStickX = 0.0,
    this.rightStickY = 0.0,
    this.l2 = 0.0,
    this.r2 = 0.0,
  });

  Ds4Axes copyWith({
    double? leftStickX,
    double? leftStickY,
    double? rightStickX,
    double? rightStickY,
    double? l2,
    double? r2,
  }) {
    return Ds4Axes(
      leftStickX: leftStickX ?? this.leftStickX,
      leftStickY: leftStickY ?? this.leftStickY,
      rightStickX: rightStickX ?? this.rightStickX,
      rightStickY: rightStickY ?? this.rightStickY,
      l2: l2 ?? this.l2,
      r2: r2 ?? this.r2,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'leftStickX': leftStickX,
      'leftStickY': leftStickY,
      'rightStickX': rightStickX,
      'rightStickY': rightStickY,
      'l2': l2,
      'r2': r2,
    };
  }

  factory Ds4Axes.fromJson(Map<String, dynamic> json) {
    double readAxis(String primary, String fallback, double min, double max) {
      final raw = json[primary] ?? json[fallback];
      if (raw is num) {
        return raw.toDouble().clamp(min, max);
      }
      return 0.0;
    }

    return Ds4Axes(
      leftStickX: readAxis('leftStickX', 'lx', -1.0, 1.0),
      leftStickY: readAxis('leftStickY', 'ly', -1.0, 1.0),
      rightStickX: readAxis('rightStickX', 'rx', -1.0, 1.0),
      rightStickY: readAxis('rightStickY', 'ry', -1.0, 1.0),
      l2: readAxis('l2', 'leftTrigger', 0.0, 1.0),
      r2: readAxis('r2', 'rightTrigger', 0.0, 1.0),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is Ds4Axes &&
        other.leftStickX == leftStickX &&
        other.leftStickY == leftStickY &&
        other.rightStickX == rightStickX &&
        other.rightStickY == rightStickY &&
        other.l2 == l2 &&
        other.r2 == r2;
  }

  @override
  int get hashCode => Object.hash(
        leftStickX,
        leftStickY,
        rightStickX,
        rightStickY,
        l2,
        r2,
      );
}

/// Capacitive 2-point DualShock 4 touchpad coordinates (`0..1919` x `0..941`).
class Ds4Touchpad {
  static const int maxX = 1919;
  static const int maxY = 941;

  final bool touch1Active;
  final bool touch2Active;
  final int touch1X;
  final int touch1Y;
  final int touch2X;
  final int touch2Y;

  const Ds4Touchpad({
    this.touch1Active = false,
    this.touch2Active = false,
    this.touch1X = 0,
    this.touch1Y = 0,
    this.touch2X = 0,
    this.touch2Y = 0,
  });

  Ds4Touchpad copyWith({
    bool? touch1Active,
    bool? touch2Active,
    int? touch1X,
    int? touch1Y,
    int? touch2X,
    int? touch2Y,
  }) {
    return Ds4Touchpad(
      touch1Active: touch1Active ?? this.touch1Active,
      touch2Active: touch2Active ?? this.touch2Active,
      touch1X: touch1X ?? this.touch1X,
      touch1Y: touch1Y ?? this.touch1Y,
      touch2X: touch2X ?? this.touch2X,
      touch2Y: touch2Y ?? this.touch2Y,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'touch1Active': touch1Active,
      'touch2Active': touch2Active,
      'touch1X': touch1X,
      'touch1Y': touch1Y,
      'touch2X': touch2X,
      'touch2Y': touch2Y,
    };
  }

  factory Ds4Touchpad.fromJson(Map<String, dynamic> json) {
    final t1 = json['touch1'] is Map
        ? Map<String, dynamic>.from(json['touch1'] as Map)
        : null;
    final t2 = json['touch2'] is Map
        ? Map<String, dynamic>.from(json['touch2'] as Map)
        : null;

    int readCoord(Object? primary, Object? fallback, int max) {
      final raw = primary ?? fallback;
      if (raw is num) {
        return raw.round().clamp(0, max);
      }
      return 0;
    }

    return Ds4Touchpad(
      touch1Active: json['touch1Active'] == true || (t1?['active'] == true),
      touch2Active: json['touch2Active'] == true || (t2?['active'] == true),
      touch1X: readCoord(json['touch1X'], t1?['x'], maxX),
      touch1Y: readCoord(json['touch1Y'], t1?['y'], maxY),
      touch2X: readCoord(json['touch2X'], t2?['x'], maxX),
      touch2Y: readCoord(json['touch2Y'], t2?['y'], maxY),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is Ds4Touchpad &&
        other.touch1Active == touch1Active &&
        other.touch2Active == touch2Active &&
        other.touch1X == touch1X &&
        other.touch1Y == touch1Y &&
        other.touch2X == touch2X &&
        other.touch2Y == touch2Y;
  }

  @override
  int get hashCode => Object.hash(
        touch1Active,
        touch2Active,
        touch1X,
        touch1Y,
        touch2X,
        touch2Y,
      );
}

/// 6-axis DualShock 4 inertial measurement unit (gyroscope + accelerometer).
class Ds4Imu {
  final double gyroX;
  final double gyroY;
  final double gyroZ;
  final double accelX;
  final double accelY;
  final double accelZ;

  const Ds4Imu({
    this.gyroX = 0.0,
    this.gyroY = 0.0,
    this.gyroZ = 0.0,
    this.accelX = 0.0,
    this.accelY = 0.0,
    this.accelZ = 1.0,
  });

  Ds4Imu copyWith({
    double? gyroX,
    double? gyroY,
    double? gyroZ,
    double? accelX,
    double? accelY,
    double? accelZ,
  }) {
    return Ds4Imu(
      gyroX: gyroX ?? this.gyroX,
      gyroY: gyroY ?? this.gyroY,
      gyroZ: gyroZ ?? this.gyroZ,
      accelX: accelX ?? this.accelX,
      accelY: accelY ?? this.accelY,
      accelZ: accelZ ?? this.accelZ,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'gyroX': gyroX,
      'gyroY': gyroY,
      'gyroZ': gyroZ,
      'accelX': accelX,
      'accelY': accelY,
      'accelZ': accelZ,
    };
  }

  factory Ds4Imu.fromJson(Map<String, dynamic> json) {
    double readVal(String key, double fallback) {
      final raw = json[key];
      if (raw is num) {
        return raw.toDouble();
      }
      return fallback;
    }

    return Ds4Imu(
      gyroX: readVal('gyroX', 0.0),
      gyroY: readVal('gyroY', 0.0),
      gyroZ: readVal('gyroZ', 0.0),
      accelX: readVal('accelX', 0.0),
      accelY: readVal('accelY', 0.0),
      accelZ: readVal('accelZ', 1.0),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is Ds4Imu &&
        other.gyroX == gyroX &&
        other.gyroY == gyroY &&
        other.gyroZ == gyroZ &&
        other.accelX == accelX &&
        other.accelY == accelY &&
        other.accelZ == accelZ;
  }

  @override
  int get hashCode =>
      Object.hash(gyroX, gyroY, gyroZ, accelX, accelY, accelZ);
}

/// Complete DualShock 4 controller telemetry snapshot.
class Ds4State {
  final bool connected;
  final ConnectionMode connectionMode;
  final String source;
  final int battery;
  final DateTime timestamp;
  final Ds4Buttons buttons;
  final Ds4Axes axes;
  final Ds4Touchpad touchpad;
  final Ds4Imu imu;

  Ds4State({
    this.connected = false,
    this.connectionMode = ConnectionMode.disconnected,
    this.source = 'disconnected',
    this.battery = 100,
    DateTime? timestamp,
    this.buttons = const Ds4Buttons(),
    this.axes = const Ds4Axes(),
    this.touchpad = const Ds4Touchpad(),
    this.imu = const Ds4Imu(),
  }) : timestamp = timestamp ?? DateTime.now();

  factory Ds4State.initial() {
    return Ds4State(
      connected: false,
      connectionMode: ConnectionMode.disconnected,
      source: 'disconnected',
      battery: 100,
      timestamp: DateTime.now(),
      buttons: const Ds4Buttons(),
      axes: const Ds4Axes(),
      touchpad: const Ds4Touchpad(),
      imu: const Ds4Imu(),
    );
  }

  Ds4State copyWith({
    bool? connected,
    ConnectionMode? connectionMode,
    String? source,
    int? battery,
    DateTime? timestamp,
    Ds4Buttons? buttons,
    Ds4Axes? axes,
    Ds4Touchpad? touchpad,
    Ds4Imu? imu,
  }) {
    return Ds4State(
      connected: connected ?? this.connected,
      connectionMode: connectionMode ?? this.connectionMode,
      source: source ?? this.source,
      battery: battery ?? this.battery,
      timestamp: timestamp ?? this.timestamp,
      buttons: buttons ?? this.buttons,
      axes: axes ?? this.axes,
      touchpad: touchpad ?? this.touchpad,
      imu: imu ?? this.imu,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'connected': connected,
      'connectionMode': connectionMode.name,
      'source': source,
      'battery': battery,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'buttons': buttons.toJson(),
      'axes': axes.toJson(),
      'touchpad': touchpad.toJson(),
      'imu': imu.toJson(),
    };
  }

  factory Ds4State.fromJson(Map<String, dynamic> json) {
    final isConnected = json['connected'] == true;
    final mode = _parseConnectionMode(
      json['connectionMode']?.toString(),
      connected: isConnected,
    );
    final rawBattery = json['battery'];
    final battery =
        rawBattery is num ? rawBattery.round().clamp(0, 100) : 100;

    return Ds4State(
      connected: isConnected,
      connectionMode: mode,
      source: (json['source'] ?? 'bridge').toString(),
      battery: battery,
      timestamp: _parseTimestamp(json['timestamp']),
      buttons: json['buttons'] is Map
          ? Ds4Buttons.fromJson(
              Map<String, dynamic>.from(json['buttons'] as Map),
            )
          : const Ds4Buttons(),
      axes: json['axes'] is Map
          ? Ds4Axes.fromJson(Map<String, dynamic>.from(json['axes'] as Map))
          : const Ds4Axes(),
      touchpad: json['touchpad'] is Map
          ? Ds4Touchpad.fromJson(
              Map<String, dynamic>.from(json['touchpad'] as Map),
            )
          : const Ds4Touchpad(),
      imu: json['imu'] is Map
          ? Ds4Imu.fromJson(Map<String, dynamic>.from(json['imu'] as Map))
          : const Ds4Imu(),
    );
  }

  static ConnectionMode _parseConnectionMode(
    String? raw, {
    required bool connected,
  }) {
    switch (raw?.trim().toLowerCase()) {
      case 'usb':
      case 'webhid':
        return ConnectionMode.usb;
      case 'bluetooth':
      case 'bt':
        return ConnectionMode.bluetooth;
      case 'websocket':
      case 'ws':
      case 'gamepad_api':
      case 'gamepad':
        return ConnectionMode.websocket;
      case 'simulator':
      case 'sim':
        return ConnectionMode.simulator;
      case 'disconnected':
        return ConnectionMode.disconnected;
      default:
        return connected
            ? ConnectionMode.websocket
            : ConnectionMode.disconnected;
    }
  }

  static DateTime _parseTimestamp(Object? raw) {
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw);
    }
    if (raw is num) {
      return DateTime.fromMillisecondsSinceEpoch(raw.round());
    }
    if (raw is String) {
      final asInt = int.tryParse(raw);
      if (asInt != null) {
        return DateTime.fromMillisecondsSinceEpoch(asInt);
      }
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) {
        return parsed;
      }
    }
    return DateTime.now();
  }
}
