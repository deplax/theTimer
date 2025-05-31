import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/timer_service.dart';

class TimerInput extends StatefulWidget {
  const TimerInput({super.key});

  @override
  State<TimerInput> createState() => _TimerInputState();
}

class _TimerInputState extends State<TimerInput> {
  final TextEditingController _controller = TextEditingController();
  
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      height: 40,
      child: TextField(
        controller: _controller,
        onSubmitted: (value) {
          if (value.isNotEmpty) {
            context.read<TimerService>().startTimer(value);
            _controller.clear();
          }
        },
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: 'HH:MM 또는 1h 30m',
          hintStyle: TextStyle(color: Colors.white70),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.white24,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          suffixIcon: IconButton(
            icon: const Icon(Icons.arrow_forward, color: Colors.white70),
            onPressed: () {
              if (_controller.text.isNotEmpty) {
                context.read<TimerService>().startTimer(_controller.text);
                _controller.clear();
              }
            },
          ),
        ),
      ),
    );
  }
}
