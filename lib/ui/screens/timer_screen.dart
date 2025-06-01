import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../services/timer_service.dart';
import '../widgets/title_bar.dart';
import '../widgets/timer_input.dart';
import '../widgets/timer_area.dart';

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key});

  @override
  _TimerScreenState createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  final GlobalKey _sliderKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.deferToChild,
        onTap: () => windowManager.focus(),
        child: Consumer<TimerService>(
          builder: (context, timerService, child) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  color: Colors.transparent,
                  child: Column(
                    children: [
                      TitleBar(sliderKey: _sliderKey),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 2.0),
                        child: const TimerInput(),
                      ),
                      const Expanded(child: TimerArea()),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
