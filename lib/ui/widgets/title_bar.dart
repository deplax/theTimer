import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../services/timer_service.dart';
import 'always_on_top_toggle.dart';
import 'opacity_slider.dart';
import 'dark_mode_toggle.dart';

class TitleBar extends StatelessWidget {
  final GlobalKey sliderKey;

  const TitleBar({required this.sliderKey, super.key});

  @override
  Widget build(BuildContext context) {
    // Drag window when dragging on title bar only
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => windowManager.startDragging(),
      child: Container(
        height: 30,
        color: Colors.transparent,
        child: Consumer<TimerService>(
          builder: (context, timerService, child) {
            return Row(
              children: [
                const Spacer(),
                Container(key: sliderKey, child: const OpacitySlider()),
                const DarkModeToggle(),
                const AlwaysOnTopToggle(),
                const SizedBox(width: 8),
              ],
            );
          },
        ),
      ),
    );
  }
}
