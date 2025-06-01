import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/timer_service.dart';

class TimerControls extends StatelessWidget {
  const TimerControls({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TimerService>(
      builder: (context, timerService, child) {
        if (!timerService.hasTimer) {
          return const SizedBox.shrink();
        }
        
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 일시정지/재개 버튼
            IconButton(
              icon: Icon(
                timerService.isPaused ? Icons.play_arrow : Icons.pause,
                color: Colors.white70,
              ),
              onPressed: () {
                timerService.togglePause();
              },
            ),
            // 삭제 버튼
            IconButton(
              icon: const Icon(
                Icons.delete,
                color: Colors.white70,
              ),
              onPressed: () {
                timerService.deleteTimer();
              },
            ),
          ],
        );
      },
    );
  }
}
