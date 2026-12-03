import 'dart:async';
import '../models/tracked_server_model.dart';
import '../services/tracker_api_service.dart';

class ServerTrackerService {
  ServerTrackerService._();
  static final ServerTrackerService instance = ServerTrackerService._();

  static const Duration pollInterval = Duration(minutes: 5);

  final _controller = StreamController<List<TrackedServer>>.broadcast();
  final _slotsController = StreamController<TrackerSlots?>.broadcast();

  Stream<List<TrackedServer>> get serversStream => _controller.stream;
  Stream<TrackerSlots?> get slotsStream => _slotsController.stream;

  List<TrackedServer> _servers = [];
  TrackerSlots? _slots;

  List<TrackedServer> get servers => List.unmodifiable(_servers);
  TrackerSlots? get slots => _slots;
  String? get userId => _userId;

  Timer? _timer;
  bool _running = false;
  bool _foreground = true;
  String? _userId;
  int _generation = 0;
  int? _loadingGeneration;

  Future<void> start({required String userId}) async {
    if (_running && _userId == userId) return;

    _timer?.cancel();
    _timer = null;
    _running = true;
    _userId = userId;
    final generation = ++_generation;
    _loading = null;
    _loadingGeneration = null;
    _servers = [];
    _slots = null;
    _publish();

    await _load();
    if (!_running || generation != _generation) return;
    _timer = Timer.periodic(pollInterval, (_) {
      if (_foreground) _load();
    });
  }

  void setForeground(bool foreground) {
    final wasBackground = !_foreground;
    _foreground = foreground;
    if (foreground && wasBackground && _running) unawaited(_load());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _running = false;
    _foreground = true;
    _userId = null;
    _generation++;
    _loading = null;
    _loadingGeneration = null;
    _servers = [];
    _slots = null;
    _publish();
  }

  Future<void> refresh() => _load();

  Future<void>? _loading;

  Future<void> _load() {
    final pending = _loading;
    final generation = _generation;
    if (pending != null && _loadingGeneration == generation) return pending;

    final future = _fetch(generation);
    _loading = future;
    _loadingGeneration = generation;
    return future.whenComplete(() {
      if (identical(_loading, future)) _loading = null;
    });
  }

  Future<void> _fetch(int generation) async {
    final data = await TrackerApiService.getServers();
    if (data == null || !_running || generation != _generation) return;

    _slots = data.slots;
    _servers = data.servers;
    _publish();
  }

  void _publish() {
    if (!_slotsController.isClosed) _slotsController.add(_slots);
    if (!_controller.isClosed) _controller.add(List.unmodifiable(_servers));
  }

  void dispose() {
    stop();
    _controller.close();
    _slotsController.close();
  }
}
