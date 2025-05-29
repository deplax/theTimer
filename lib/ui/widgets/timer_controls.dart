import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/timer_service.dart';

class TimerControls extends StatelessWidget {
  const TimerControls({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Consumer<TimerService>(
      builder: (context, timerService, child) {
        final timer = timerService.timer;
        final hasTimer = timer.endTime != null;
        
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasTimer) ...[
              IconButton(
                icon: Icon(
                  timer.isRunning && !timer.isPaused
                      ? Icons.pause
                      : Icons.play_arrow,
                  color: Colors.white,
                ),
                onPressed: () => timerService.toggleTimer(),
                tooltip: timer.isRunning && !timer.isPaused ? '일시정지' : '시작',
              ),
              SizedBox(width: 8),
              IconButton(
                icon: Icon(Icons.delete_outline, color: Colors.white),
                onPressed: () => timerService.resetTimer(),
                tooltip: '타이머 삭제',
              ),
            ],
          ],
        );
      },
    );
  }
}
