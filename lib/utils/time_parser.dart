class TimeParser {
  // HH:MM 형식을 DateTime으로 변환
  static DateTime? parseTimeToDateTime(String timeString) {
    try {
      final timeRegex = RegExp(r'^(\d{1,2}):(\d{2})$');
      final match = timeRegex.firstMatch(timeString);
      
      if (match != null) {
        final hours = int.parse(match.group(1)!);
        final minutes = int.parse(match.group(2)!);
        
        if (hours >= 0 && hours < 24 && minutes >= 0 && minutes < 60) {
          final now = DateTime.now();
          var targetTime = DateTime(now.year, now.month, now.day, hours, minutes);
          
          // 이미 지난 시간이면 다음 날로 설정
          if (targetTime.isBefore(now)) {
            targetTime = targetTime.add(const Duration(days: 1));
          }

          return targetTime;
        }
      }
    } catch (e) {
      // Error logging removed
    }
    
    return null;
  }
  
  // 1h 30m 같은 형식을 Duration으로 변환
  static Duration? parseDurationString(String durationString) {
    try {
      final durationRegex = RegExp(r'(?:(\d+)h)?\s*(?:(\d+)m)?\s*(?:(\d+)s)?');
      final match = durationRegex.firstMatch(durationString);
      
      if (match != null) {
        final hours = match.group(1) != null ? int.parse(match.group(1)!) : 0;
        final minutes = match.group(2) != null ? int.parse(match.group(2)!) : 0;
        final seconds = match.group(3) != null ? int.parse(match.group(3)!) : 0;
        
        if (hours > 0 || minutes > 0 || seconds > 0) {
          final result = Duration(
            hours: hours,
            minutes: minutes,
            seconds: seconds,
          );
          // Debug log removed
          return result;
        }
      }
    } catch (e) {
      // Error logging removed
    }
    
    return null;
  }
}
