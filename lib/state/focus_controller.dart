import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../core/errors/app_exception.dart';
import '../data/models/focus_session.dart';
import '../data/models/user_profile.dart';
import '../data/repositories/session_repository.dart';

enum FocusPhase { idle, starting, running, paused, saving, saveFailed, finished }

/// Drives the focus timer.
///
/// Anti-cheat design:
/// * Time is measured with a monotonic [Stopwatch], NOT `DateTime.now()`,
///   so changing the device clock has no effect on the local timer.
/// * Leaving the app pauses the timer automatically; time spent in other
///   apps never counts as focus and is recorded as a distraction.
/// * Progress is checkpointed locally, so an app restart / crash restores
///   the session in a paused state instead of losing or inflating it.
/// * The final reward is validated by the server (see [SessionRepository]).
class FocusController extends ChangeNotifier with WidgetsBindingObserver {
  FocusController(this._repo, this._prefs) {
    WidgetsBinding.instance.addObserver(this);
  }

  final SessionRepository _repo;
  final SharedPreferences _prefs;

  static const _storageKey = 'active_focus_session';

  FocusPhase _phase = FocusPhase.idle;
  FocusPhase get phase => _phase;

  int _plannedMinutes = 25;
  int get plannedMinutes => _plannedMinutes;

  String? _label;
  String? get label => _label;

  String? _sessionId;
  int _distractions = 0;
  int get distractions => _distractions;

  Duration _banked = Duration.zero; // time accumulated before the last pause
  final Stopwatch _stopwatch = Stopwatch();
  final Stopwatch _awayWatch = Stopwatch();
  Timer? _ticker;
  bool _autoPaused = false;
  int _ticksSinceCheckpoint = 0;

  String? _notice; // one-off info banner (restored, left the app...)
  String? get notice => _notice;

  AppException? _error;
  AppException? get error => _error;

  SessionReward? _reward;
  SessionReward? get reward => _reward;

  int get totalSeconds => _plannedMinutes * 60;
  int get elapsedSeconds =>
      (_banked + _stopwatch.elapsed).inSeconds.clamp(0, totalSeconds);
  int get remainingSeconds => totalSeconds - elapsedSeconds;
  double get progress => totalSeconds == 0 ? 0 : elapsedSeconds / totalSeconds;
  bool get hasActiveSession =>
      _phase == FocusPhase.running ||
      _phase == FocusPhase.paused ||
      _phase == FocusPhase.saveFailed;

  void selectDuration(int minutes) {
    if (_phase != FocusPhase.idle) return;
    _plannedMinutes =
        minutes.clamp(AppConfig.minSessionMinutes, AppConfig.maxSessionMinutes);
    notifyListeners();
  }

  // ------------------------------------------------------------ lifecycle

  Future<void> start({String? label}) async {
    if (_phase != FocusPhase.idle) return;
    _phase = FocusPhase.starting;
    _error = null;
    _label = (label?.trim().isEmpty ?? true) ? null : label!.trim();
    notifyListeners();
    try {
      _sessionId = await _repo.startSession(plannedMinutes: _plannedMinutes, label: _label);
      _distractions = 0;
      _banked = Duration.zero;
      _stopwatch
        ..reset()
        ..start();
      _phase = FocusPhase.running;
      _startTicker();
      await _checkpoint();
    } on AppException catch (e) {
      _error = e;
      _phase = FocusPhase.idle;
    }
    notifyListeners();
  }

  void pause() {
    if (_phase != FocusPhase.running) return;
    _bankElapsed();
    _phase = FocusPhase.paused;
    _ticker?.cancel();
    _checkpoint();
    notifyListeners();
  }

  void resume() {
    if (_phase != FocusPhase.paused) return;
    _notice = null;
    _stopwatch
      ..reset()
      ..start();
    _phase = FocusPhase.running;
    _startTicker();
    notifyListeners();
  }

  Future<void> giveUp() async {
    final id = _sessionId;
    final focused = elapsedSeconds;
    _bankElapsed();
    _ticker?.cancel();
    if (id != null) {
      try {
        await _repo.abandonSession(sessionId: id, focusedSeconds: focused);
      } on AppException {
        // Even if offline, the server-side lock expires and the session
        // can never be completed, so it's safe to reset locally.
      }
    }
    _resetToIdle();
  }

  /// Called with the user's completed sessions for today, needed to evaluate
  /// the daily challenge inside the reward transaction.
  List<FocusSession> Function() todaysSessions = () => const [];

