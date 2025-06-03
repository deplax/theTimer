/// 한글-영어 키보드 매핑 유틸리티
class KeyboardMapping {
  // 한글 자모음에 대응하는 영어 키
  static const Map<String, String> koreanToEnglish = {
    'ㄱ': 'r', 'ㄲ': 'R', 'ㄴ': 's', 'ㄷ': 'e', 'ㄸ': 'E',
    'ㄹ': 'f', 'ㅁ': 'a', 'ㅂ': 'q', 'ㅃ': 'Q', 'ㅅ': 't',
    'ㅆ': 'T', 'ㅇ': 'd', 'ㅈ': 'w', 'ㅉ': 'W', 'ㅊ': 'c',
    'ㅋ': 'z', 'ㅌ': 'x', 'ㅍ': 'v', 'ㅎ': 'g',
    'ㅏ': 'k', 'ㅐ': 'o', 'ㅑ': 'i', 'ㅒ': 'O', 'ㅓ': 'j',
    'ㅔ': 'p', 'ㅕ': 'u', 'ㅖ': 'P', 'ㅗ': 'h', 'ㅘ': 'hk',
    'ㅙ': 'ho', 'ㅚ': 'hl', 'ㅛ': 'y', 'ㅜ': 'n', 'ㅝ': 'nj',
    'ㅞ': 'np', 'ㅟ': 'nl', 'ㅠ': 'b', 'ㅡ': 'm', 'ㅢ': 'ml',
    'ㅣ': 'l'
  };

  // 영어 키에 대응하는 한글 자모음
  static const Map<String, String> englishToKorean = {
    'r': 'ㄱ', 'R': 'ㄲ', 's': 'ㄴ', 'e': 'ㄷ', 'E': 'ㄸ',
    'f': 'ㄹ', 'a': 'ㅁ', 'q': 'ㅂ', 'Q': 'ㅃ', 't': 'ㅅ',
    'T': 'ㅆ', 'd': 'ㅇ', 'w': 'ㅈ', 'W': 'ㅉ', 'c': 'ㅊ',
    'z': 'ㅋ', 'x': 'ㅌ', 'v': 'ㅍ', 'g': 'ㅎ',
    'k': 'ㅏ', 'o': 'ㅐ', 'i': 'ㅑ', 'O': 'ㅒ', 'j': 'ㅓ',
    'p': 'ㅔ', 'u': 'ㅕ', 'P': 'ㅖ', 'h': 'ㅗ', 'y': 'ㅛ',
    'n': 'ㅜ', 'b': 'ㅠ', 'm': 'ㅡ', 'l': 'ㅣ'
  };

  /// 한글 입력을 영어로 변환
  static String convertKoreanToEnglish(String input) {
    String result = '';
    for (int i = 0; i < input.length; i++) {
      String char = input[i];
      if (koreanToEnglish.containsKey(char)) {
        result += koreanToEnglish[char]!;
      } else {
        result += char;
      }
    }
    return result;
  }

  /// 영어 입력을 한글로 변환
  static String convertEnglishToKorean(String input) {
    String result = '';
    for (int i = 0; i < input.length; i++) {
      String char = input[i];
      if (englishToKorean.containsKey(char)) {
        result += englishToKorean[char]!;
      } else {
        result += char;
      }
    }
    return result;
  }

  /// 입력된 텍스트가 한글인지 확인
  static bool isKorean(String text) {
    // 한글 완성형 범위: AC00-D7A3 (가-힣)
    // 한글 자모 범위: 3130-318F (ㄱ-ㅣ)
    // 더 넓은 범위의 한글 호환 자모: 1100-11FF, 3200-321E, 3260-327F, FFA0-FFDC
    final koreanRegex = RegExp(r'[\uAC00-\uD7A3\u3130-\u318F\u1100-\u11FF\u3200-\u321E\u3260-\u327F\uFFA0-\uFFDC]');
    
    // 문자 하나라도 한글이면 true 반환
    for (int i = 0; i < text.length; i++) {
      if (koreanRegex.hasMatch(text[i])) {
        return true;
      }
    }
    return false;
  }

  /// 입력된 텍스트가 영어인지 확인
  static bool isEnglish(String text) {
    final englishRegex = RegExp(r'[a-zA-Z]');
    return englishRegex.hasMatch(text);
  }
  
  /// 문자가 한글인지 확인하는 더 직접적인 방법
  static bool isKoreanChar(String char) {
    if (char.isEmpty) return false;
    
    // 단일 문자의 코드 포인트 확인
    int codePoint = char.codeUnitAt(0);
    
    // 한글 완성형: AC00-D7A3 (가-힣)
    bool isCompleteHangul = codePoint >= 0xAC00 && codePoint <= 0xD7A3;
    
    // 한글 자모: 3130-318F (ㄱ-ㅣ)
    bool isJamo = codePoint >= 0x3130 && codePoint <= 0x318F;
    
    // 한글 호환 자모 및 기타 한글 관련 문자
    bool isCompatJamo = 
        (codePoint >= 0x1100 && codePoint <= 0x11FF) ||  // 한글 자모
        (codePoint >= 0x3200 && codePoint <= 0x321E) ||  // 괄호 한글
        (codePoint >= 0x3260 && codePoint <= 0x327F) ||  // 원문자 한글
        (codePoint >= 0xFFA0 && codePoint <= 0xFFDC);    // 반각 한글
    
    return isCompleteHangul || isJamo || isCompatJamo;
  }
  
  /// 문자열에 한글이 포함된 비율 계산
  static double koreanRatio(String text) {
    if (text.isEmpty) return 0.0;
    
    int koreanCount = 0;
    for (int i = 0; i < text.length; i++) {
      if (isKoreanChar(text[i])) {
        koreanCount++;
      }
    }
    
    return koreanCount / text.length;
  }
}
