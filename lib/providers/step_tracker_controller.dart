import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_client.dart';
import '../services/footstep_service.dart';
import '../services/token_storage.dart';

class StepTrackerController extends ChangeNotifier {
  StepTrackerController._internal() {
    _loadLocalPrefs();
  }

  static final StepTrackerController instance = StepTrackerController._internal();

  static const String _prefGoalKey = 'idf_footstep_goal';
  static const String _prefProgramGoalPrefix = 'idf_footstep_program_goal_';
  static const String _prefProgramDraftPrefix = 'idf_footstep_draft_';
  static const String _prefSubmittedProgramsKey = 'idf_footstep_submitted_programs';
  static const String _prefTargetIdKey = 'idf_footstep_target_id';
  static const String _prefSensitivityKey = 'idf_footstep_sensitivity';
  static const String _prefHistoryLogsKey = 'idf_fitness_history_logs';
  static const int _maxWavePoints = 30;
  static const double _kmPerStep = 0.00075;
  static const double _kcalPerStep = 0.04;
  static const double _stepsPerMinute = 100.0;

  static double calculateDistanceKm(int steps) =>
      double.parse((steps * _kmPerStep).toStringAsFixed(2));

  static int calculateCalories(int steps) => (steps * _kcalPerStep).round();

  static double calculateActiveTimeMinutes(int steps) =>
      double.parse((steps / _stepsPerMinute).toStringAsFixed(1));

  double _goal = 6000.0;
  int? _targetId;
  int? _activeProgramId;
  ProgramHistoryLock? _submissionLock;
  bool? _isEnrolled;
  bool _isOrganizer = false;
  String? _lastSyncError;
  final Set<int> _submittedProgramIds = {};
  final Map<int, double> _customProgramGoals = {};

  bool _isTracking = false;
  bool _isSensorAvailable = true;
  bool _isSyncing = false;

  // Current active session counters
  int _steps = 0;
  int _activeSeconds = 0;

  // Server / cumulative counters
  int _serverTodaySteps = 0;
  double _serverTodayDistance = 0.0;
  int _serverTodayCalories = 0;
  int _serverTodayActiveSeconds = 0;

  double _sensitivity = 2.5;
  final List<double> _recentMagnitudes = List<double>.filled(30, 0.0, growable: true);

  StreamSubscription<UserAccelerometerEvent>? _accelSubscription;
  Timer? _activeTimer;
  Timer? _sensorTimeoutTimer;
  DateTime _lastStepTime = DateTime.fromMillisecondsSinceEpoch(0);
  bool _receivedSensorEvent = false;

  // Getters
  double get goal => _goal;
  int? get targetId => _targetId;
  int? get activeProgramId => _activeProgramId;
  ProgramHistoryLock? get submissionLock => _submissionLock;
  bool? get isEnrolled => _isEnrolled;
  String? get lastSyncError => _lastSyncError;

  bool get isAlreadySubmitted =>
      _submissionLock?.hasMobileSubmission == true ||
      _submissionLock?.lockedByMobile == true ||
      (_submissionLock?.sessionsCount ?? 0) > 0 ||
      (_activeProgramId != null &&
          _activeProgramId! > 0 &&
          _submittedProgramIds.contains(_activeProgramId!));

  bool get isMobileDisabled =>
      _submissionLock?.isMobileDisabled == true ||
      _submissionLock?.canSubmitMobile == false ||
      _submissionLock?.lockedByWeb == true ||
      isAlreadySubmitted;

  bool get hasPausedSession => !_isTracking && (_steps > 0 || _activeSeconds > 0);

  bool get isTracking => _isTracking;
  bool get isSensorAvailable => _isSensorAvailable;
  bool get isSyncing => _isSyncing;
  int get steps => _steps;
  int get activeSeconds => _activeSeconds;
  double get sensitivity => _sensitivity;
  List<double> get recentMagnitudes => List<double>.unmodifiable(_recentMagnitudes);

  int get totalTodaySteps => _serverTodaySteps + _steps;

  double get sessionDistance => _steps * _kmPerStep;
  double get totalTodayDistance => _serverTodayDistance + sessionDistance;

