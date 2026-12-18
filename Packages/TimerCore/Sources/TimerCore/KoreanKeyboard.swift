import Foundation

/// 한글 자판 상태로 친 글자를 같은 자리의 QWERTY 글자로 되돌린다.
/// 예: 한글 입력 상태에서 "1h30m"을 치면 "1ㅗ30ㅡ"가 되는데, 이를 다시 "1h30m"으로 바꾼다.
/// 조합된 음절("ㅔㅡ" → "ㅔㅡ", "ㄴㄷㅊ" → "낟ㅊ")도 자모 단위로 풀어서 바꾼다.
public enum KoreanKeyboard {
    private static let initials = ["r", "R", "s", "e", "E", "f", "a", "q", "Q", "t",
                                   "T", "d", "w", "W", "c", "z", "x", "v", "g"]
    private static let medials = ["k", "o", "i", "O", "j", "p", "u", "P", "h", "hk",
                                  "ho", "hl", "y", "n", "nj", "np", "nl", "b", "m", "ml", "l"]
    private static let finals = ["", "r", "R", "rt", "s", "sw", "sg", "e", "f", "fr",
                                 "fa", "fq", "ft", "fx", "fv", "fg", "a", "q", "qt", "t",
                                 "T", "d", "w", "c", "z", "x", "v", "g"]

    /// 호환 자모(U+3131 ㄱ ... U+3163 ㅣ)를 순서대로 매핑한 표.
    private static let compatibilityJamo: [String] = [
        "r", "R", "rt", "s", "sw", "sg", "e", "E", "f", "fr", "fa", "fq", "ft", "fx", "fv", "fg",
        "a", "q", "Q", "qt", "t", "T", "d", "w", "W", "c", "z", "x", "v", "g",
        "k", "o", "i", "O", "j", "p", "u", "P", "h", "hk", "ho", "hl", "y", "n", "nj", "np", "nl",
        "b", "m", "ml", "l",
    ]

    public static func containsHangul(_ text: String) -> Bool {
        text.unicodeScalars.contains { isHangul($0) }
    }

    static func isHangul(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0xAC00...0xD7A3, 0x3131...0x318E, 0x1100...0x11FF: return true
        default: return false
        }
    }

    public static func toQwerty(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            let v = scalar.value
            switch v {
            case 0xAC00...0xD7A3:
                let index = Int(v - 0xAC00)
                result += initials[index / 588]
                result += medials[(index % 588) / 28]
                result += finals[index % 28]
            case 0x3131...0x3163:
                result += compatibilityJamo[Int(v - 0x3131)]
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
