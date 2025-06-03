import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/timer_service.dart';
import '../../services/theme_service.dart';

const double _timerFontScaleFactor = 0.8; // 창 크기에 대한 폰트 크기 비율

class TimerDisplay extends StatelessWidget {
  const TimerDisplay({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<TimerService>(
      builder: (context, timerService, child) {
        final bool isCompleted = timerService.isCompleted;
        final bool blinkColon = timerService.blinkColon;
        final bool showOnlyMinutes = timerService.showOnlyMinutes;
        final bool showOnlySeconds = timerService.showOnlySeconds;
        final Duration? remaining = timerService.getRemainingDuration();
        // display text based on minute-only setting
        String displayText;
        // 초 단위만 표시
        if (showOnlySeconds) {
          final secs = remaining != null ? remaining.inSeconds : 0;
          displayText = secs.toString().padLeft(2, '0');
        } else if (showOnlyMinutes) {
          final minutes = remaining != null ? remaining.inMinutes : 0;
          displayText = minutes.toString().padLeft(2, '0');
        } else {
          displayText = timerService.getFormattedTime();
        }

        // 반응형 폰트 크기 계산 (창 크기에 비례)
        final size = MediaQuery.of(context).size;
        final fontSize = min(size.width, size.height) * _timerFontScaleFactor;
        final isDark = context.watch<ThemeService>().isDarkMode;
        final displayColor = isDark ? Colors.white.withAlpha((0.7 * 255).round()) : Colors.white;

        // Seconds only should bypass blinkColon
        if (showOnlySeconds) {
          return FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              displayText,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.bold,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: displayColor,
              ),
            ),
          );
        }

        // 완료 시 전체 깜빡임
        if (isCompleted) {
          return FittedBox(
            fit: BoxFit.scaleDown,
            child: BlinkingTimerText(timerText: displayText),
          );
        }
        // 콜론 깜빡임 옵션 (타이머 실행 중일 때만)
        if (blinkColon && !showOnlyMinutes && timerService.isRunning) {
          return BlinkColonText(
            text: displayText,
            fontSize: fontSize,
            color: displayColor,
          );
        }

        // 기본 표시
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            displayText,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: displayColor,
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
        child: Builder(
          builder: (context) {
            final isDark2 = Provider.of<ThemeService>(context).isDarkMode;
            final blinkColor = isDark2 ? Colors.white.withAlpha((0.7 * 255).round()) : Colors.white;
            return Text(
              widget.timerText,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.bold,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: blinkColor,
              ),
            );
          },
        ),
      ),
    );
  }
}

// 콜론만 페이드 인/아웃으로 깜빡이는 텍스트 위젯
class BlinkColonText extends StatefulWidget {
  final String text;
  final double fontSize;
  final Color color;

  const BlinkColonText(
      {super.key,
      required this.text,
      required this.fontSize,
      required this.color});

  @override
  State<BlinkColonText> createState() => _BlinkColonTextState();
}

// State for BlinkColonText to animate colon fade
class _BlinkColonTextState extends State<BlinkColonText>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parts = widget.text.split(':');
    final baseStyle = TextStyle(
      fontSize: widget.fontSize,
      fontWeight: FontWeight.bold,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: widget.color,
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final opacity = _controller.value;
          if (parts.length == 2) {
            return Text.rich(
              TextSpan(
                style: baseStyle,
                children: [
                  TextSpan(text: parts[0]),
                  TextSpan(
                    text: ':',
                    style: baseStyle.copyWith(
                      color: widget.color.withAlpha((opacity * 255).round()),
                    ),
                  ),
                  TextSpan(text: parts[1]),
                ],
              ),
            );
          }
          return Text(widget.text, style: baseStyle);
        },
      ),
    );
  }
}
