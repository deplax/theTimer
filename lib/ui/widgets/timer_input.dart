import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../services/timer_service.dart';
import '../../utils/keyboard_mapping.dart';
import '../../utils/time_parser.dart';
import 'input_menu_button.dart';

class TimerInput extends StatefulWidget {
  const TimerInput({super.key});

  @override
  State<TimerInput> createState() => TimerInputState();
}

class TimerInputState extends State<TimerInput> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _tooltipKey = GlobalKey<TooltipState>();
  bool _showError = false;

  @override
  void initState() {
    super.initState();
    _setupWindowFocus();
    _focusNode.onKeyEvent = _handleKeyEvent;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  // ----------------------
  // 초기화 로직 분리
  // ----------------------
  void _setupWindowFocus() {
    final listener = _WindowFocusListener(_focusNode);
    windowManager.addListener(listener);
  }

  // ----------------------
  // 키 이벤트 핸들러
  // ----------------------
  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    switch (event.logicalKey.keyLabel) {
      case 'Escape':
        _clearInput();
        return KeyEventResult.handled;

      case 'Enter':
        _submit(_controller.text);
        return KeyEventResult.handled;

      default:
        return KeyEventResult.ignored;
    }
  }

  // ----------------------
  // 입력 클리어
  // ----------------------
  void _clearInput() {
    _controller.clear();
    _focusNode.requestFocus();
    _hideError();
  }

  // ----------------------
  // 값 제출
  // ----------------------
  void _submit(String raw) {
    if (raw.isEmpty) return;

    final processed = _normalize(raw);
    if (!_isValid(processed)) {
      _showErrorTooltip();
      return;
    }

    context.read<TimerService>().startTimer(processed);
    _controller.clear();
    _hideError();
  }

  // ----------------------
  // 한글 → 영문 매핑
  // ----------------------
  String _normalize(String text) {
    if (!text.runes
        .any((r) => KeyboardMapping.isKoreanChar(String.fromCharCode(r))))
      return text;

    return KeyboardMapping.convertKoreanToEnglish(text).ifEmpty(text);
  }

  // ----------------------
  // 파싱 유효성 검사
  // ----------------------
  bool _isValid(String text) =>
      TimeParser.parseTimeToDateTime(text) != null ||
      TimeParser.parseDurationString(text) != null;

  // ----------------------
  // 에러 토글
  // ----------------------
  void _showErrorTooltip() {
    setState(() => _showError = true);
    _tooltipKey.currentState?.ensureTooltipVisible();
    Future.delayed(const Duration(seconds: 2), _hideError);
  }

  void _hideError() {
    if (mounted) setState(() => _showError = false);
  }

  // ----------------------
  // 빌드
  // ----------------------
  @override
  Widget build(BuildContext context) {
    final row = Row(
      children: [
        Expanded(child: _buildTextField()),
        _buildArrowButton(),
        const InputMenuButton(),
      ],
    );

    return GestureDetector(
      onPanStart: (_) => windowManager.startDragging(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        height: 36,
        child: _showError
            ? Tooltip(
                key: _tooltipKey,
                message: '유효한 형식: hh:mm 또는 1h 30m',
                triggerMode: TooltipTriggerMode.manual,
                child: row,
              )
            : row,
      ),
    );
  }

  // ----------------------
  // 위젯 빌더
  // ----------------------
  Widget _buildTextField() {
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      autofocus: true,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(_controller.text),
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
  }

  Widget _buildArrowButton() {
    return IconButton(
      icon: const Icon(Icons.arrow_forward, color: Colors.white54, size: 20),
      onPressed: () => _submit(_controller.text),
    );
  }
}

/// 창 포커스 받을 때 입력창에 포커스 주는 리스너
class _WindowFocusListener with WindowListener {
  final FocusNode focusNode;

  _WindowFocusListener(this.focusNode);

  @override
  void onWindowFocus() {
    Future.microtask(() => focusNode.requestFocus());
  }
}

extension _StringX on String {
  bool get isEmpty => trim().isEmpty;

  String ifEmpty(String alt) => isEmpty ? alt : this;
}
