import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/timer_service.dart';

/// 설정 메뉴 버튼: 콜론 깜빡임, 분만 표시 토글
class InputMenuButton extends StatelessWidget {
  const InputMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.read<TimerService>();
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: Colors.white70, size: 18),
      elevation: 4,
      color: Colors.grey[900]?.withOpacity(0.95),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      padding: EdgeInsets.zero,
      onSelected: (key) {
        if (key == 'blink') service.toggleBlinkColon();
        if (key == 'minutes') service.toggleShowOnlyMinutes();
        if (key == 'seconds') service.toggleShowOnlySeconds();
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'blink',
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            const Icon(Icons.flash_on, size: 16, color: Colors.white70),
            const SizedBox(width: 8),
            Text('Blink colon: ${service.blinkColon ? 'On' : 'Off'}',
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ]),
        ),
        PopupMenuItem(
          value: 'minutes',
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            const Icon(Icons.timelapse, size: 16, color: Colors.white70),
            const SizedBox(width: 8),
            Text('Minutes only: ${service.showOnlyMinutes ? 'On' : 'Off'}',
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ]),
        ),
        PopupMenuItem(
          value: 'seconds',
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            const Icon(Icons.timer, size: 16, color: Colors.white70),
            const SizedBox(width: 8),
            Text('Seconds only: ${service.showOnlySeconds ? 'On' : 'Off'}',
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ]),
        ),
      ],
    );
  }
}
