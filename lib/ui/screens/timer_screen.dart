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
  bool _controlsVisible = false;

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
                            horizontal: 16.0, vertical: 2.0),
                        child: TimerInput(),
                      ),
                      Expanded(
                        child: MouseRegion(
                          onEnter: (_) => setState(() => _controlsVisible = true),
                          onExit: (_) => setState(() => _controlsVisible = false),
                          child: Stack(
                            children: [
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  child: const TimerDisplay(),
                                ),
                              ),
                              Positioned(
                                bottom: 16,
                                left: 0,
                                right: 0,
                                child: AnimatedOpacity(
                                  opacity: _controlsVisible ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 200),
                                  child: TimerControls(),
                                ),
                              ),
                            ],
                          ),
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
