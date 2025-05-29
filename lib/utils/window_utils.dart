import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart';
import 'package:system_tray/system_tray.dart';

import '../services/timer_service.dart';
import '../utils/timer_parser.dart';

/// 윈도우 및 시스템 트레이 유틸리티
class WindowUtils {
  static const double defaultWidth = 400;
  static const double defaultHeight = 225; // 16:9 비율
  static const double minWidth = 300;
  static const double minHeight = 170;

  /// 윈도우 초기화 및 설정
  static Future<void> initializeWindow() async {
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      await windowManager.ensureInitialized();

      final options = WindowOptions(
        size: const Size(defaultWidth, defaultHeight),
        minimumSize: const Size(minWidth, minHeight),
        center: true,
        backgroundColor: Colors.transparent,
        skipTaskbar: false,
        titleBarStyle: TitleBarStyle.hidden,
      );

      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.show();
        await windowManager.focus();
      });

      // Acrylic 효과 (macOS 및 Windows)
      await Window.initialize();
      await Window.setEffect(
        effect: WindowEffect.acrylic,
        color: Colors.black.withOpacity(0.2),
      );

      windowManager.addListener(WindowManagerListener());
    }
  }

  /// 창을 항상 위에 표시하거나 해제
  static Future<void> setAlwaysOnTop(bool enabled) async {
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      await windowManager.setAlwaysOnTop(enabled);
      if (enabled) await windowManager.focus();
    }
  }

  /// 시스템 트레이 초기화 및 메뉴 설정
  static Future<void> initializeSystemTray(TimerService timerService) async {
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      final tray = SystemTray();
      final iconPath = Platform.isWindows
          ? 'assets/icon/tray_icon.ico'
          : 'assets/icon/tray_icon.png';

      await tray.initSystemTray(
        title: '00:00',
        iconPath: iconPath,
      );

      final menu = Menu();
      await menu.buildFrom([
        MenuItemLabel(
          label: '타이머 앱 열기',
          onClicked: (item) async {
            await windowManager.show();
            await windowManager.focus();
          },
        ),
        MenuSeparator(),
        MenuItemLabel(
          label: '항상 위에 표시',
          onClicked: (item) async {
            final current = timerService.isAlwaysOnTop;
            await setAlwaysOnTop(!current);
            timerService.toggleAlwaysOnTop();
          },
        ),
        MenuSeparator(),
        MenuItemLabel(
          label: '종료',
          onClicked: (item) async {
            await tray.destroy();
            await windowManager.destroy();
          },
        ),
      ]);

      await tray.setContextMenu(menu);
      tray.registerSystemTrayEventHandler((event) {
        if (event == kSystemTrayEventClick) {
          windowManager.show();
          windowManager.focus();
        }
      });

      // 타이머 상태 변경에 따른 트레이 타이틀 갱신
      timerService.addListener(() => _updateTrayTitle(tray, timerService));
      _updateTrayTitle(tray, timerService);
    }
  }

  /// 내부: 트레이 아이콘에 남은 시간 표시
  static void _updateTrayTitle(SystemTray tray, TimerService timerService) {
    final timer = timerService.timer;
    final title = (timer.isRunning || timer.isPaused)
        ? TimerParser.formatDurationForTray(timer.remainingTime)
        : '00:00';
    tray.setTitle(title);
  }
}

/// 윈도우 이벤트 리스너
class WindowManagerListener extends WindowListener {
  @override
  void onWindowClose() async {
    await windowManager.hide();
  }

  @override
  void onWindowResize() {
    // 필요 시 윈도우 크기 저장 로직 추가
  }
}
