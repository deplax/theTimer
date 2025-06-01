import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

class OpacitySlider extends StatefulWidget {
  const OpacitySlider({Key? key}) : super(key: key);

  @override
  _OpacitySliderState createState() => _OpacitySliderState();
}

class _OpacitySliderState extends State<OpacitySlider> {
  double _opacity = 1.0;

  @override
  void initState() {
    super.initState();
    windowManager.getOpacity().then((value) {
      setState(() => _opacity = value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 0.5,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
          activeTrackColor: Colors.white,
          inactiveTrackColor: Colors.white.withOpacity(0.3),
          thumbColor: Colors.white,
          overlayColor: Colors.white.withOpacity(0.2),
        ),
        child: Slider(
          min: 0.2,
          max: 1.0,
          divisions: 6,
          value: _opacity,
          onChanged: (val) {
            setState(() => _opacity = val);
            windowManager.setOpacity(val);
          },
        ),
      ),
    );
  }
}
