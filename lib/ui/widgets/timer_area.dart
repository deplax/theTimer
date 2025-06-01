import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:the_timer/services/timer_service.dart';
import 'timer_display.dart';
import 'timer_controls.dart';

class TimerArea extends StatefulWidget {
  const TimerArea({Key? key}) : super(key: key);

  @override
  _TimerAreaState createState() => _TimerAreaState();
}

class _TimerAreaState extends State<TimerArea> {
  bool _controlsVisible = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _controlsVisible = true),
      onExit: (_) => setState(() => _controlsVisible = false),
      child: Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: const TimerDisplay(),
            ),
          ),
          Positioned(
            bottom: 16,
            left: 0,
            right: 0,
            child: AnimatedOpacity(
              opacity: _controlsVisible ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 200),
              child: const TimerControls(),
            ),
          ),
        ],
      ),
    );
  }
}
