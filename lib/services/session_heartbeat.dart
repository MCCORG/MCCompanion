import 'dart:async';

import 'auth_service.dart';
import 'user_service.dart';

class SessionHeartbeat {
  static const Duration _interval = Duration(seconds: 60);
  static Timer? _timer;

  static void start() {
    _timer?.cancel();
    if (AuthService.currentUser == null) return;
    _timer = Timer.periodic(_interval, (_) {
      if (AuthService.currentUser == null) return;
      unawaited(UserService.sessionHeartbeat());
    });
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
