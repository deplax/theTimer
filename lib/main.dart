import 'package:flutter/material.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart';
import 'package:provider/provider.dart';

import 'services/notification_service.dart';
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
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: const TimerScreen(),
    );
  }
}
