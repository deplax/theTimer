import 'package:shared_preferences/shared_preferences.dart';
import '../domain/timer_model.dart';
import 'dart:convert';

class StorageService {
  static const String _timerKey = 'timer_data';
  static const String _windowSizeKey = 'window_size';
  static const String _alwaysOnTopKey = 'always_on_top';
  
  // 타이머 상태 저장
  Future<void> saveTimer(TimerModel timer) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonData = jsonEncode(timer.toJson());
    await prefs.setString(_timerKey, jsonData);
  }
  
  // 타이머 상태 불러오기
  Future<TimerModel?> loadTimer() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonData = prefs.getString(_timerKey);
    if (jsonData != null) {
      try {
        final map = jsonDecode(jsonData);
        return TimerModel.fromJson(map);
      } catch (e) {
        print('타이머 데이터 불러오기 오류: $e');
        return null;
      }
    }
    return null;
  }
  
  // 윈도우 크기 저장
  Future<void> saveWindowSize(double width, double height) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('${_windowSizeKey}_width', width);
    await prefs.setDouble('${_windowSizeKey}_height', height);
  }
  
  // 윈도우 크기 불러오기
  Future<Map<String, double>?> loadWindowSize() async {
    final prefs = await SharedPreferences.getInstance();
    final width = prefs.getDouble('${_windowSizeKey}_width');
    final height = prefs.getDouble('${_windowSizeKey}_height');
    
    if (width != null && height != null) {
      return {'width': width, 'height': height};
    }
    return null;
  }
  
  // 항상 위 설정 저장
  Future<void> saveAlwaysOnTop(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_alwaysOnTopKey, value);
  }
  
  // 항상 위 설정 불러오기
  Future<bool?> loadAlwaysOnTop() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_alwaysOnTopKey);
  }
}
