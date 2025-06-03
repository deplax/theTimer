import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/timer_model.dart';
import '../utils/time_parser.dart';
import 'notification_service.dart';
import 'tray_service.dart';

class TimerService extends ChangeNotifier {
  // 옵션: 콜론 깜빡임 표시 여부
  bool blinkColon = false;
  // 옵션: 분 단위만 표시 여부
  bool showOnlyMinutes = false;
  // 옵션: 초 단위만 표시 여부
  bool showOnlySeconds = false;
  final NotificationService _notificationService;
  final TrayService _trayService;
  TimerModel _timer = TimerModel();
  Timer? _countdownTimer;
  final String _timerKey = 'timer_data';
  bool _alwaysOnTop = false;

  TimerService(this._notificationService, this._trayService);

  TimerModel get timer => _timer;

  bool get alwaysOnTop => _alwaysOnTop;

  bool get isRunning => _timer.isRunning;

  bool get isPaused => _timer.isPaused;

  bool get isCompleted => _timer.isCompleted;

  bool get hasTimer => _timer.hasTimer;

  /// 타이머 남은 Duration 반환
  Duration? getRemainingDuration() => _timer.getRemainingDuration();

  // 타이머 상태를 형식화된 문자열로 반환
  String getFormattedTime() {
    final remaining = _timer.getRemainingDuration();
    if (remaining == null) {
      return "00:00";
    }

    if (remaining < const Duration(hours: 1)) {
      final minutes = remaining.inMinutes;
      final seconds = remaining.inSeconds.remainder(60);
      return "${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}";
    } else {
      final hours = remaining.inHours;
      final minutes = remaining.inMinutes.remainder(60);
      return "${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}";
    }
  }

  // 항상 위 설정 토글
  void toggleAlwaysOnTop() {
    _alwaysOnTop = !_alwaysOnTop;
    notifyListeners();
  }

  /// 콜론 깜빡임 토글
  void toggleBlinkColon() {
    blinkColon = !blinkColon;
    _updateTray();
    notifyListeners();
  }

  /// 분 단위만 표시 토글
  void toggleShowOnlyMinutes() {
    showOnlyMinutes = !showOnlyMinutes;
    if (showOnlyMinutes) showOnlySeconds = false;
    _updateTray();
    notifyListeners();
  }

  /// 초 단위만 표시 토글
  void toggleShowOnlySeconds() {
    showOnlySeconds = !showOnlySeconds;
    if (showOnlySeconds) showOnlyMinutes = false;
    _updateTray();
    notifyListeners();
  }

  // 타이머 시작
  void startTimer(String input) {
    if (_countdownTimer != null) {
      _countdownTimer!.cancel();
    }

    _timer = _parseTimerInput(input);
    _timer.isRunning = true;
    _timer.isPaused = false;
    _timer.isCompleted = false;

    _startCountdown();
    _updateTray();
    saveTimerState();
    notifyListeners();
  }

  // 타이머 입력 파싱
  TimerModel _parseTimerInput(String input) {
    final dateTime = TimeParser.parseTimeToDateTime(input);
    if (dateTime != null) {
      return TimerModel(targetTime: dateTime);
    }
    final duration = TimeParser.parseDurationString(input);
    if (duration != null) {
      return TimerModel(
          targetTime: DateTime.now().add(duration), duration: duration);
    }
    return TimerModel();
  }

  // 타이머 일시정지/재개
  void togglePause() {
    if (!_timer.hasTimer) return;

    if (_timer.isPaused) {
      // 일시정지 해제
      _timer.isPaused = false;

      // 타겟 시간 재조정
      if (_timer.duration != null) {
        _timer.targetTime = DateTime.now().add(_timer.duration!);
      }

      _startCountdown();
    } else {
      // 일시정지
      _timer.isPaused = true;

      // 현재 남은 시간 저장
      if (_timer.targetTime != null) {
        _timer.duration = _timer.targetTime!.difference(DateTime.now());
      }

      if (_countdownTimer != null) {
        _countdownTimer!.cancel();
      }
    }

    _updateTray();
    saveTimerState();
    notifyListeners();
  }

  // 타이머 삭제
  void deleteTimer() {
    if (_countdownTimer != null) {
      _countdownTimer!.cancel();
    }

    _timer = TimerModel();
    _updateTray();
    saveTimerState();
    notifyListeners();
  }

  // 카운트다운 시작
  void _startCountdown() {
    if (_countdownTimer != null) {
      _countdownTimer!.cancel();
    }

    // 1초마다 타이머 업데이트
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_timer.targetTime == null) {
        timer.cancel();
        return;
      }

      final now = DateTime.now();
      if (_timer.targetTime!.isBefore(now)) {
        _timerCompleted();
        timer.cancel();
      } else {
        _updateTray();
        notifyListeners();
      }
    });
  }

  // 타이머 완료 처리
  void _timerCompleted() {
    _timer.isRunning = false;
    _timer.isCompleted = true;
    _notificationService.showNotification(
        'Timer Complete', 'Your timer has finished.');
    _updateTray();
    saveTimerState();
    notifyListeners();
  }

  // 트레이 아이콘 업데이트
  void _updateTray() {
    String timeString;
    final remaining = _timer.getRemainingDuration();
    if (showOnlySeconds) {
      final secs = remaining != null ? remaining.inSeconds : 0;
      timeString = secs.toString().padLeft(2, '0');
    } else if (showOnlyMinutes) {
      final mins = remaining != null ? remaining.inMinutes : 0;
      timeString = mins.toString().padLeft(2, '0');
    } else {
      timeString = getFormattedTime();
    }
    _trayService.updateTitle(timeString);
  }

  // 타이머 상태 저장
  Future<void> saveTimerState() async {
    final prefs = await SharedPreferences.getInstance();
    final timerJson = _timer.toJson();
    await prefs.setString(_timerKey, timerJson.toString());
  }

  // 타이머 상태 로드
  Future<void> loadTimerState() async {
    final prefs = await SharedPreferences.getInstance();
    final timerStr = prefs.getString(_timerKey);

    if (timerStr != null && timerStr.isNotEmpty) {
      try {
        Map<String, dynamic> timerJson = {};
        // JSON 문자열 파싱 로직
        final trimmed = timerStr.substring(1, timerStr.length - 1);
        final pairs = trimmed.split(',');

        for (var pair in pairs) {
          final keyValue = pair.split(':');
          if (keyValue.length == 2) {
            final key = keyValue[0].trim().replaceAll("'", "");
            final value = keyValue[1].trim();

            if (key == 'targetTime' || key == 'duration') {
              if (value != 'null') {
                timerJson[key] = int.parse(value);
              } else {
                timerJson[key] = null;
              }
            } else {
              timerJson[key] = value == 'true';
            }
          }
        }

        _timer = TimerModel.fromJson(timerJson);

        // 앱 재시작 시 타이머가 실행 중이었다면 다시 시작
        if (_timer.isRunning && !_timer.isPaused) {
          _startCountdown();
        }

        _updateTray();
        notifyListeners();
      } catch (e) {
        print('타이머 상태 로드 오류: $e');
      }
    }
  }

  @override
  void dispose() {
    if (_countdownTimer != null) {
      _countdownTimer!.cancel();
    }
    super.dispose();
  }
}
