enum BroadcastMode { friends }

String broadcastModeToString(BroadcastMode mode) {
  switch (mode) {
    case BroadcastMode.friends:
      return "FRIENDS";
  }
}
