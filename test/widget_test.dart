// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:the_timer/main.dart';
import 'package:the_timer/services/timer_service.dart';
import 'package:the_timer/services/storage_service.dart';

void main() {
  testWidgets('TimerApp 기본 구조 테스트', (WidgetTester tester) async {
    // 스토리지 서비스 모킹
    final storageService = StorageService();
    final timerService = TimerService(storageService);
    
    // 앱 빌드
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: timerService),
        ],
        child: const TheTimerApp(),
      ),
    );
    
    // 기본 UI 요소 확인
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