  int get sessionCalories => (_steps * _kcalPerStep).round();
  int get totalTodayCalories => _serverTodayCalories + sessionCalories;

  int get totalTodayActiveSeconds => _serverTodayActiveSeconds + _activeSeconds;

  String get totalTodayActiveDurationString {
    final total = totalTodayActiveSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  double get totalTodayProgressPercentage {
    if (_goal <= 0) return 0.0;
    return (totalTodaySteps / _goal).clamp(0.0, 1.0);
  }

  void clearSyncError() {
    _lastSyncError = null;
    notifyListeners();
  }

  String _userScopeSuffix() {
    final uid = TokenStorage.currentUser?.id;
    return uid != null && uid > 0 ? '_$uid' : '';
  }

  Future<void> _loadLocalPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final suffix = _userScopeSuffix();

      final submittedRaw = prefs.getString('$_prefSubmittedProgramsKey$suffix');
      if (submittedRaw != null && submittedRaw.isNotEmpty) {
        final decoded = jsonDecode(submittedRaw);
        if (decoded is List) {
          _submittedProgramIds
            ..clear()
            ..addAll(decoded.map((e) => _toInt(e)).where((id) => id > 0));
        }
      }

      if (_activeProgramId != null && _activeProgramId! > 0) {
        final pid = _activeProgramId!;
        final savedProgGoal = prefs.getDouble('$_prefProgramGoalPrefix$pid$suffix');
        if (savedProgGoal != null && savedProgGoal > 0) {
          _customProgramGoals[pid] = savedProgGoal;
          _goal = savedProgGoal;
        }
        if (!_isTracking && _steps == 0 && _activeSeconds == 0 && !isMobileDisabled) {
          final draftRaw = prefs.getString('$_prefProgramDraftPrefix$pid$suffix');
          if (draftRaw != null && draftRaw.isNotEmpty) {
            final draftMap = jsonDecode(draftRaw);
            if (draftMap is Map) {
              _steps = _toInt(draftMap['steps']);
              _activeSeconds = _toInt(draftMap['activeSeconds']);
            }
          }
        }
      } else {
        final savedGoal = prefs.getDouble('$_prefGoalKey$suffix');
        if (savedGoal != null && savedGoal >= 0) {
          _goal = savedGoal;
        }
      }

      final savedTargetId = prefs.getInt('$_prefTargetIdKey$suffix');
      if (savedTargetId != null) {
        _targetId = savedTargetId;
      }
      final savedSens = prefs.getDouble('$_prefSensitivityKey$suffix');
      if (savedSens != null) {
        _sensitivity = savedSens.clamp(1.5, 5.5);
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _persistGoalAndTarget({bool isCustomOverride = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final suffix = _userScopeSuffix();
      await prefs.setDouble('$_prefGoalKey$suffix', _goal);
      if (isCustomOverride && _activeProgramId != null && _activeProgramId! > 0) {
        _customProgramGoals[_activeProgramId!] = _goal;
        await prefs.setDouble(
          '$_prefProgramGoalPrefix${_activeProgramId!}$suffix',
          _goal,
        );
      }
      if (_targetId != null) {
        await prefs.setInt('$_prefTargetIdKey$suffix', _targetId!);
      }
    } catch (_) {}
  }

  Future<void> _persistDraft({int? programId, int? stepsVal, int? activeSecsVal}) async {
    final pid = programId ?? _activeProgramId;
    if (pid == null || pid <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final suffix = _userScopeSuffix();
      final s = stepsVal ?? _steps;
      final a = activeSecsVal ?? _activeSeconds;
      if (s <= 0 && a <= 0) {
        await prefs.remove('$_prefProgramDraftPrefix$pid$suffix');
      } else {
        await prefs.setString(
          '$_prefProgramDraftPrefix$pid$suffix',
          jsonEncode({'steps': s, 'activeSeconds': a}),
        );
      }
    } catch (_) {}
  }

  Future<void> _markProgramSubmitted(int? programId) async {
    if (programId == null || programId <= 0) return;
    _submittedProgramIds.add(programId);
    try {
      final prefs = await SharedPreferences.getInstance();
      final suffix = _userScopeSuffix();
      await prefs.setString(
        '$_prefSubmittedProgramsKey$suffix',
        jsonEncode(_submittedProgramIds.toList()),
      );
      await prefs.remove('$_prefProgramDraftPrefix$programId$suffix');
    } catch (_) {}
  }

  /// Sets active program context and target_step before syncing history
  void setProgramContext({
    int? programId,
    double? targetSteps,
    bool? isOrganizer,
  }) {
    if (programId != null && _activeProgramId != programId) {
      if (_isTracking) {
        _isTracking = false;
        _activeTimer?.cancel();
        _sensorTimeoutTimer?.cancel();
        _accelSubscription?.cancel();
        _accelSubscription = null;
      }
      if (_activeProgramId != null && _activeProgramId! > 0) {
        _persistDraft(
          programId: _activeProgramId,
          stepsVal: _steps,
          activeSecsVal: _activeSeconds,
        );
      }
      _activeProgramId = programId;
      _submissionLock = null;
      _isEnrolled = null;
      _isOrganizer = isOrganizer ?? false;
      _lastSyncError = null;
      _serverTodaySteps = 0;
      _serverTodayDistance = 0.0;
      _serverTodayCalories = 0;
      _serverTodayActiveSeconds = 0;
      _steps = 0;
      _activeSeconds = 0;
      _recentMagnitudes
        ..clear()
        ..addAll(List<double>.filled(_maxWavePoints, 0.0));
    } else {
      if (programId != null) {
        _activeProgramId = programId;
      }
      if (isOrganizer != null) {
        _isOrganizer = isOrganizer;
      }
    }
    final customGoal = _activeProgramId != null
        ? _customProgramGoals[_activeProgramId!]
        : null;
    if (customGoal != null && customGoal > 0) {
      _goal = customGoal;
    } else if (targetSteps != null && targetSteps > 0) {
      _goal = targetSteps;
    }
    _loadLocalPrefs();
    notifyListeners();
  }

  /// Sets the goal explicitly from the program's target_step
  void setProgramGoal(double programGoal) {
    if (programGoal > 0 &&
        (_activeProgramId == null ||
            !_customProgramGoals.containsKey(_activeProgramId!))) {
      _goal = programGoal;
      notifyListeners();
    }
  }

  /// Fetches target programs (GET /api/programs/foot/target) or fallback target
  Future<void> fetchLatestTargetFromServer() async {
    await _loadLocalPrefs();
    final hasCustomGoal = _activeProgramId != null &&
        _customProgramGoals.containsKey(_activeProgramId!);
    try {
      if (_activeProgramId != null && _activeProgramId! > 0) {
        final targets = await FootstepService.getFootTargetPrograms();
        final match = targets.where(
          (t) => t.id == _activeProgramId || t.programId == _activeProgramId,
        );
        if (match.isNotEmpty) {
          final item = match.first;
          if ((item.isCustomTarget || !hasCustomGoal) &&
              item.targetStep != null &&
              item.targetStep! > 0) {
            _goal = item.targetStep!.toDouble();
            if (item.isCustomTarget) {
              await _persistGoalAndTarget(isCustomOverride: true);
            }
          }
          if (!_isOrganizer || item.isRegistered) {
            _isEnrolled = item.isRegistered;
          }
          _submissionLock = ProgramHistoryLock(
            totalWalkedSteps: item.totalWalkedSteps,
            submissionSource: item.submissionSource,
            hasMobileSubmission: item.hasMobileSubmission,
            hasWebSubmission: item.hasWebSubmission,
            canSubmitMobile: item.canSubmitMobile,
            canSubmitWeb: item.canSubmitWeb,
            isMobileDisabled: item.isMobileDisabled,
            isWebDisabled: item.isWebDisabled,
            targetStep: item.targetStep,
            isRegistered: item.isRegistered,
          );
          if (item.hasMobileSubmission) {
            await _markProgramSubmitted(_activeProgramId);
          }
          notifyListeners();
          return;
        }
      }

      final result = await FootstepService.getLatestFootstepTarget();
      if (!hasCustomGoal && result.target != null && result.target! >= 0) {
        _goal = result.target!;
      }
      if (result.targetId != null) {
        _targetId = result.targetId;
      }
      await _persistGoalAndTarget();
      notifyListeners();
    } catch (e) {
      debugPrint('fetchLatestTargetFromServer error: $e');
    }
  }

  /// Fetches step tracking history and lock flags from GET /api/programs/:id/history (or /api/programs/history)
  Future<void> syncTodayStepsFromServer({int? programId}) async {
    await _loadLocalPrefs();
    final effectiveProgramId = programId ?? _activeProgramId;
    final todayStr = _formatYyyyMmDd(DateTime.now());
    final hasCustomGoal = effectiveProgramId != null &&
        _customProgramGoals.containsKey(effectiveProgramId);

    try {
      final res = await FootstepService.getProgramHistory(
        programId: effectiveProgramId,
      );

      final lock = res.submissionLock ?? res.summary;
      if (lock != null) {
        _submissionLock = lock;
        if (lock.isRegistered != null && (!_isOrganizer || lock.isRegistered == true)) {
          _isEnrolled = lock.isRegistered;
        }
        if (!hasCustomGoal &&
            lock.targetStep != null &&
            lock.targetStep! > 0 &&
            _goal <= 0) {
          _goal = lock.targetStep!.toDouble();
        }
        if (effectiveProgramId != null &&
            effectiveProgramId > 0 &&
            (lock.hasMobileSubmission ||
                lock.lockedByMobile ||
                lock.sessionsCount > 0 ||
                lock.totalWalkedSteps > 0)) {
          await _markProgramSubmitted(effectiveProgramId);
        }
      }

      if (res.program != null) {
        if (res.program!['is_registered'] != null && _isEnrolled == null) {
          final enrolled = res.program!['is_registered'] == true ||
              res.program!['is_registered'] == 1;
          if (!_isOrganizer || enrolled) {
            _isEnrolled = enrolled;
          }
        }
        final isCustom = res.program!['is_custom_target'] == true ||
            res.program!['is_custom_target'] == 1;
        final progTarget = _toInt(
          res.program!['custom_target_step'] ?? res.program!['target_step'],
        );
        if ((isCustom || !hasCustomGoal) && progTarget > 0) {
          _goal = progTarget.toDouble();
          if (isCustom && effectiveProgramId != null && effectiveProgramId > 0) {
            _customProgramGoals[effectiveProgramId] = _goal;
            await _persistGoalAndTarget(isCustomOverride: true);
          }
        }
      }

      if (effectiveProgramId != null &&
          effectiveProgramId > 0 &&
          res.items.isNotEmpty) {
        await _markProgramSubmitted(effectiveProgramId);
      }

      if (isMobileDisabled) {
        _steps = 0;
        _activeSeconds = 0;
      }

      if (effectiveProgramId != null &&
          effectiveProgramId > 0 &&
          (res.summary != null || res.submissionLock != null)) {
        final summary = res.summary ?? res.submissionLock!;
        _serverTodaySteps = summary.totalWalkedSteps;
        _serverTodayDistance = summary.totalDistance;
        _serverTodayCalories = summary.totalCalories;
        _serverTodayActiveSeconds = (summary.totalActiveTime * 60).round();
        notifyListeners();
        return;
      }

      _applyItemsSummary(res.items, todayStr: todayStr, programId: effectiveProgramId);
    } catch (_) {
      final localItems = await getLocalHistoryLogs(programId: effectiveProgramId);
      if (effectiveProgramId != null &&
          effectiveProgramId > 0 &&
          localItems.isNotEmpty) {
        await _markProgramSubmitted(effectiveProgramId);
        if (isMobileDisabled) {
          _steps = 0;
          _activeSeconds = 0;
        }
      }
      _applyItemsSummary(localItems, todayStr: todayStr, programId: effectiveProgramId);
    }
  }

  void _applyItemsSummary(
    List<Map<String, dynamic>> rawItems, {
    required String todayStr,
    int? programId,
  }) {
    int sumSteps = 0;
    double sumDistance = 0.0;
    int sumCalories = 0;
    int sumActiveSec = 0;

    for (final map in rawItems) {
      if (programId != null && programId > 0) {
        final itemProgId = _toInt(map['program_id'] ?? map['programId']);
        if (itemProgId > 0 && itemProgId != programId) continue;
      }

      final rawDate = (map['date'] ??
              map['created_at'] ??
              map['timestamp'] ??
              map['createdAt'] ??
              '')
          .toString()
          .trim();

      String dateOnly = '';
      if (rawDate.isNotEmpty) {
        final parsed = DateTime.tryParse(rawDate.replaceAll(' ', 'T'));
        if (parsed != null) {
          dateOnly = _formatYyyyMmDd(parsed);
        } else if (rawDate.length >= 10) {
          dateOnly = rawDate.substring(0, 10);
        }
      }

      // If program-scoped, sum program totals; otherwise filter by today
      if ((programId != null && programId > 0) || dateOnly == todayStr) {
        sumSteps += _toInt(map['walked_steps'] ?? map['walkedSteps'] ?? map['steps']);
        sumDistance += _toDouble(map['distance']);
        sumCalories += _toInt(map['calories']);
        if (map['activeSeconds'] != null) {
          sumActiveSec += _toInt(map['activeSeconds']);
        } else {
          final mins = _toDouble(map['active_time'] ?? map['activeTime'] ?? map['activeMinutes']);
          sumActiveSec += (mins * 60).round();
        }
      }
    }

    _serverTodaySteps = sumSteps;
    _serverTodayDistance = sumDistance;
    _serverTodayCalories = sumCalories;
    _serverTodayActiveSeconds = sumActiveSec;
    notifyListeners();
  }

  /// Updates the step goal via PUT/PATCH/POST /api/programs/foot/target (or fallback /api/foot/target)
  Future<String> updateGoal(double newGoal) async {
    final sanitized = newGoal < 1 ? 1.0 : newGoal;
    final previousGoal = _goal;
    _goal = sanitized;
    notifyListeners();

    try {
      if (_activeProgramId != null && _activeProgramId! > 0) {
        final result = await FootstepService.updateProgramFootTarget(
          programId: _activeProgramId!,
          targetStep: sanitized.toInt(),
        );
        final confirmedSteps = result.item?.targetStep;
        if (confirmedSteps != null && confirmedSteps > 0) {
          _goal = confirmedSteps.toDouble();
        }
        _customProgramGoals[_activeProgramId!] = _goal;
        await _persistGoalAndTarget(isCustomOverride: true);
        notifyListeners();
        return result.message.isNotEmpty
            ? result.message
            : 'Personal target steps updated successfully';
      }

      final saved = await FootstepService.saveFootstepTarget(_goal.toInt());
      if (saved.targetId != null) {
        _targetId = saved.targetId;
      }
      await _persistGoalAndTarget(isCustomOverride: true);
      notifyListeners();
      return 'Step target updated to ${_goal.toInt()} steps.';
    } catch (e) {
      _goal = previousGoal;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> updateSensitivity(double value) async {
    _sensitivity = value.clamp(1.5, 5.5);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final suffix = _userScopeSuffix();
      await prefs.setDouble('$_prefSensitivityKey$suffix', _sensitivity);
    } catch (_) {}
  }

  Future<void> toggleTracking() async {
    if (_isTracking) {
      await pauseTracking();
    } else {
      await startTracking();
    }
  }

  Future<void> startTracking() async {
    if (isMobileDisabled || _isEnrolled == false) return;
    await _startTracking();
  }

  Future<void> _startTracking() async {
    if (_isTracking) return;
    _isTracking = true;
    _receivedSensorEvent = false;
    _lastSyncError = null;
    notifyListeners();

    _activeTimer?.cancel();
    _activeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isTracking) {
        _activeSeconds++;
        notifyListeners();
      }
    });

    try {
      await _accelSubscription?.cancel();
      _accelSubscription = userAccelerometerEventStream(
        samplingPeriod: const Duration(milliseconds: 50),
      ).listen(
        (UserAccelerometerEvent event) {
          _receivedSensorEvent = true;
          if (!_isSensorAvailable) {
            _isSensorAvailable = true;
          }
          final magnitude = sqrt(
            event.x * event.x + event.y * event.y + event.z * event.z,
          );
          _pushWaveMagnitude(magnitude);

          if (magnitude >= _sensitivity) {
            final now = DateTime.now();
            if (now.difference(_lastStepTime).inMilliseconds >= 320) {
              _lastStepTime = now;
              _steps++;
            }
          }
          notifyListeners();
        },
        onError: (Object error) {
          debugPrint('Accelerometer error: $error');
          _isSensorAvailable = false;
          notifyListeners();
        },
        cancelOnError: false,
      );

      _sensorTimeoutTimer?.cancel();
      _sensorTimeoutTimer = Timer(const Duration(seconds: 2), () {
        if (_isTracking && !_receivedSensorEvent) {
          _isSensorAvailable = false;
          notifyListeners();
        }
      });
    } catch (e) {
      debugPrint('Failed to subscribe to accelerometer: $e');
      _isSensorAvailable = false;
      notifyListeners();
    }
  }

