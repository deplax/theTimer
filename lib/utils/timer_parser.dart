class TimerParser {
  // 문자열 입력을 파싱하여 Duration으로 변환
  static Duration? parse(String input) {
    input = input.trim().toLowerCase();
    
    // hh:mm 형식 확인 (예: 14:30)
    if (input.contains(':')) {
      return _parseTimeFormat(input);
    }
    
    // 시간 단위 형식 확인 (예: 1h 30m, 45s)
    return _parseUnitFormat(input);
  }
  
  // hh:mm 형식 파싱
  static Duration? _parseTimeFormat(String input) {
    final parts = input.split(':');
    if (parts.length != 2) return null;
    
    try {
      int hours = int.parse(parts[0]);
      int minutes = int.parse(parts[1]);
      
      // 입력된 시간이 현재 시간보다 이전이면 다음 날로 계산
      final now = DateTime.now();
      var targetTime = DateTime(
        now.year, now.month, now.day, hours, minutes
      );
      
      // 이미 지난 시간이면 다음 날로 설정
      if (targetTime.isBefore(now)) {
        targetTime = targetTime.add(Duration(days: 1));
      }
      
      return targetTime.difference(now);
    } catch (e) {
      return null;
    }
  }
  
  // 단위 형식 파싱 (1h 30m, 45s 등)
  static Duration? _parseUnitFormat(String input) {
    // 정규식으로 시간 단위 추출
    final hourRegex = RegExp(r'(\d+)h');
    final minuteRegex = RegExp(r'(\d+)m');
    final secondRegex = RegExp(r'(\d+)s');
    
    int hours = 0;
    int minutes = 0;
    int seconds = 0;
    
    // 시간 추출
    final hourMatch = hourRegex.firstMatch(input);
    if (hourMatch != null) {
      hours = int.parse(hourMatch.group(1)!);
    }
    
    // 분 추출
    final minuteMatch = minuteRegex.firstMatch(input);
    if (minuteMatch != null) {
      minutes = int.parse(minuteMatch.group(1)!);
    }
    
    // 초 추출
    final secondMatch = secondRegex.firstMatch(input);
    if (secondMatch != null) {
      seconds = int.parse(secondMatch.group(1)!);
    }
    
    // 어떤 단위도 찾지 못한 경우
    if (hours == 0 && minutes == 0 && seconds == 0) {
      // 숫자만 입력된 경우 분으로 처리
      final numberOnly = RegExp(r'^(\d+)$');
      final numberMatch = numberOnly.firstMatch(input);
      if (numberMatch != null) {
        minutes = int.parse(numberMatch.group(1)!);
      } else {
        return null;
      }
    }
    
    return Duration(
      hours: hours,
      minutes: minutes,
      seconds: seconds,
    );
  }
  
  // 시간을 표시용 문자열로 변환 (hh:mm 형식)
  static String formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    
    return '$hours:$minutes';
  }
  
  // 시간을 시스템 트레이용 문자열로 변환 (mm:ss 형식)
  static String formatDurationForTray(Duration duration) {
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    
    return '$minutes:$seconds';
  }
}
