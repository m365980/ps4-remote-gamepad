import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ps4_remote_gamepad/models/ds4_feedback.dart';
import 'package:ps4_remote_gamepad/screens/home_screen.dart';
import 'package:ps4_remote_gamepad/services/controller_connection_service.dart';
import 'package:ps4_remote_gamepad/theme/ps4_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Ps4Colors.obsidian,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const Ps4RemoteGamepadApp());
}

/// Root application widget for PS4 DualShock 4 Remote Gamepad & Telemetry Studio.
class Ps4RemoteGamepadApp extends StatefulWidget {
  const Ps4RemoteGamepadApp({
    super.key,
    this.service,
    this.autoStartSimulator = true,
  });

  final ControllerConnectionService? service;
  final bool autoStartSimulator;

  @override
  State<Ps4RemoteGamepadApp> createState() => _Ps4RemoteGamepadAppState();
}

class _Ps4RemoteGamepadAppState extends State<Ps4RemoteGamepadApp> {
  late ControllerConnectionService _service;
  late bool _ownsService;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ?? ControllerConnectionService();
    if (_ownsService && widget.autoStartSimulator) {
      _service.startSimulatorMode();
    }
  }

  @override
  void didUpdateWidget(covariant Ps4RemoteGamepadApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service) {
      if (_ownsService) {
        _service.dispose();
      }
      _ownsService = widget.service == null;
      _service = widget.service ?? ControllerConnectionService();
      if (_ownsService && widget.autoStartSimulator) {
        _service.startSimulatorMode();
      }
    }
  }

  @override
  void dispose() {
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final Ds4Feedback fb = _service.feedback;
        final Color dynamicAccent = Ps4Colors.effectiveGlow(
          fb.lightbarR,
          fb.lightbarG,
          fb.lightbarB,
        );
        return MaterialApp(
          title: 'PS4 Remote Gamepad',
          debugShowCheckedModeBanner: false,
          theme: Ps4Theme.dark(accent: dynamicAccent),
          home: HomeScreen(service: _service),
        );
      },
    );
  }
}
