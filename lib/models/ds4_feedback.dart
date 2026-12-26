/// DualShock 4 output feedback configuration (dual rumble motors + RGB lightbar).
class Ds4Feedback {
  final int rumbleWeak;
  final int rumbleStrong;
  final int lightbarR;
  final int lightbarG;
  final int lightbarB;
  final int flashOn;
  final int flashOff;

  const Ds4Feedback({
    this.rumbleWeak = 0,
    this.rumbleStrong = 0,
    this.lightbarR = 0,
    this.lightbarG = 82,
    this.lightbarB = 204,
    this.flashOn = 0,
    this.flashOff = 0,
  });

  Ds4Feedback copyWith({
    int? rumbleWeak,
    int? rumbleStrong,
    int? lightbarR,
    int? lightbarG,
    int? lightbarB,
    int? flashOn,
    int? flashOff,
  }) {
    return Ds4Feedback(
      rumbleWeak: (rumbleWeak ?? this.rumbleWeak).clamp(0, 255),
      rumbleStrong: (rumbleStrong ?? this.rumbleStrong).clamp(0, 255),
      lightbarR: (lightbarR ?? this.lightbarR).clamp(0, 255),
      lightbarG: (lightbarG ?? this.lightbarG).clamp(0, 255),
      lightbarB: (lightbarB ?? this.lightbarB).clamp(0, 255),
      flashOn: (flashOn ?? this.flashOn).clamp(0, 255),
      flashOff: (flashOff ?? this.flashOff).clamp(0, 255),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'rumbleWeak': rumbleWeak.clamp(0, 255),
      'rumbleStrong': rumbleStrong.clamp(0, 255),
      'lightbarR': lightbarR.clamp(0, 255),
      'lightbarG': lightbarG.clamp(0, 255),
      'lightbarB': lightbarB.clamp(0, 255),
      'lightbar': <String, int>{
        'r': lightbarR.clamp(0, 255),
        'g': lightbarG.clamp(0, 255),
        'b': lightbarB.clamp(0, 255),
      },
      'flashOn': flashOn.clamp(0, 255),
      'flashOff': flashOff.clamp(0, 255),
    };
  }

  factory Ds4Feedback.fromJson(Map<String, dynamic> json) {
    final lightbar = json['lightbar'] is Map
        ? Map<String, dynamic>.from(json['lightbar'] as Map)
        : null;

    int readByte(Object? primary, Object? secondary, int fallback) {
      final raw = primary ?? secondary;
      if (raw is num) {
        return raw.round().clamp(0, 255);
      }
      return fallback;
    }

    return Ds4Feedback(
      rumbleWeak: readByte(json['rumbleWeak'], null, 0),
      rumbleStrong: readByte(json['rumbleStrong'], null, 0),
      lightbarR: readByte(json['lightbarR'], lightbar?['r'], 0),
      lightbarG: readByte(json['lightbarG'], lightbar?['g'], 82),
      lightbarB: readByte(json['lightbarB'], lightbar?['b'], 204),
      flashOn: readByte(json['flashOn'], null, 0),
      flashOff: readByte(json['flashOff'], null, 0),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is Ds4Feedback &&
        other.rumbleWeak == rumbleWeak &&
        other.rumbleStrong == rumbleStrong &&
        other.lightbarR == lightbarR &&
        other.lightbarG == lightbarG &&
        other.lightbarB == lightbarB &&
        other.flashOn == flashOn &&
        other.flashOff == flashOff;
  }

  @override
  int get hashCode => Object.hash(
        rumbleWeak,
        rumbleStrong,
        lightbarR,
        lightbarG,
        lightbarB,
        flashOn,
        flashOff,
      );
}
