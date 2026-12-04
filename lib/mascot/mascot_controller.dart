import 'dart:async';

import 'package:Telehealth/mascot/mascot_state.dart';
import 'package:flutter/foundation.dart';

class MascotController extends ChangeNotifier {
  MascotController({MascotState initialState = MascotState.idle})
    : _state = initialState;

  MascotState _state;
  Timer? _settleTimer;

  MascotState get state => _state;

  void setState(MascotState state, {Duration? settleAfter}) {
    _settleTimer?.cancel();
    _settleTimer = settleAfter == null ? null : Timer(settleAfter, idle);
    if (_state == state) return;
    _state = state;
    notifyListeners();
  }

  void idle() => setState(MascotState.idle);
  void greet() =>
      setState(MascotState.greeting, settleAfter: const Duration(seconds: 2));
  void listen() => setState(MascotState.listening);
  void think() => setState(MascotState.thinking);
  void speak() => setState(
    MascotState.speaking,
    settleAfter: const Duration(milliseconds: 800),
  );
  void empathy() => setState(MascotState.empathy);
  void success() => setState(MascotState.success);
  void error() => setState(MascotState.error);

  @override
  void dispose() {
    _settleTimer?.cancel();
    super.dispose();
  }
}
