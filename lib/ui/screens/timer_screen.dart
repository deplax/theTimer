import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: timerContainer(),
    );
  }

  Widget timerContainer() {
    return GestureDetector(
      // 드래그 시작 시 창 이동 시작
      onPanStart: (details) {
        windowManager.startDragging();
      },
      child: Container(
        color: Colors.transparent,
        child: Column(
          children: [
            TitleBar(sliderKey: _sliderKey),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
              child: TimerInput(),
            ),
            const Expanded(child: TimerArea()),
          ],
        ),
      ),
    );
  }
}