  Future<void> _complete() async {
    _ticker?.cancel();
    _bankElapsed();
    _phase = FocusPhase.saving;
    _error = null;
    notifyListeners();
    try {
      _reward = await _repo.completeSession(
        sessionId: _sessionId!,
        distractions: _distractions,
        todaysCompletedBefore: todaysSessions(),
      );
      _phase = FocusPhase.finished;
      await _prefs.remove(_storageKey);
    } on AppException catch (e) {
      _error = e;
      // Conflicts are final (already rewarded / not ours); network errors
      // can be retried once the connection is back.
      if (e.kind == FailureKind.conflict || e.kind == FailureKind.permission) {
        await _prefs.remove(_storageKey);
        _phase = FocusPhase.finished;
        _reward = null;
      } else {
        _phase = FocusPhase.saveFailed;
        await _checkpoint();
      }
    }
    notifyListeners();
  }

  Future<void> retrySave() async {
    if (_phase == FocusPhase.saveFailed) await _complete();
  }

  /// Leave the result screen and get ready for the next session.
  void dismissResult() => _resetToIdle();

  void clearNotice() {
    _notice = null;
    _error = null;
    notifyListeners();
  }

  // ---------------------------------------------------- app switching guard

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (_phase == FocusPhase.running) {
          pause();
          _autoPaused = true;
          _awayWatch
            ..reset()
            ..start();
        }
      case AppLifecycleState.resumed:
        if (_autoPaused) {
          _autoPaused = false;
          _awayWatch.stop();
          final away = _awayWatch.elapsed;
          if (away < AppConfig.distractionGrace) {
            resume(); // quick glance at the notification shade is fine
          } else {
            _distractions++;
            _notice =
                'You left the app for ${_describe(away)}. The timer paused — time away doesn\'t count.';
            _checkpoint();
            notifyListeners();
          }
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  // ------------------------------------------------------ restart recovery

  /// Restores an interrupted session after an app restart. Only sessions
  /// that still hold the server-side lock *for this device* are restored.
  void restore(UserProfile profile, String deviceId) {
    if (_phase != FocusPhase.idle) return;
    final raw = _prefs.getString(_storageKey);
    if (raw == null) return;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final lock = profile.activeSession;
    final saved = map['sessionId'] as String?;
    if (map['uid'] != profile.uid) return; // belongs to another account
    if (lock == null || lock.sessionId != saved || lock.deviceId != deviceId) {
      _prefs.remove(_storageKey);
      return;
    }
    _sessionId = saved;
    _plannedMinutes = (map['plannedMinutes'] as num).toInt();
    _label = map['label'] as String?;
    _distractions = (map['distractions'] as num).toInt();
    _banked = Duration(seconds: (map['elapsed'] as num).toInt());
    _stopwatch.reset();
    if (map['pendingSave'] == true) {
      _phase = FocusPhase.saveFailed;
      _error = const AppException('Your last session finished but wasn\'t saved yet. Tap retry.',
          kind: FailureKind.network);
    } else {
      _phase = FocusPhase.paused;
      _notice = 'We restored your session after the app was closed. Resume when you\'re ready.';
    }
    notifyListeners();
  }

  // ------------------------------------------------------------- internals

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (elapsedSeconds >= totalSeconds) {
        _complete();
        return;
      }
      if (++_ticksSinceCheckpoint >= 20) {
        _ticksSinceCheckpoint = 0;
        _checkpoint();
      }
      notifyListeners();
    });
  }

  void _bankElapsed() {
    _banked += _stopwatch.elapsed;
    _stopwatch
      ..stop()
      ..reset();
  }

  Future<void> _checkpoint() async {
    final id = _sessionId;
    if (id == null) return;
    await _prefs.setString(
      _storageKey,
      jsonEncode({
        'uid': _repo.uid,
        'sessionId': id,
        'plannedMinutes': _plannedMinutes,
        'label': _label,
        'distractions': _distractions,
        'elapsed': elapsedSeconds,
        'pendingSave': _phase == FocusPhase.saveFailed,
      }),
    );
  }

  void _resetToIdle() {
    _ticker?.cancel();
    _stopwatch
      ..stop()
      ..reset();
    _banked = Duration.zero;
    _sessionId = null;
    _distractions = 0;
    _reward = null;
    _notice = null;
    _error = null;
    _label = null;
    _phase = FocusPhase.idle;
    _prefs.remove(_storageKey);
    notifyListeners();
  }

  static String _describe(Duration d) =>
      d.inMinutes >= 1 ? '${d.inMinutes}m ${d.inSeconds % 60}s' : '${d.inSeconds}s';

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }
}
