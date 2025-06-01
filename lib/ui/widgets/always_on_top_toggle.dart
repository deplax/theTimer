import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/timer_service.dart';
import '../../services/window_service.dart';

class AlwaysOnTopToggle extends StatelessWidget {
  const AlwaysOnTopToggle({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TimerService>(
      builder: (context, timerService, child) {
        final isPinned = timerService.alwaysOnTop;
        return IconButton(
          icon: Icon(
            isPinned ? Icons.push_pin : Icons.push_pin_outlined,
            color: Colors.white70,
          ),
          tooltip:
              isPinned ? 'Always on top (Pinned)' : 'Always on top (Unpinned)',
          onPressed: () {
            final newValue = !isPinned;
            timerService.toggleAlwaysOnTop();
            //창 항상 위 설정 변경
            Provider.of<WindowService>(context, listen: false)
                .setAlwaysOnTop(newValue);
          },
        );
      },
    );
  }
}
