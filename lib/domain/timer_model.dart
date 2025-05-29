class TimerModel {
  DateTime? endTime;
  Duration? duration;
  bool isRunning;
  bool isPaused;
  
  TimerModel({
    this.endTime,
    this.duration,
    this.isRunning = false,
    this.isPaused = false,
  });
  
  // 남은 시간 계산
  Duration get remainingTime {
    if (endTime == null) return Duration.zero;
    final now = DateTime.now();
    if (now.isAfter(endTime!)) return Duration.zero;
    return endTime!.difference(now);
  }
  
  // 타이머가 완료되었는지 확인
  bool get isCompleted {
    return endTime != null && DateTime.now().isAfter(endTime!);
  }
  
  // JSON 직렬화
  Map<String, dynamic> toJson() {
    return {
      'endTime': endTime?.millisecondsSinceEpoch,
      'duration': duration?.inSeconds,
      'isRunning': isRunning,
      'isPaused': isPaused,
    };
  }
  
  // JSON 역직렬화
  factory TimerModel.fromJson(Map<String, dynamic> json) {
    return TimerModel(
      endTime: json['endTime'] != null 
          ? DateTime.fromMillisecondsSinceEpoch(json['endTime']) 
          : null,
      duration: json['duration'] != null 
          ? Duration(seconds: json['duration']) 
          : null,
      isRunning: json['isRunning'] ?? false,
      isPaused: json['isPaused'] ?? false,
    );
  }
  
  // 타이머 설정
  void setTimer(Duration duration) {
    this.duration = duration;
    endTime = DateTime.now().add(duration);
    isRunning = true;
    isPaused = false;
  }
  
  // 타이머 일시정지
  void pause() {
    if (isRunning && !isPaused) {
      duration = remainingTime;
      isPaused = true;
      isRunning = false;
    }
  }
  
  // 타이머 재개
  void resume() {
    if (isPaused && duration != null) {
      endTime = DateTime.now().add(duration!);
      isPaused = false;
      isRunning = true;
    }
  }
  
  // 타이머 리셋
  void reset() {
    endTime = null;
    duration = null;
    isRunning = false;
    isPaused = false;
  }
}