  /// Pauses step tracking locally WITHOUT sending steps to the server.
  Future<void> pauseTracking() async {
    _isTracking = false;
    _activeTimer?.cancel();
    _sensorTimeoutTimer?.cancel();
    await _accelSubscription?.cancel();
    _accelSubscription = null;
    await _persistDraft();
    notifyListeners();
  }

  /// Explicitly submits tracked session steps to the server and locks further submissions.
  Future<bool> submitSessionSteps() async {
    if (_isSyncing || isMobileDisabled || _isEnrolled == false) {
      return false;
    }

    _isTracking = false;
    _activeTimer?.cancel();
    _sensorTimeoutTimer?.cancel();
    await _accelSubscription?.cancel();
    _accelSubscription = null;
    notifyListeners();

    if (_steps <= 0) {
      return false;
    }

    await _syncStepsToServer();
    return _lastSyncError == null;
  }

  /// Clears current unsubmitted local session counters without sending to the server.
  Future<void> resetTracking() async {
    _isTracking = false;
    _activeTimer?.cancel();
    _sensorTimeoutTimer?.cancel();
    await _accelSubscription?.cancel();
    _accelSubscription = null;

    _steps = 0;
    _activeSeconds = 0;
    _lastSyncError = null;
    _recentMagnitudes
      ..clear()
      ..addAll(List<double>.filled(_maxWavePoints, 0.0));
    await _persistDraft(stepsVal: 0, activeSecsVal: 0);
    notifyListeners();
  }

