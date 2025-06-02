import 'dart:math';
import 'dart:ui'; // For FontFeature

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/timer_service.dart';

const double _timerFontScaleFactor = 0.8; // 창 크기에 대한 폰트 크기 비율

class TimerDisplay extends StatelessWidget {
  const TimerDisplay({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TimerService>(
      builder: (context, timerService, child) {
        final String timerText = timerService.getFormattedTime();
        final bool isCompleted = timerService.isCompleted;
        // 반응형 폰트 크기 계산 (창 크기에 비례)
        final size = MediaQuery.of(context).size;
        final fontSize = min(size.width, size.height) * _timerFontScaleFactor;

        // 타이머 완료 시 깜빡임 효과를 위한 애니메이션
        if (isCompleted) {
          return FittedBox(
            fit: BoxFit.scaleDown,
            child: BlinkingTimerText(timerText: timerText),
          );
        }

        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            timerText,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              fontFeatures: [FontFeature.tabularFigures()],
              color: Colors.white,
            ),
          ),
        );
      },
    );
  }
}

class BlinkingTimerText extends StatefulWidget {
  final String timerText;

  const BlinkingTimerText({
    super.key,
    required this.timerText,
  });

  @override
  State<BlinkingTimerText> createState() => _BlinkingTimerTextState();
}

class _BlinkingTimerTextState extends State<BlinkingTimerText>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);

    _opacityAnimation =
        Tween<double>(begin: 0.3, end: 1.0).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 반응형 폰트 크기 계산
    final size = MediaQuery.of(context).size;
    final fontSize = min(size.width, size.height) * _timerFontScaleFactor;

    // Prevent overflow by scaling down if necessary
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: FadeTransition(
        opacity: _opacityAnimation,
        child: Text(
          widget.timerText,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
