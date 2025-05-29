import 'dart:io';

import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../services/timer_service.dart';
import '../utils/timer_parser.dart';

/// tray_manager를 사용한 대안 트레이 관리자
class AlternativeTrayManager with TrayListener {
  final TimerService _timerService;

  AlternativeTrayManager(this._timerService);

  /// 초기화: 아이콘, 툴팁, 메뉴를 설정하고 리스너 등록
  static Future<void> initialize(TimerService timerService) async {
    if (!(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) return;

    // 트레이 아이콘 및 툴팁
    await trayManager.setIcon(
      Platform.isWindows ? 'assets/app_icon.ico' : 'assets/app_icon.png',
    );
    await trayManager.setToolTip('타이머 앱');

    // 메뉴 생성
    final menu = Menu(
      items: [
        MenuItem(key: 'show_app', label: '앱 표시'),
        MenuItem(
          key: 'toggle_on_top',
          label: '항상 위에 표시',
          checked: timerService.isAlwaysOnTop,
        ),
        MenuItem.separator(),
        MenuItem(key: 'exit_app', label: '종료'),
      ],
    );
    await trayManager.setContextMenu(menu);

    // 이벤트 리스너 등록
    trayManager.addListener(AlternativeTrayManager(timerService));

    // 타이머 상태 변경 시 트레이 제목 업데이트
    timerService.addListener(() => _updateTrayTitle(timerService));

    // 초기 트레이 제목 설정
    _updateTrayTitle(timerService);
  }

  @override
  void onTrayIconMouseDown() async {
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  void onTrayIconRightMouseDown() async {
    await trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    switch (menuItem.key) {
      case 'show_app':
        await windowManager.show();
        await windowManager.focus();
        break;
      case 'toggle_on_top':
        _timerService.toggleAlwaysOnTop();
        break;
      case 'exit_app':
        await windowManager.close();
        break;
    }
  }

  /// 트레이 아이콘에 표시될 타이틀을 남은 시간으로 갱신
  static void _updateTrayTitle(TimerService timerService) {
    final timer = timerService.timer;
    final title =
    (timer.isRunning || timer.isPaused)
        ? TimerParser.formatDurationForTray(timer.remainingTime)
        : '00:00';
    trayManager.setTitle(title);
  }
}