  void simulateStep() {
    if (!_isTracking) return;
    _steps++;
    _pushWaveMagnitude((_sensitivity + 1.4).clamp(2.0, 9.5));
    notifyListeners();
  }

  ProgramHistoryLock _buildLockedMobileState(
    ProgramHistoryLock? base, {
    required int totalSteps,
    required double totalDistance,
    required int totalCalories,
    required double totalActiveTime,
  }) {
    return ProgramHistoryLock(
      sessionsCount: (base?.sessionsCount ?? 0) > 0 ? base!.sessionsCount : 1,
      totalWalkedSteps:
          (base?.totalWalkedSteps ?? 0) > 0 ? base!.totalWalkedSteps : totalSteps,
      totalDistance:
          (base?.totalDistance ?? 0.0) > 0 ? base!.totalDistance : totalDistance,
      totalCalories:
          (base?.totalCalories ?? 0) > 0 ? base!.totalCalories : totalCalories,
      totalActiveTime:
          (base?.totalActiveTime ?? 0.0) > 0 ? base!.totalActiveTime : totalActiveTime,
      lastSubmittedAt: base?.lastSubmittedAt ?? DateTime.now().toIso8601String(),
      submissionSource: base?.submissionSource ?? 'mobile',
      hasMobileSubmission: true,
      hasWebSubmission: base?.hasWebSubmission ?? false,
      lockedByMobile: true,
      lockedByWeb: base?.lockedByWeb ?? false,
      canSubmitMobile: false,
      canSubmitWeb: base?.canSubmitWeb ?? true,
      isMobileDisabled: true,
      isWebDisabled: base?.isWebDisabled ?? false,
      targetStep: base?.targetStep ?? _goal.toInt(),
      isRegistered: base?.isRegistered ?? _isEnrolled,
    );
  }

