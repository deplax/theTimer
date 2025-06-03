import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

class WindowService with WindowListener {
  static const String _windowPosXKey = 'window_pos_x';
  static const String _windowPosYKey = 'window_pos_y';
  static const String _windowWidthKey = 'window_width';
  static const String _windowHeightKey = 'window_height';

  // 기본 창 크기 (16:9 비율)
  static const double _defaultWidth = 400;
  static const double _defaultHeight = 225; // 16:9 비율에 맞는 높이

  WindowService() {
    windowManager.addListener(this);
  }

  Future<void> initialize() async {
    await windowManager.ensureInitialized();
    // Hide title bar before setting size so size applies to content area
    await windowManager.setTitleBarStyle(TitleBarStyle.hidden);

    // 저장된 창 위치와 크기 불러오기
    final prefs = await SharedPreferences.getInstance();
    final double posX = prefs.getDouble(_windowPosXKey) ?? 100;
    final double posY = prefs.getDouble(_windowPosYKey) ?? 100;
    final double width = prefs.getDouble(_windowWidthKey) ?? _defaultWidth;
    final double height = prefs.getDouble(_windowHeightKey) ?? _defaultHeight;

    await windowManager.setSize(Size(width, height));
    await windowManager.setPosition(Offset(posX, posY));

    // 최소 크기도 16:9 비율 유지
    await windowManager.setMinimumSize(const Size(320, 180));
    // Set window title
    await windowManager.setTitle('타이머');
    await windowManager.setResizable(true);
    await windowManager.setMovable(true); // 창 이동 가능하도록 변경
    await windowManager.setPreventClose(true);
    await windowManager.show();
  }

  Future<void> setAlwaysOnTop(bool alwaysOnTop) async {
    await windowManager.setAlwaysOnTop(alwaysOnTop);
  }

  @override
  void onWindowResize() async {
    _saveWindowSettings();
  }

  @override
  void onWindowMove() {
    _saveWindowSettings();
  }

  @override
  void onWindowClose() async {
    await _saveWindowSettings();
    await windowManager.hide();
  }

  Future<void> _saveWindowSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final position = await windowManager.getPosition();
    final size = await windowManager.getSize();

    await prefs.setDouble(_windowPosXKey, position.dx);
    await prefs.setDouble(_windowPosYKey, position.dy);
    await prefs.setDouble(_windowWidthKey, size.width);
    await prefs.setDouble(_windowHeightKey, size.height);
  }

  void dispose() {
    windowManager.removeListener(this);
  }
}
