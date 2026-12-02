import 'package:flutter/foundation.dart';

class SocialBadge {
  static final ValueNotifier<int> pendingRequests = ValueNotifier<int>(0);

  static void reset() => pendingRequests.value = 0;
}
