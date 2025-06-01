import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../services/timer_service.dart';
import '../widgets/always_on_top_toggle.dart';
import '../widgets/opacity_slider.dart';
import '../widgets/timer_controls.dart';
import '../widgets/timer_display.dart';
import '../widgets/timer_input.dart';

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
        onPanStart: (details) {
          final ctx = _sliderKey.currentContext;
          if (ctx != null) {
            final box = ctx.findRenderObject() as RenderBox;
            final pos = box.localToGlobal(Offset.zero);
            final rect = pos & box.size;
            if (rect.contains(details.globalPosition)) return;
          }
          windowManager.startDragging();
        },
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
                      Container(
                        height: 30,
                        color: Colors.transparent,
                        child: Row(
                          children: [
                            const Spacer(),
                            Container(key: _sliderKey, child: const OpacitySlider()),
                            const SizedBox(width: 8),
                            const AlwaysOnTopToggle(),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 8.0),
                        child: TimerInput(),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            const Positioned(
                              top: 8,
                              right: 8,
                              child: TimerControls(),
                            ),
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                child: const TimerDisplay(),
                              ),
                            ),
                          ],
                        ),
                      ),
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
