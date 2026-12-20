import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

mixin FrameSafeNotifier on ChangeNotifier {
  bool _frameSafeDisposed = false;
  bool _frameSafeNotificationPending = false;

  @override
  void notifyListeners() {
    if (_frameSafeDisposed) return;

    final SchedulerBinding binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.idle) {
      _notifyNow();
      return;
    }

    if (_frameSafeNotificationPending) return;
    _frameSafeNotificationPending = true;
    binding.addPostFrameCallback((_) {
      _frameSafeNotificationPending = false;
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
        _notifyNow();
      } else {
        unawaited(Future<void>.microtask(_notifyNow));
      }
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
