class TimerModel {
  DateTime? targetTime;
  Duration? duration;
  bool isRunning;
  bool isPaused;
  bool isCompleted;

  TimerModel({
    this.targetTime,
    this.duration,
    this.isRunning = false,
    this.isPaused = false,
    this.isCompleted = false,
  });

  bool get hasTimer => targetTime != null || duration != null;

  Map<String, dynamic> toJson() {
    return {
      'targetTime': targetTime?.millisecondsSinceEpoch,
      'duration': duration?.inSeconds,
      'isRunning': isRunning,
      'isPaused': isPaused,
      'isCompleted': isCompleted,
    };
  }

  factory TimerModel.fromJson(Map<String, dynamic> json) {
    return TimerModel(
      targetTime: json['targetTime'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['targetTime'])
          : null,
      duration: json['duration'] != null
          ? Duration(seconds: json['duration'])
          : null,
      isRunning: json['isRunning'] ?? false,
      isPaused: json['isPaused'] ?? false,
      isCompleted: json['isCompleted'] ?? false,
    );
  }

  // 남은 시간 계산
  Duration? getRemainingDuration() {
    if (targetTime != null) {
      final now = DateTime.now();
      if (targetTime!.isAfter(now)) {
        return targetTime!.difference(now);
      } else {
        return Duration.zero;
      }
    } else if (duration != null) {
      return duration;
    }
    return null;
  }
}
