import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import '../../services/timer_service.dart';

class TimerInput extends StatefulWidget {
  const TimerInput({Key? key}) : super(key: key);

  @override
  _TimerInputState createState() => _TimerInputState();
}

class _TimerInputState extends State<TimerInput> {
  final _textController = TextEditingController();
  final _focusNode = FocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    
    _focusNode.addListener(() async {
      final has = _focusNode.hasFocus;
      setState(() => _isFocused = has);
      print('포커스? $has');
      
      if (has && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
        // OS 레벨로도 포커스 요청
        await windowManager.focus();
        print('OS 포커스 요청');
      }
    });
    
    // 위젯이 생성된 후 자동으로 포커스 요청
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 500), () async {
        if (mounted) {
          FocusScope.of(context).requestFocus(_focusNode);
          if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
            await windowManager.focus();
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submitTimer() {
    final input = _textController.text.trim();
    if (input.isNotEmpty) {
      final timerService = Provider.of<TimerService>(context, listen: false);
      timerService.setTimerFromInput(input).then((success) {
        if (success) {
          _textController.clear();
        } else {
          // 입력 형식이 잘못된 경우
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('올바른 형식으로 입력해주세요 (예: 1:30, 30m, 1h 30m)'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: _textController,
            focusNode: _focusNode,
            autofocus: true,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: 'hh:mm 또는 1h 30m',
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
              filled: true,
              fillColor: _isFocused
                  ? Colors.white.withOpacity(0.2)
                  : Colors.white.withOpacity(0.1),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              suffixIcon: _textController.text.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.clear, color: Colors.white70),
                      onPressed: () {
                        _textController.clear();
                        FocusScope.of(context).requestFocus(_focusNode);
                      },
                    )
                  : null,
            ),
            style: TextStyle(color: Colors.white),
            onTap: () async {
              print('텍스트 필드 탭됨');
              // Flutter 포커스 & OS 포커스
              FocusScope.of(context).requestFocus(_focusNode);
              if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
                await windowManager.focus();
              }
            },
            onChanged: (v) {
              print('onChanged: $v');
              setState(() {});  // suffixIcon 갱신
            },
            onFieldSubmitted: (_) => _submitTimer(),
          ),
        ),
        SizedBox(width: 8),
        Consumer<TimerService>(
          builder: (_, timerService, __) => IconButton(
            icon: Icon(
              timerService.isAlwaysOnTop
                  ? Icons.push_pin
                  : Icons.push_pin_outlined,
              color: Colors.white,
            ),
            onPressed: () => timerService.toggleAlwaysOnTop(),
            tooltip: '항상 위에 표시',
          ),
        ),
      ],
    );
  }
}
