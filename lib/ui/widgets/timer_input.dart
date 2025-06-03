import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../services/timer_service.dart';

class TimerInput extends StatefulWidget {
  const TimerInput({super.key});

  @override
  State<TimerInput> createState() => _TimerInputState();
}

class _TimerInputState extends State<TimerInput> {
  final TextEditingController _controller = TextEditingController();
  late FocusNode _focusNode;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: (_) {
        windowManager.focus();
        FocusScope.of(context).requestFocus(_focusNode);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        height: 36,
        child: TextField(
          focusNode: _focusNode,
          autofocus: true,
          controller: _controller,
          onSubmitted: (value) {
            if (value.isNotEmpty) {
              context.read<TimerService>().startTimer(value);
              _controller.clear();
            }
          },
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: InputDecoration(
            hintText: 'HH:mm or 1h 30m',
            hintStyle: const TextStyle(color: Colors.white54),
            border: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white54),
            ),
            enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white54),
            ),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white),
            ),
            contentPadding: const EdgeInsets.only(top: 8, bottom: 4),
            suffixIcon: IconButton(
              icon: const Icon(Icons.arrow_forward,
                  color: Colors.white54, size: 20),
              onPressed: () {
                if (_controller.text.isNotEmpty) {
                  context.read<TimerService>().startTimer(_controller.text);
                  _controller.clear();
                }
              },
            ),
          ),
        ),
      ),
    );
  }
}
