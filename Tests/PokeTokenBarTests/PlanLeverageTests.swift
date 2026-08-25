import XCTest
@testable import PokeTokenBar

/// 이슈 #200 항목 2 — 월 플랜 가격 대비 API 환산 배수. 파서·배수 포맷·게이팅·문구·소스 잠금.
final class PlanLeverageTests: XCTestCase {
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    // MARK: 파서

    /// `$`, 콤마, 공백은 관대하게 받고 양의 유한수만 통과. 실패는 nil (= 꺼짐) — 0 이나 기본값으로 뭉개지 않는다.
    func testParsePlanPriceAcceptsCommonCurrencyInput() {
        XCTAssertEqual(TokenFormatter.parsePlanPrice("100"), 100)
        XCTAssertEqual(TokenFormatter.parsePlanPrice("$100"), 100)
        XCTAssertEqual(TokenFormatter.parsePlanPrice(" 1,200.50 "), 1200.5)
        XCTAssertEqual(TokenFormatter.parsePlanPrice("19.99"), 19.99)
        XCTAssertEqual(TokenFormatter.parsePlanPrice("$ 20"), 20)
    }

    func testParsePlanPriceRejectsEmptyZeroNegativeAndGarbage() {
        for raw in ["", "   ", "abc", "0", "0.00", "-5", "$-100", "nan", "inf", "1e400", "100abc"] {
            XCTAssertNil(TokenFormatter.parsePlanPrice(raw), "\(raw.debugDescription) must not become a price")
        }
    }

    // MARK: 포맷

    func testMultipleAndTrimmedDecimalFormatting() {
        XCTAssertEqual(TokenFormatter.multiple(27.83), "27.8×")
        XCTAssertEqual(TokenFormatter.multiple(3.06), "3.1×")
        XCTAssertEqual(TokenFormatter.multiple(0.5), "0.5×")
        XCTAssertEqual(TokenFormatter.trimmedDecimal(100), "100")
        XCTAssertEqual(TokenFormatter.trimmedDecimal(19.99), "19.99")
        XCTAssertEqual(TokenFormatter.trimmedDecimal(20.5), "20.5")
    }

    // MARK: 계산·게이팅

    func testPlanLeverageMultiple() {
        let lev = PlanLeverage(planPrice: 100, apiEquivalent: 2783.33)
        XCTAssertEqual(lev.multiple, 27.8333, accuracy: 0.001)
    }

    /// 정액 플랜 + 양수 가격 + 월 비용이 모두 있어야 값이 나온다. A(꺼짐)와 B(켜짐) 둘 다 잠근다.
    func testLimitStatusPlanLeverageGating() throws {
        var status = try JSONDecoder().decode(LimitStatus.self, from: Data("{}".utf8))

        status.subscriptionType = "max"
        let on = status.planLeverage(planPrice: 100, monthAPIEquivalent: 2783.33)
        XCTAssertEqual(on, PlanLeverage(planPrice: 100, apiEquivalent: 2783.33), "Max + price + month cost → row")

        XCTAssertNil(status.planLeverage(planPrice: 0, monthAPIEquivalent: 2783.33), "price 0 = feature off")
        XCTAssertNil(status.planLeverage(planPrice: -1, monthAPIEquivalent: 2783.33), "negative price never shows")
        XCTAssertNil(status.planLeverage(planPrice: .infinity, monthAPIEquivalent: 2783.33), "non-finite price never shows")
        XCTAssertNil(status.planLeverage(planPrice: 100, monthAPIEquivalent: nil), "no month figure yet → nothing")

        for plan in ["free", "api", "", nil] as [String?] {
            status.subscriptionType = plan
            XCTAssertNil(status.planLeverage(planPrice: 100, monthAPIEquivalent: 2783.33),
                         "\(plan ?? "nil") is billed like API — leverage is meaningless")
        }
    }

    // MARK: 문구

    /// 모든 언어에서 두 달러 값과 배수가 그대로 살아남고, 배수 기호 `×` 가 보인다.
    func testPlanLeverageRowKeepsFiguresInEveryLanguage() {
        for lang in AppLanguage.allCases {
            let s = L(lang).planLeverageRow(plan: "$100.00", apiEquiv: "$2783.33", multiple: "27.8×")
            XCTAssertTrue(s.contains("$100.00"), "\(lang.rawValue): \(s)")
            XCTAssertTrue(s.contains("$2783.33"), "\(lang.rawValue): \(s)")
            XCTAssertTrue(s.contains("27.8×"), "\(lang.rawValue): \(s)")
            XCTAssertTrue(s.contains("API"), "\(lang.rawValue): \(s) must say the figure is API-equivalent")
        }
    }

    // MARK: 소스 잠금

    /// 팝오버는 스토어의 PlanLeverage 와 L 문구를 쓰고, 메뉴바 costCompact 경로는 여전히 레버리지를 모른다
    /// (#224 의 메뉴바-무라벨 결정 유지).
    func testPopoverRendersLeverageAndMenuBarDoesNot() throws {
        let popover = try String(contentsOf: repoRoot.appendingPathComponent("Sources/PokeTokenBar/UI/PopoverView.swift"), encoding: .utf8)
        XCTAssertTrue(popover.contains("store.planLeverage"), "popover must consult the store, not recompute the ratio")
        XCTAssertTrue(popover.contains("planLeverageRow"), "copy must come from L")
        XCTAssertFalse(popover.contains("claudePlanPriceUSD"), "the view must not read the raw setting and divide itself")

        let store = try String(contentsOf: repoRoot.appendingPathComponent("Sources/PokeTokenBar/Core/UsageStore.swift"), encoding: .utf8)
        let compactIdx = try XCTUnwrap(store.range(of: "TokenFormatter.costCompact"), "menu bar still uses costCompact")
        let window = store[compactIdx.lowerBound...].prefix(180)
        XCTAssertFalse(window.contains("planLeverage"), "menu-bar cost must stay a bare figure")
        XCTAssertFalse(window.contains("labeled:"), "menu-bar cost must stay unlabeled (#224)")
    }

    /// 설정 필드는 초안 + 제출/블러/사라짐 커밋 — 키 입력마다 defaults 에 쓰지 않는다 (#187 패턴).
    func testSettingsPlanPriceFieldCommitsOnSubmitBlurAndDisappear() throws {
        let text = try String(contentsOf: repoRoot.appendingPathComponent("Sources/PokeTokenBar/UI/SettingsView.swift"), encoding: .utf8)
        XCTAssertTrue(text.contains("planPriceDraft"), "field must edit a draft")
        XCTAssertFalse(text.contains("$store.claudePlanPriceUSD"), "direct binding writes defaults on every keystroke")
        XCTAssertTrue(text.contains("commitPlanPriceDraft"), "draft must be committed through one helper")
        XCTAssertTrue(text.contains("TokenFormatter.parsePlanPrice"), "commit must go through the shared parser")
        XCTAssertTrue(text.contains("planPriceFocused"), "blur must commit")
        XCTAssertTrue(text.contains("l.planPriceLabel") && text.contains("l.planPriceHint") && text.contains("l.planPricePlaceholder"),
                      "all copy must come from L")
    }
}
