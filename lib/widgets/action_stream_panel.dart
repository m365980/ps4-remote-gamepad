import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/models/action_event.dart';
import 'package:ps4_remote_gamepad/services/controller_connection_service.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

enum _StreamFilter { all, sent, received }

/// Live bidirectional action & raw DualShock 4 HID hex packet inspector.
class ActionStreamPanel extends StatefulWidget {
  const ActionStreamPanel({
    super.key,
    required this.service,
  });

  final ControllerConnectionService service;

  @override
  State<ActionStreamPanel> createState() => _ActionStreamPanelState();
}

class _ActionStreamPanelState extends State<ActionStreamPanel> {
  _StreamFilter _filter = _StreamFilter.all;
  bool _showRawHex = true;

  List<ActionEvent> _filteredEvents(List<ActionEvent> allEvents) {
    switch (_filter) {
      case _StreamFilter.all:
        return allEvents;
      case _StreamFilter.sent:
        return allEvents
            .where((e) => e.direction == ActionDirection.sent)
            .toList();
      case _StreamFilter.received:
        return allEvents
            .where((e) => e.direction == ActionDirection.received)
            .toList();
    }
  }

  String _formatTime(DateTime dt) {
    final String h = dt.hour.toString().padLeft(2, '0');
    final String m = dt.minute.toString().padLeft(2, '0');
    final String s = dt.second.toString().padLeft(2, '0');
    final String ms = dt.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }

  (String, Color, IconData) _directionStyle(ActionDirection direction) {
    switch (direction) {
      case ActionDirection.sent:
        return ('SENT', Ps4Colors.sentAccent, Icons.north_east_rounded);
      case ActionDirection.received:
        return ('RECV', Ps4Colors.receivedAccent, Icons.south_west_rounded);
      case ActionDirection.system:
        return ('SYS', Ps4Colors.systemAccent, Icons.dns_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<ActionEvent> allEvents = widget.service.actionLog;
    final List<ActionEvent> events = _filteredEvents(allEvents);
    final int sentCount =
        allEvents.where((e) => e.direction == ActionDirection.sent).length;
    final int recvCount =
        allEvents.where((e) => e.direction == ActionDirection.received).length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ps4Colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Ps4Colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Clear button
          Row(
            children: [
              const Icon(
                Icons.swap_vert_circle_rounded,
                size: 18,
                color: Ps4Colors.crossBlue,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'BIDIRECTIONAL ACTION STREAM',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Ps4Colors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                tooltip: _showRawHex ? 'Hide raw HID hex' : 'Show raw HID hex',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _showRawHex = !_showRawHex),
                icon: Icon(
                  Icons.memory_rounded,
                  size: 18,
                  color: _showRawHex
                      ? Ps4Colors.triangleGreen
                      : Ps4Colors.textMuted,
                ),
              ),
              TextButton.icon(
                onPressed: allEvents.isEmpty
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        widget.service.clearActionLog();
                      },
                icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                label: const Text(
                  'Clear',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Filter chips: All / Sent / Received
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _FilterChipPill(
                label: 'All (${allEvents.length})',
                selected: _filter == _StreamFilter.all,
                accentColor: Ps4Colors.psBlueBright,
                onTap: () => setState(() => _filter = _StreamFilter.all),
              ),
              _FilterChipPill(
                label: 'Sent ($sentCount)',
                selected: _filter == _StreamFilter.sent,
                accentColor: Ps4Colors.sentAccent,
                onTap: () => setState(() => _filter = _StreamFilter.sent),
              ),
              _FilterChipPill(
                label: 'Received ($recvCount)',
                selected: _filter == _StreamFilter.received,
                accentColor: Ps4Colors.receivedAccent,
                onTap: () => setState(() => _filter = _StreamFilter.received),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Event feed
          Expanded(
            child: events.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.radar_rounded,
                          size: 36,
                          color: Ps4Colors.textMuted.withAlpha(140),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'No controller packets captured in this view yet.\n'
                          'Press any DualShock 4 control or simulate an incoming HID packet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: Ps4Colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: events.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final ActionEvent event = events[index];
                      final (String tag, Color color, IconData icon) =
                          _directionStyle(event.direction);
                      final String? hex = event.rawHex;

                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D1322),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: color.withAlpha(75),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withAlpha(42),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: color.withAlpha(140),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(icon, size: 10, color: color),
                                      const SizedBox(width: 3),
                                      Text(
                                        tag,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: color,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    event.title,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Ps4Colors.textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  _formatTime(event.timestamp),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                    color: Ps4Colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                            if (event.detail.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                event.detail,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Ps4Colors.textSecondary,
                                ),
                              ),
                            ],
                            if (_showRawHex &&
                                hex != null &&
                                hex.trim().isNotEmpty) ...[
                              const SizedBox(height: 6),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  Clipboard.setData(ClipboardData(text: hex));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Copied raw DS4 HID hex payload to clipboard',
                                      ),
                                      duration: Duration(seconds: 1),
                                    ),
                                  );
                                },
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF080B14),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Ps4Colors.cardBorder,
                                    ),
                                  ),
                                  child: Text(
                                    hex,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontFamily: 'monospace',
                                      color: color.withAlpha(220),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? accentColor.withAlpha(55)
              : Ps4Colors.surfaceControl,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? accentColor : Ps4Colors.cardBorder,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : Ps4Colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
