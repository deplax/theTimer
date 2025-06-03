import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../services/timer_service.dart';
import '../../utils/keyboard_mapping.dart';
import '../../utils/time_parser.dart';

// 창 포커스 리스너
class _WindowFocusListener with WindowListener {
  final FocusNode focusNode;

  _WindowFocusListener(this.focusNode);

  @override
  void onWindowFocus() {
    // 창이 포커스를 받으면 입력창에 포커스
    Future.delayed(const Duration(milliseconds: 100), () {
      focusNode.requestFocus();
    });
  }
}

class TimerInput extends StatefulWidget {
  const TimerInput({super.key});

  @override
  State<TimerInput> createState() => TimerInputState();
}

class TimerInputState extends State<TimerInput> {
  final TextEditingController _controller = TextEditingController();
  late FocusNode _focusNode;
  final GlobalKey<TooltipState> _tooltipKey = GlobalKey<TooltipState>();
  bool _showErrorTooltip = false;

  /// 외부에서 호출할 수 있는 포커스 요청 메서드 추가
  void focusInput() {
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(
      onKeyEvent: (node, event) {
        // ESC 키 감지
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          // ESC 키가 눌리면 입력 전체 초기화
          _controller.clear();
          // 포커스 유지
          _focusNode.requestFocus();
          return KeyEventResult.handled;
        }
        // Enter 키 감지
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.enter) {
          String value = _controller.text;
          if (value.isNotEmpty) {
            // 파싱 불가 시 툴팁 표시
            if (TimeParser.parseTimeToDateTime(value) == null &&
                TimeParser.parseDurationString(value) == null) {
              setState(() {
                _showErrorTooltip = true;
              });
              Future.delayed(const Duration(seconds: 2), () {
                setState(() {
                  _showErrorTooltip = false;
                });
              });
              _tooltipKey.currentState?.ensureTooltipVisible();
              return KeyEventResult.handled;
            }
            // 한글로 입력된 경우 영어로 변환 시도
            bool containsKorean = false;
            for (int i = 0; i < value.length; i++) {
              if (KeyboardMapping.isKoreanChar(value[i])) {
                containsKorean = true;
                break;
              }
            }

            if (containsKorean) {
              String englishConverted =
                  KeyboardMapping.convertKoreanToEnglish(value);
              if (englishConverted.isNotEmpty) {
                value = englishConverted;
                print('한글 변환(Enter): $value -> $englishConverted');
              }
            }
            // 처리된 값으로 타이머 시작
            context.read<TimerService>().startTimer(value);
            _controller.clear();
          }
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );

    // 창이 활성화되면 자동으로 포커스
    windowManager.addListener(_WindowFocusListener(_focusNode));
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // 드래그 시작 시 창 이동 시작 - 텍스트 필드에서도 드래그 가능하게
      onPanStart: (details) {
        windowManager.startDragging();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        height: 36,
        child: Builder(
          builder: (context) {
            Widget textField = TextField(
              focusNode: _focusNode,
              autofocus: true,
              controller: _controller,
              onSubmitted: (value) {
                if (value.isNotEmpty) {
                  if (TimeParser.parseTimeToDateTime(value) == null &&
                      TimeParser.parseDurationString(value) == null) {
                    setState(() {
                      _showErrorTooltip = true;
                    });
                    Future.delayed(const Duration(seconds: 2), () {
                      setState(() {
                        _showErrorTooltip = false;
                      });
                    });
                    _tooltipKey.currentState?.ensureTooltipVisible();
                    return;
                  }
                  // 입력이 한글인 경우 영어로 변환 시도
                  String processedValue = value;

                  // 더 정확한 한글 감지 로직 사용
                  bool containsKorean = false;
                  for (int i = 0; i < value.length; i++) {
                    if (KeyboardMapping.isKoreanChar(value[i])) {
                      containsKorean = true;
                      break;
                    }
                  }

                  if (containsKorean) {
                    String englishConverted =
                        KeyboardMapping.convertKoreanToEnglish(value);
                    if (englishConverted.isNotEmpty) {
                      processedValue = englishConverted;
                      print('한글 변환: $value -> $processedValue');
                    }
                  }
                  // 타이머 시작
                  context.read<TimerService>().startTimer(processedValue);
                  _controller.clear();
                }
              },
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'hh:mm or 1h 30m',
                hintStyle: TextStyle(color: Colors.white54),
                border: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white54),
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white54),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white),
                ),
                contentPadding: EdgeInsets.only(top: 8, bottom: 4),
              ),
            );
            // Arrow submit button
            Widget arrowButton = IconButton(
              icon: const Icon(Icons.arrow_forward, color: Colors.white54, size: 20),
              onPressed: () {
                final value = _controller.text;
                if (value.isNotEmpty) {
                  if (TimeParser.parseTimeToDateTime(value) == null &&
                      TimeParser.parseDurationString(value) == null) {
                    setState(() { _showErrorTooltip = true; });
                    Future.delayed(const Duration(seconds: 2), () { setState(() { _showErrorTooltip = false; }); });
                    _tooltipKey.currentState?.ensureTooltipVisible();
                  } else {
                    context.read<TimerService>().startTimer(value);
                    _controller.clear();
                  }
                }
              },
            );
            // Settings menu button
            Widget menuButton = PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.white54, size: 20),
              color: Colors.grey[800],
              onSelected: (key) {
                final service = context.read<TimerService>();
                if (key == 'blink') service.toggleBlinkColon();
                if (key == 'minutes') service.toggleShowOnlyMinutes();
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'blink', child: Text('콜론 깜빡임: ' + (context.read<TimerService>().blinkColon ? 'On' : 'Off'), style: const TextStyle(color: Colors.white))),
                PopupMenuItem(value: 'minutes', child: Text('분만 표시: ' + (context.read<TimerService>().showOnlyMinutes ? 'On' : 'Off'), style: const TextStyle(color: Colors.white))),
              ],
            );
            Widget field = Row(
              children: [
                Expanded(child: textField),
                arrowButton,
                menuButton,
              ],
            );
            if (_showErrorTooltip) {
              return Tooltip(key: _tooltipKey, triggerMode: TooltipTriggerMode.manual, message: '유효한 형식: hh:mm 또는 1h 30m', child: field);
            }
            return field;
          },
        ),
      ),
    );
  }
}
