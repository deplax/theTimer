import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'dart:io';
import 'services/timer_service.dart';
import 'services/storage_service.dart';
import 'ui/screens/timer_screen.dart';
import 'utils/window_utils.dart';
import 'utils/alternative_tray.dart';

void main() async {
  // Flutter 초기화
  WidgetsFlutterBinding.ensureInitialized();
  
  // macOS 윈도우 초기화
  await WindowUtils.initializeWindow();
  
  // 서비스 초기화
  final storageService = StorageService();
  final timerService = TimerService(storageService);
  
  // 시스템 트레이 초기화 (system_tray 패키지에서 오류가 발생하면 대안 사용)
  try {
    await WindowUtils.initializeSystemTray(timerService);
  } catch (e) {
    print('시스템 트레이 초기화 오류: $e');
    // 대체 방법으로 tray_manager 사용
    await AlternativeTrayManager.initialize(timerService);
  }
  
  // 항상 위 설정 적용
  timerService.addListener(() {
    WindowUtils.setAlwaysOnTop(timerService.isAlwaysOnTop);
  });
  
  // 앱 실행
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: timerService),
      ],
      child: const TheTimerApp(),
    ),
  );
  
  // 앱 시작 후 지연시켜 포커스 요청
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    Future.delayed(Duration(milliseconds: 500), () async {
      try {
        await windowManager.show();
        await windowManager.focus();
      } catch (e) {
        print('포커스 요청 오류: $e');
      }
    });
  }
  
  // 키보드 단축키 설정
  SystemChannels.keyEvent.setMessageHandler((message) async {
    // cmd+q 는 기본 처리 (앱 종료)
    return null;
  });
}

class TheTimerApp extends StatelessWidget {
  const TheTimerApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'The Timer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        brightness: Brightness.dark,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: const TimerScreen(),
    );
  }
}
