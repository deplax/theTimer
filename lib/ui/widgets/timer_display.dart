import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/timer_service.dart';

class TimerDisplay extends StatelessWidget {
  final bool isCompleted;
  
  const TimerDisplay({Key? key, this.isCompleted = false}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Consumer<TimerService>(
      builder: (context, timerService, child) {
        final timer = timerService.timer;
        final remaining = timer.remainingTime;
        
        // 시간 포맷팅
        final hours = remaining.inHours.toString().padLeft(2, '0');
        final minutes = (remaining.inMinutes % 60).toString().padLeft(2, '0');
        
        return AnimatedContainer(
          duration: Duration(milliseconds: 500),
          decoration: BoxDecoration(
            color: isCompleted 
                ? Colors.red.withOpacity(0.3) 
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: FittedBox(
            fit: BoxFit.contain,
            child: Text(
              '$hours:$minutes',
              style: TextStyle(
                fontSize: 120,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        );
      },
    );
  }
}
