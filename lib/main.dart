import 'package:flutter/material.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'services/notification_service.dart';
import 'services/theme_service.dart';
import 'services/timer_service.dart';
import 'services/tray_service.dart';
import 'services/window_service.dart';
import 'ui/screens/timer_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize flutter_acrylic for macOS blur & vibrancy
  await Window.initialize();
  await Window.setEffect(
    effect: WindowEffect.acrylic,
    color: Colors.transparent,
  );

  // 서비스 초기화
  final notificationService = NotificationService();
  await notificationService.initialize();
  final trayService = TrayService();
  final windowService = WindowService();

  await trayService.initialize();
  await windowService.initialize();

  final timerService = TimerService(notificationService, trayService);
  await timerService.loadTimerState();

  final themeService = ThemeService();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<TimerService>(
          create: (_) => timerService,
        ),
        Provider<WindowService>(
          create: (_) => windowService,
          dispose: (_, service) => service.dispose(),
        ),
        ChangeNotifierProvider<ThemeService>(
          create: (_) => themeService,
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'The Timer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: context.watch<ThemeService>().themeMode,
      // 드래그 가능한 루트 위젯 생성
      builder: (context, child) {
        return GestureDetector(
          // 드래그 시작 시 창 이동 시작
          onPanStart: (details) {
            windowManager.startDragging();
          },
          // 전체 화면을 탭했을 때 처리
          onTap: () {
            // 이곳에서는 특정 위젯에 접근할 수 없으므로,
            // TimerScreen에서 처리하도록 함
          },
          // 앱의 나머지 부분도 표시
          child: child!,
        );
      },
      home: const TimerScreen(),
    );
  }
}
