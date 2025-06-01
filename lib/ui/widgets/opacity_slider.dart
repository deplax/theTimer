import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// 창의 투명도를 조절하는 슬라이더 위젯
class OpacitySlider extends StatefulWidget {
  const OpacitySlider({super.key});

  @override
  State<OpacitySlider> createState() => OpacitySliderState();
}

class OpacitySliderState extends State<OpacitySlider> {
  /// 현재 창의 투명도 값 (0.0 ~ 1.0)
  double _opacity = 1.0;

  @override
  void initState() {
    super.initState();
    _loadCurrentOpacity();
  }

  /// 윈도우 매니저에서 현재 창의 투명도 값을 로드
  Future<void> _loadCurrentOpacity() async {
    try {
      final currentOpacity = await windowManager.getOpacity();
      if (mounted) {
        setState(() => _opacity = currentOpacity);
      }
    } catch (e) {
      debugPrint('투명도 로드 오류: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      child: SliderTheme(
        data: _createSliderTheme(context),
        child: Slider(
          min: 0.2,
          max: 1.0,
          divisions: 8,
          value: _opacity,
          onChanged: _updateOpacity,
        ),
      ),
    );
  }

  /// 슬라이더 테마 설정
  SliderThemeData _createSliderTheme(BuildContext context) {
    return SliderTheme.of(context).copyWith(
      trackHeight: 0.5,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
      activeTrackColor: Colors.white,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.3),
      thumbColor: Colors.white,
      overlayColor: Colors.white.withValues(alpha: 0.2),
    );
  }

  /// 투명도 값을 업데이트하고 창에 적용
  void _updateOpacity(double value) {
    setState(() => _opacity = value);
    windowManager.setOpacity(value);
  }
}
