import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

class TrayService implements TrayListener {
  // Mapping digits and colon to fullwidth characters for fixed-width display
  static const Map<String, String> _fullwidthDigits = {
    '0': '０', '1': '１', '2': '２', '3': '３', '4': '４',
    '5': '５', '6': '６', '7': '７', '8': '８', '9': '９',
    ':': ':',
  };

  String _toFullwidth(String input) =>
      input.split('').map((c) => _fullwidthDigits[c] ?? c).join();

  final TrayManager _trayManager = TrayManager.instance;
  final Menu _menu = Menu();
  String _currentTitle = "00:00"; // track current title

  Future<void> initialize() async {
    // 트레이 아이콘 초기화
    await _trayManager.setIcon('assets/timer.png');
    await _trayManager.setToolTip('The Timer');
    // Use fullwidth title for fixed-width digits
    await _trayManager.setTitle(_toFullwidth(_currentTitle));

    // 메뉴 설정
    _menu.items = [
      MenuItem(
        label: 'open',
        onClick: (_) async {
          await windowManager.show();
        },
      ),
      MenuItem(
        label: 'remove Tray Icon',
        onClick: (_) async {
          await removeTrayIcon();
        },
      ),
      MenuItem.separator(),
      MenuItem(
        label: 'exit',
        onClick: (_) async {
          await windowManager.destroy();
        },
      ),
    ];

    await _trayManager.setContextMenu(_menu);

    // 트레이 아이콘 클릭 이벤트 처리
    _trayManager.addListener(this);
  }

  // TrayListener 구현 메서드들
  @override
  void onTrayIconMouseDown() {
    windowManager.show();
  }

  @override
  void onTrayIconRightMouseDown() {
    _trayManager.popUpContextMenu();
  }

  // 트레이 타이틀 업데이트
  Future<void> updateTitle(String title) async {
    _currentTitle = title;
    // Display using fullwidth digits for consistent width
    await _trayManager.setTitle(_toFullwidth(title));
  }

  // 트레이 아이콘만 제거
  Future<void> removeTrayIcon() async {
    _trayManager.removeListener(this);
    await _trayManager.destroy();
  }

  // 앱 종료 시 트레이 정리
  Future<void> destroy() async {
    _trayManager.removeListener(this);
    await _trayManager.destroy();
  }

  @override
  void onTrayIconMouseUp() {
    // 마우스 버튼이 떼졌을 때 아무 동작도 하지 않음
  }

  @override
  void onTrayIconRightMouseUp() {
    // 오른쪽 마우스 버튼이 떼졌을 때 아무 동작도 하지 않음
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    // 메뉴 아이템 클릭은 이미 MenuItem의 onClick 속성에서 처리하므로 여기서는 아무 작업도 하지 않음
  }
}
