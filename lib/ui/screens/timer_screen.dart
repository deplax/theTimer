import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import '../widgets/timer_display.dart';
import '../widgets/timer_input.dart';
import '../widgets/timer_controls.dart';
import '../../services/timer_service.dart';

class TimerScreen extends StatefulWidget {
  const TimerScreen({Key? key}) : super(key: key);

  @override
  _TimerScreenState createState() => _TimerScreenState();
}

// 키 입력을 쉽게 받기 위한 Shortcuts 위젯
class FocusableShortcuts extends StatelessWidget {
  final Widget child;
  
  const FocusableShortcuts({Key? key, required this.child}) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      canRequestFocus: true,
      skipTraversal: false,
      descendantsAreFocusable: true,
      descendantsAreTraversable: true,
      child: child,
    );
  }
}

class _TimerScreenState extends State<TimerScreen> {
  bool _isTimerCompleted = false;
  
  @override
  Widget build(BuildContext context) {
    return Consumer<TimerService>(
      builder: (context, timerService, child) {
        final timer = timerService.timer;
        
        // 타이머 완료 상태 체크
        if (timer.isCompleted && timer.isRunning) {
          _isTimerCompleted = true;
        } else {
          _isTimerCompleted = false;
        }
        
        return FocusableShortcuts(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Scaffold(
              backgroundColor: Colors.black.withOpacity(0.7),
            body: Container(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  // 상단 드래그 영역 (앱 이동용)
                  // 창을 드래그 할 수 있는 영역 (DragToMoveArea 대신 GestureDetector 사용)
                  GestureDetector(
                    onPanStart: (_) {
                      try {
                        windowManager.startDragging();
                      } catch (e) {
                        print('창 드래그 시작 오류: $e');
                      }
                    },
                    child: Container(
                      height: 20,
                      width: double.infinity,
                      color: Colors.transparent,
                    ),
                  ),
                  SizedBox(height: 8),
                  
                  // 상단 입력 및 제어 영역
                  TimerInput(),
                  SizedBox(height: 20),
                    
                    // 메인 영역
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Stack(
                          children: [
                            // 타이머 컨트롤 버튼 (우측 상단)
                            Positioned(
                              top: 16,
                              right: 16,
                              child: TimerControls(),
                            ),
                            
                            // 타이머 디스플레이 (중앙)
                            Center(
                              child: Padding(
                                padding: EdgeInsets.all(32),
                                child: AnimatedSwitcher(
                                  duration: Duration(milliseconds: 300),
                                  child: TimerDisplay(
                                    key: ValueKey(_isTimerCompleted),
                                    isCompleted: _isTimerCompleted,
                                  ),
                                ),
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
          ),
        );
      },
    );
  }
}
