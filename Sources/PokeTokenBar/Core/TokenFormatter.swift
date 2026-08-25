import Foundation

enum TokenFormatter {
    /// 987 → "987", 12_345 → "12.3K", 190_612_940 → "190.6M", 1_240_000_000 → "1.24B"
    static func compact(_ value: Int) -> String {
        let v = Double(abs(value))
        let sign = value < 0 ? "-" : ""
        switch v {
        case ..<1_000:
            return "\(value)"
        case ..<1_000_000:
            return sign + trim(v / 1_000, decimals: 1) + "K"
        case ..<1_000_000_000:
            return sign + trim(v / 1_000_000, decimals: 1) + "M"
        default:
            return sign + trim(v / 1_000_000_000, decimals: 2) + "B"
        }
    }

    /// 팝오버 상세용 천 단위 구분 (190,612,940)
    ///
    /// 구분기호는 macOS 관례대로 *시스템 지역 설정*(`Locale.current`)을 따른다 — 앱 언어가 아니다.
    /// (en/ko/ja `253,412,890` · es/de `253.412.890` · fr/ru `253 412 890`)
    /// `locale` 파라미터는 그 관례를 바꾸려는 게 아니라 테스트가 러너의 지역 설정에 좌우되지 않게
    /// 하려고 있다 — 기본값을 쓰면 프로덕션 동작은 그대로다.
    static func grouped(_ value: Int, locale: Locale = .current) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = locale
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func cost(_ usd: Double, labeled suffix: String? = nil) -> String {
        let figure = String(format: "$%.2f", usd)
        guard let suffix, !suffix.isEmpty else { return figure }
        return "\(figure) \(suffix)"
    }

    /// 메뉴바용 짧은 비용 표기: $9.5 / $311 / $1.2K
    static func costCompact(_ usd: Double) -> String {
        if usd < 100 { return String(format: "$%.1f", usd) }
        if usd < 10_000 { return String(format: "$%.0f", usd) }
        return String(format: "$%.1fK", usd / 1_000)
    }

    /// 레버리지 배수: 27.83 → "27.8×", 0.5 → "0.5×". 소수 1자리 고정 — 캡션 폭 안에서 안정.
    static func multiple(_ value: Double) -> String {
        String(format: "%.1f×", value)
    }

    /// 설정의 "월 플랜 가격" 입력 파서. `$`, 천 단위 콤마, 공백은 무시하고 양의 유한수만 받는다.
    /// 빈 문자열·문자·0·음수·nan → nil (= 기능 꺼짐). 지역 통화 서식은 의도적으로 안 탄다 —
    /// `cost()` 가 `$%.2f` 로 고정돼 있으므로 입력도 같은 관례.
    static func parsePlanPrice(_ raw: String) -> Double? {
        let cleaned = raw.filter { !$0.isWhitespace && $0 != "$" && $0 != "," }
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite, value > 0 else { return nil }
        return value
    }

    static func percent(_ value: Double) -> String {
        value == value.rounded() ? String(format: "%.0f%%", value) : String(format: "%.1f%%", value)
    }

    /// 설정 필드 재표시용: 100 → "100", 19.99 → "19.99" (소수 2자리까지, 끝 0 제거).
    static func trimmedDecimal(_ value: Double) -> String {
        trim(value, decimals: 2)
    }

    private static func trim(_ value: Double, decimals: Int) -> String {
        var s = String(format: "%.\(decimals)f", value)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
}
