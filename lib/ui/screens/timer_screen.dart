import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'package:provider/provider.dart';
import '../../services/theme_service.dart';

import '../widgets/timer_area.dart';
import '../widgets/timer_input.dart';
import '../widgets/title_bar.dart';

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key});

  @override
  TimerScreenState createState() => TimerScreenState();
}

class TimerScreenState extends State<TimerScreen> {
  final GlobalKey _sliderKey = GlobalKey();

  // 키 입력 위젯 제어용 키
  final GlobalKey<TimerInputState> _inputKey = GlobalKey<TimerInputState>();

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeService>().isDarkMode;
    return Scaffold(
      backgroundColor: isDark ? Colors.grey[900]!.withValues(alpha: 0.5) : Colors.transparent,
      body: timerContainer(),
    );
  }

  Widget timerContainer() {
    final isDark = context.watch<ThemeService>().isDarkMode;
    return GestureDetector(
      // 드래그 시작 시 창 이동
      onPanStart: (details) => windowManager.startDragging(),
      child: Container(
        color: isDark ? Colors.grey[900]!.withValues(alpha: 0.5) : Colors.transparent,
        child: Column(
          children: [
            TitleBar(sliderKey: _sliderKey),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
              child: TimerInput(key: _inputKey),
            ),
            const Expanded(child: TimerArea()),
          ],
        ),
      ),
    );
  }
}
