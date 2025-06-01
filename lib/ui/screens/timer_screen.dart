import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:ui';

import '../../services/timer_service.dart';
import '../widgets/always_on_top_toggle.dart';
import '../widgets/timer_controls.dart';
import '../widgets/timer_display.dart';
import '../widgets/timer_input.dart';

class TimerScreen extends StatelessWidget {
  const TimerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Consumer<TimerService>(
        builder: (context, timerService, child) {
          // 맥OS 스타일의 반투명 배경 효과
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                color: Colors.transparent,
                child: Column(
                  children: [
                    // 드래그 가능한 타이틀바 영역
                    GestureDetector(
                      onPanStart: (details) {
                        // 드래그 시작
                      },
                      child: Container(
                        height: 30,
                        color: Colors.transparent,
                        child: Row(
                          children: [
                            // 커스텀 traffic light 버튼 제거
                            const Spacer(),
                            Row(
                              children: [
                                const AlwaysOnTopToggle(),
                              ],
                            ),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    ),

                    // 타이머 입력 영역
                    const Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                      child: TimerInput(),
                    ),

                    // 메인 타이머 영역
                    Expanded(
                      child: Stack(
                        children: [
                          // 타이머 제어 버튼 (오른쪽 상단)
                          const Positioned(
                            top: 8,
                            right: 8,
                            child: TimerControls(),
                          ),

                          // 타이머 표시 (중앙)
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
    );
  }
}
