import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

mixin FrameSafeNotifier on ChangeNotifier {
  bool _frameSafeDisposed = false;
  bool _frameSafeNotificationPending = false;

  @override
  void notifyListeners() {
    if (_frameSafeDisposed) return;

    final SchedulerBinding binding = SchedulerBinding.instance;
    final SchedulerPhase phase = binding.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      _notifyNow();
      return;
    }

    if (_frameSafeNotificationPending) return;
    _frameSafeNotificationPending = true;
    binding.addPostFrameCallback((_) {
      _frameSafeNotificationPending = false;
      _notifyNow();
    });
  }

  void _notifyNow() {
    if (!_frameSafeDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _frameSafeDisposed = true;
    super.dispose();
  }
}
