import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/timer_model.dart';
import '../utils/timer_parser.dart';
import 'storage_service.dart';

class TimerService extends ChangeNotifier {
  final StorageService _storageService;
  TimerModel _timer = TimerModel();
  Timer? _tickTimer;
  bool _isAlwaysOnTop = false;
  
  TimerService(this._storageService) {
    _loadTimerState();
    _startTicking();
  }
  
  TimerModel get timer => _timer;
  bool get isAlwaysOnTop => _isAlwaysOnTop;
  
  // 타이머 상태를 불러옴
  Future<void> _loadTimerState() async {
    final savedTimer = await _storageService.loadTimer();
    if (savedTimer != null) {
      _timer = savedTimer;
      // 앱이 다시 시작될 때 타이머가 실행 중이었다면 재개
      if (_timer.isRunning && !_timer.isPaused) {
        // 종료 시간이 이미 지났다면 타이머 리셋
        if (_timer.isCompleted) {
          _timer.reset();
        }
      }
      notifyListeners();
    }
    
    // 항상 위 설정 불러오기
    _isAlwaysOnTop = await _storageService.loadAlwaysOnTop() ?? false;
  }
  
  // 주기적으로 타이머 상태 업데이트
  void _startTicking() {
    _tickTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (_timer.isRunning && !_timer.isPaused) {
        notifyListeners();
        
        // 타이머가 완료되었는지 확인
        if (_timer.isCompleted) {
          // 타이머 완료 처리
          _onTimerCompleted();
        }
        
        // 타이머 상태 저장
        _saveTimerState();
      }
    });
  }
  
  // 타이머 완료 처리
  void _onTimerCompleted() {
    _timer.isRunning = false;
    notifyListeners();
  }
  
  // 타이머 상태 저장
  Future<void> _saveTimerState() async {
    await _storageService.saveTimer(_timer);
  }
  
  // 타이머 입력 처리
  Future<bool> setTimerFromInput(String input) async {
    final Duration? duration = TimerParser.parse(input);
    if (duration != null) {
      _timer.setTimer(duration);
      await _saveTimerState();
      notifyListeners();
      return true;
    }
    return false;
  }
  
  // 타이머 토글 (일시정지/재개)
  Future<void> toggleTimer() async {
    if (_timer.isRunning && !_timer.isPaused) {
      _timer.pause();
    } else if (_timer.isPaused) {
      _timer.resume();
    }
    await _saveTimerState();
    notifyListeners();
  }
  
  // 타이머 삭제
  Future<void> resetTimer() async {
    _timer.reset();
    await _saveTimerState();
    notifyListeners();
  }
  
  // 항상 위 설정 토글
  Future<void> toggleAlwaysOnTop() async {
    _isAlwaysOnTop = !_isAlwaysOnTop;
    await _storageService.saveAlwaysOnTop(_isAlwaysOnTop);
    notifyListeners();
  }
  
  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }
}
