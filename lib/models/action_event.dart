/// Direction of a controller action or system telemetry event.
enum ActionDirection {
  sent,
  received,
  system,
}

/// Timestamped entry in the bidirectional DualShock 4 action & HID packet stream.
class ActionEvent {
  final String id;
  final ActionDirection direction;
  final String title;
  final String detail;
  final DateTime timestamp;
  final String? rawHex;

  ActionEvent({
    required this.id,
    required this.direction,
    required this.title,
    required this.detail,
    DateTime? timestamp,
    this.rawHex,
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'direction': direction.name,
      'title': title,
      'detail': detail,
      'timestamp': timestamp.millisecondsSinceEpoch,
      if (rawHex != null) 'rawHex': rawHex,
    };
  }

  factory ActionEvent.fromJson(Map<String, dynamic> json) {
    final rawDir = json['direction']?.toString().toLowerCase();
    final direction = switch (rawDir) {
      'sent' => ActionDirection.sent,
      'received' => ActionDirection.received,
      _ => ActionDirection.system,
    };

    final rawTime = json['timestamp'];
    DateTime timestamp;
    if (rawTime is num) {
      timestamp = DateTime.fromMillisecondsSinceEpoch(rawTime.round());
    } else if (rawTime is String) {
      final asInt = int.tryParse(rawTime);
      timestamp = asInt != null
          ? DateTime.fromMillisecondsSinceEpoch(asInt)
          : (DateTime.tryParse(rawTime) ?? DateTime.now());
    } else {
      timestamp = DateTime.now();
    }

    final rawHexValue = json['rawHex'] ?? json['rawReportHex'];

    return ActionEvent(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      direction: direction,
      title: (json['title'] ?? json['summary'] ?? 'Controller Event').toString(),
      detail: (json['detail'] ?? json['summary'] ?? '').toString(),
      timestamp: timestamp,
      rawHex: rawHexValue?.toString(),
    );
  }
}