  Future<void> _syncStepsToServer() async {
    if (_isSyncing || _steps <= 0) return;
    _isSyncing = true;
    _lastSyncError = null;
    notifyListeners();

    final int stepsToSync = _steps;
    final double distanceToSync = calculateDistanceKm(stepsToSync);
    final int caloriesToSync = calculateCalories(stepsToSync);
    final int activeSecsToSync = _activeSeconds;
    final double activeMinutesToSync =
        double.parse((activeSecsToSync / 60.0).toStringAsFixed(1));

    try {
      final result = await FootstepService.submitProgramHistory(
        programId: _activeProgramId,
        walkedSteps: stepsToSync,
        distance: distanceToSync,
        calories: caloriesToSync,
        activeTime: activeMinutesToSync,
        status: 'online',
      );

      if (result.submissionLock != null) {
        _serverTodaySteps = result.submissionLock!.totalWalkedSteps;
        _serverTodayDistance = result.submissionLock!.totalDistance;
        _serverTodayCalories = result.submissionLock!.totalCalories;
        _serverTodayActiveSeconds =
            (result.submissionLock!.totalActiveTime * 60).round();
      } else {
        _serverTodaySteps += stepsToSync;
        _serverTodayDistance += distanceToSync;
        _serverTodayCalories += caloriesToSync;
        _serverTodayActiveSeconds += activeSecsToSync;
      }

      _submissionLock = _buildLockedMobileState(
        result.submissionLock,
        totalSteps: _serverTodaySteps,
        totalDistance: _serverTodayDistance,
        totalCalories: _serverTodayCalories,
        totalActiveTime: _serverTodayActiveSeconds / 60.0,
      );

      await _saveLocalHistoryLog(
        programId: _activeProgramId,
        steps: stepsToSync,
        goal: _goal > 0 ? _goal : 6000.0,
        distance: distanceToSync,
        calories: caloriesToSync,
        activeSeconds: activeSecsToSync,
        status: 'online',
        source: 'mobile',
      );

      _steps = 0;
      _activeSeconds = 0;
      await _markProgramSubmitted(_activeProgramId);
    } on ApiException catch (e) {
      debugPrint('Failed to sync footsteps to server: ${e.code} ${e.displayMessage}');
      _lastSyncError = e.displayMessage;
      if (e.code == 'NOT_ENROLLED') {
        _isEnrolled = false;
      } else if (e.code == 'SUBMISSION_LOCKED_BY_WEB') {
        _submissionLock = const ProgramHistoryLock(
          lockedByWeb: true,
          hasWebSubmission: true,
          canSubmitMobile: false,
          isMobileDisabled: true,
        );
      }
    } catch (e) {
      debugPrint('Failed to sync footsteps to server: $e');
      _lastSyncError = e.toString();
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Logs manual step entry with Online/Offline status and optional document upload
  Future<void> logManualSteps({
    required int walkedSteps,
    required double distance,
    required int calories,
    required double activeTimeMinutes,
    required String status, // 'online' or 'offline'
    int? programId,
    File? documentFile,
    int? fileId,
    String? documentUrl,
  }) async {
    if (isMobileDisabled) {
      throw const ApiException(
        code: 'SUBMISSION_LOCKED',
        message: 'Steps have already been submitted for this programme.',
        statusCode: 400,
      );
    }

    _isSyncing = true;
    _lastSyncError = null;
    notifyListeners();

    final effectiveProgramId = programId ?? _activeProgramId;
    final roundedDistance = double.parse(distance.toStringAsFixed(2));
    final roundedActiveTime = double.parse(activeTimeMinutes.toStringAsFixed(1));
    final activeSecs = (roundedActiveTime * 60).round();

    try {
      final result = await FootstepService.submitProgramHistory(
        programId: effectiveProgramId,
        walkedSteps: walkedSteps,
        distance: roundedDistance,
        calories: calories,
        activeTime: roundedActiveTime,
        status: status,
        documentFile: documentFile,
        documentFileId: fileId,
        documentUrl: documentUrl,
      );

      if (result.submissionLock != null) {
        _serverTodaySteps = result.submissionLock!.totalWalkedSteps;
        _serverTodayDistance = result.submissionLock!.totalDistance;
        _serverTodayCalories = result.submissionLock!.totalCalories;
        _serverTodayActiveSeconds =
            (result.submissionLock!.totalActiveTime * 60).round();
      } else {
        _serverTodaySteps += walkedSteps;
        _serverTodayDistance += roundedDistance;
        _serverTodayCalories += calories;
        _serverTodayActiveSeconds += activeSecs;
      }

      _submissionLock = _buildLockedMobileState(
        result.submissionLock,
        totalSteps: _serverTodaySteps,
        totalDistance: _serverTodayDistance,
        totalCalories: _serverTodayCalories,
        totalActiveTime: _serverTodayActiveSeconds / 60.0,
      );

      await _saveLocalHistoryLog(
        programId: effectiveProgramId,
        steps: walkedSteps,
        goal: _goal > 0 ? _goal : 6000.0,
        distance: roundedDistance,
        calories: calories,
        activeSeconds: activeSecs,
        status: status,
        source: 'mobile',
        documentUrl: result.history?['document_url']?.toString() ?? documentUrl,
      );

      await _markProgramSubmitted(effectiveProgramId);
    } on ApiException catch (e) {
      if (e.code == 'NOT_ENROLLED') {
        _isEnrolled = false;
      } else if (e.code == 'SUBMISSION_LOCKED_BY_WEB') {
        _submissionLock = const ProgramHistoryLock(
          lockedByWeb: true,
          hasWebSubmission: true,
          canSubmitMobile: false,
          isMobileDisabled: true,
        );
      }
      rethrow;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _saveLocalHistoryLog({
    int? programId,
    required int steps,
    required double goal,
    required double distance,
    required int calories,
    required int activeSeconds,
    String status = 'online',
    String source = 'mobile',
    String? documentUrl,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final suffix = _userScopeSuffix();
      final raw = prefs.getString('$_prefHistoryLogsKey$suffix');
      final List<Map<String, dynamic>> logs = raw != null && raw.isNotEmpty
          ? List<Map<String, dynamic>>.from(
              (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)),
            )
          : <Map<String, dynamic>>[];

      final now = DateTime.now();
      logs.add({
        if (programId != null && programId > 0) 'program_id': programId,
        'date': _formatYyyyMmDd(now),
        'rawDate': now.toIso8601String(),
        'steps': steps,
        'goal': goal,
        'distance': distance,
        'calories': calories,
        'activeSeconds': activeSeconds,
        'status': status,
        'source': source,
        if (documentUrl != null && documentUrl.isNotEmpty) 'document_url': documentUrl,
      });

      await prefs.setString('$_prefHistoryLogsKey$suffix', jsonEncode(logs));
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> getLocalHistoryLogs({int? programId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final suffix = _userScopeSuffix();
      final raw = prefs.getString('$_prefHistoryLogsKey$suffix');
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final list = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (programId != null && programId > 0) {
          return list.where((e) {
            final pId = _toInt(e['program_id'] ?? e['programId']);
            return pId == 0 || pId == programId;
          }).toList();
        }
        return list;
      }
    } catch (_) {}
    return [];
  }

  void _pushWaveMagnitude(double magnitude) {
    if (_recentMagnitudes.length >= _maxWavePoints) {
      _recentMagnitudes.removeAt(0);
    }
    _recentMagnitudes.add(magnitude.clamp(0.0, 10.0));
  }

  String _formatYyyyMmDd(DateTime dt) {
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  int _toInt(dynamic val) {
    if (val == null) return 0;
    if (val is int) return val;
    if (val is num) return val.toInt();
    return int.tryParse(val.toString()) ?? 0;
  }

  double _toDouble(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString()) ?? 0.0;
  }

  @override
  void dispose() {
    _activeTimer?.cancel();
    _sensorTimeoutTimer?.cancel();
    _accelSubscription?.cancel();
    super.dispose();
  }
}
