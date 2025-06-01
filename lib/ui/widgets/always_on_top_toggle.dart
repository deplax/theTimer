import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../services/timer_service.dart';
import '../../services/window_service.dart';

/// 창을 항상 다른 앱 위에 표시하는 기능을 켜고 끄는 토글 버튼
class AlwaysOnTopToggle extends StatelessWidget {
  const AlwaysOnTopToggle({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TimerService>(
      builder: (context, timerService, _) =>
          _buildToggleButton(context, timerService),
    );
  }

  /// 핀 아이콘 토글 버튼 생성
  Widget _buildToggleButton(BuildContext context, TimerService timerService) {
    final isPinned = timerService.alwaysOnTop;
    final tooltipText =
        isPinned ? 'Always on top (Pinned)' : 'Always on top (Unpinned)';

    // 툴팁 테마 설정
    return TooltipTheme(
      data: TooltipThemeData(
        preferBelow: false,
        // 툴팁이 위에 표시되도록 설정
        verticalOffset: 20,
        // 아이콘으로부터 위쪽으로 20픽셀 떨어지게 설정
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(4),
        ),
        textStyle: const TextStyle(
          color: Colors.white,
          fontSize: 12,
        ),
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      child: IconButton(
        icon: Icon(
          isPinned ? LucideIcons.pin : LucideIcons.pinOff,
          color: Colors.white70,
          size: 18,
        ),
        tooltip: tooltipText,
        padding: const EdgeInsets.all(8),
        constraints: const BoxConstraints(),
        splashRadius: 18,
        onPressed: () => _toggleAlwaysOnTop(context, isPinned),
      ),
    );
  }

  /// 항상 위에 표시 상태 전환 및 window 설정 변경
  void _toggleAlwaysOnTop(BuildContext context, bool currentValue) {
    final newValue = !currentValue;

    // 타이머 서비스 상태 업데이트
    Provider.of<TimerService>(context, listen: false).toggleAlwaysOnTop();

    // 윈도우 실제 설정 변경
    Provider.of<WindowService>(context, listen: false).setAlwaysOnTop(newValue);
  }
}
