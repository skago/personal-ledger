#if DEBUG
import Foundation
import GRDB

/// DEBUG-only, deterministic ledger scenarios for the P4.1.2 monthly review
/// UI tests and simulator screenshots. The numbers are a Swift port of the
/// approved P4.0.1 prototype recipe (income 20,500 / expense 8,400 / net
/// 12,100; shopping 13 bills 1,350; transport 4-month streak 820→610). It is
/// compiled out of Release and only runs when the UI test launches with
/// `-reviewScenario <name>`.
enum FinancialReviewUISeed {
    static let scenarioKey = "reviewScenario"

    static func seedIfRequested(manager: DatabaseManager) throws {
        guard let scenario = UserDefaults.standard.string(forKey: scenarioKey),
              !scenario.isEmpty else { return }
        try seed(scenario: scenario, manager: manager)
    }

    private static let categoryOrder = ["housing", "food", "transport", "shopping", "leisure", "health", "bills"]

    private static let categoryAmounts: [String: [Int: [Int]]] = [
        "housing": [
            2024: [3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000, 3000],
            2025: [3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400],
            2026: [3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400, 3400]
        ],
        "food": [
            2024: [1420, 1380, 1510, 1490, 1600, 1550, 1680, 1580, 1460, 1520, 1490, 1690],
            2025: [1500, 1460, 1580, 1560, 1750, 1700, 1820, 1670, 1540, 1630, 1980, 1760],
            2026: [1620, 1540, 1700, 1640, 1830, 1770, 1900, 1730, 1620, 1980, 1660, 980]
        ],
        "transport": [
            2024: [560, 530, 600, 580, 620, 610, 680, 650, 570, 590, 560, 620],
            2025: [540, 520, 610, 590, 640, 620, 700, 660, 580, 600, 620, 570],
            2026: [790, 740, 800, 760, 820, 760, 700, 820, 760, 680, 610, 350]
        ],
        "shopping": [
            2024: [450, 620, 510, 800, 690, 580, 730, 650, 560, 610, 720, 1080],
            2025: [620, 540, 800, 710, 880, 760, 920, 850, 680, 770, 820, 1140],
            2026: [1000, 730, 840, 760, 920, 1100, 860, 920, 740, 810, 1350, 600]
        ],
        "leisure": [
            2024: [320, 280, 360, 420, 500, 450, 600, 520, 380, 400, 350, 540],
            2025: [350, 300, 420, 480, 560, 500, 680, 590, 420, 450, 390, 620],
            2026: [420, 360, 450, 520, 650, 580, 760, 640, 480, 510, 470, 180]
        ],
        "health": [
            2024: [260, 180, 310, 280, 300, 240, 360, 320, 270, 250, 290, 350],
            2025: [280, 200, 330, 300, 320, 260, 380, 340, 290, 270, 310, 370],
            2026: [320, 250, 380, 310, 350, 280, 420, 360, 300, 330, 460, 450]
        ],
        "bills": [
            2024: [380, 400, 410, 400, 430, 420, 450, 430, 390, 410, 390, 430],
            2025: [400, 420, 430, 420, 450, 440, 470, 450, 410, 430, 410, 450],
            2026: [430, 450, 460, 440, 480, 470, 500, 480, 440, 460, 450, 0]
        ]
    ]

    private static let incomeByYear: [Int: [Int]] = [
        2024: [18000, 18000, 18000, 22000, 18000, 18000, 18000, 18000, 18000, 18000, 18000, 18000],
        2025: [20000, 20000, 26000, 20000, 20000, 20000, 20000, 20000, 20000, 20000, 20000, 20000],
        2026: [20500, 28500, 20500, 20500, 20500, 20500, 20500, 20500, 20500, 20500, 20500, 20500]
    ]
    private static let incomeCounts: [Int: [Int]] = [
        2024: [1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1],
        2025: [1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1],
        2026: [1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
    ]
    private static let expenseCounts: [Int: [Int]] = [
        2024: [34, 36, 38, 40, 43, 39, 45, 43, 39, 41, 40, 46],
        2025: [42, 40, 45, 44, 49, 46, 51, 48, 43, 45, 47, 50],
        2026: [48, 44, 49, 47, 52, 50, 54, 51, 46, 49, 51, 28]
    ]
    private static let recordDays: [Int: [Int]] = [
        2024: [18, 17, 19, 20, 21, 19, 22, 21, 18, 19, 18, 21],
        2025: [20, 18, 22, 21, 25, 22, 23, 21, 19, 22, 20, 21],
        2026: [21, 19, 22, 20, 23, 21, 22, 21, 19, 21, 20, 14]
    ]

    private struct UnconvertedRow {
        let date: String
        let currency: String
        let type: TransactionType
        let amountMinor: Int64
    }

    private static let unconvertedRows: [UnconvertedRow] = [
        .init(date: "2024-07-12", currency: "EUR", type: .expense, amountMinor: 2_200),
        .init(date: "2025-03-15", currency: "USD", type: .expense, amountMinor: 1_600),
        .init(date: "2025-04-10", currency: "JPY", type: .income, amountMinor: 120_000),
        .init(date: "2025-09-20", currency: "USD", type: .expense, amountMinor: 2_600),
        .init(date: "2026-02-10", currency: "GBP", type: .expense, amountMinor: 900),
        .init(date: "2026-11-06", currency: "USD", type: .expense, amountMinor: 1_850),
        .init(date: "2026-11-18", currency: "USD", type: .expense, amountMinor: 650),
        .init(date: "2026-12-10", currency: "USD", type: .expense, amountMinor: 1_200)
    ]

    private static let prototypeLeaves: [String: [String]] = [
        "housing": ["housing-rent"],
        "food": ["food-dining", "food-groceries"],
        "transport": ["transport-public", "transport-taxi"],
        "shopping": ["shopping-daily", "shopping-digital"],
        "leisure": ["leisure-out"],
        "health": ["health-care"],
        "bills": ["bills-utilities"]
    ]

    private static let appLeaf: [String: String] = [
        "housing-rent": "cat-expense-rent",
        "food-dining": "cat-expense-lunch",
        "food-groceries": "cat-expense-dinner",
        "transport-public": "cat-expense-metro",
        "transport-taxi": "cat-expense-taxi",
        "shopping-daily": "cat-expense-daily",
        "shopping-digital": "cat-expense-digital",
        "leisure-out": "cat-expense-fun",
        "health-care": "cat-expense-health",
        "bills-utilities": "cat-expense-other"
    ]

    private static let merchantNames: [String: String] = [
        "landlord": "房东", "canteen": "食堂", "bistro": "小餐馆", "cafe": "咖啡店",
        "market": "超市", "metro": "地铁", "bus": "公交", "taxi": "出租车",
        "daily": "日用店", "pharmacy": "药房", "electronics": "数码店",
        "cinema": "电影院", "streaming": "视频订阅", "clinic": "诊所",
        "utilities": "水电缴费", "mobile": "话费", "salary": "工资"
    ]

    private static let merchantsForLeaf: [String: [String]] = [
        "housing-rent": ["landlord"],
        "food-dining": ["canteen", "bistro", "cafe"],
        "food-groceries": ["market"],
        "transport-public": ["metro", "bus"],
        "transport-taxi": ["taxi"],
        "shopping-daily": ["daily", "pharmacy"],
        "shopping-digital": ["electronics"],
        "leisure-out": ["cinema"],
        "health-care": ["clinic"],
        "bills-utilities": ["utilities", "mobile"]
    ]

    private struct Draft {
        var id: String
        var type: TransactionType
        var amountMinor: Int64
        var categoryId: String
        var merchant: String
        var date: String
        var root: String
    }

    private static func pad2(_ value: Int) -> String { String(format: "%02d", value) }

    private static func monthKey(_ year: Int, _ month: Int) -> String {
        "\(year)-\(pad2(month))"
    }

    /// FNV-1a over UTF-16 code units, matching the prototype's `hash32`.
    private static func hash32(_ text: String) -> UInt32 {
        var value: UInt32 = 2_166_136_261
        for unit in text.utf16 {
            value ^= UInt32(unit)
            value = value &* 16_777_619
        }
        return value
    }

    private static func allocateCounts(totalCount: Int, roots: [(id: String, amountMinor: Int64)]) -> [String: Int] {
        let active = roots.filter { $0.amountMinor > 0 }
        var counts: [String: Int] = [:]
        for row in active { counts[row.id] = 1 }
        var remaining = totalCount - active.count
        guard remaining > 0 else { return counts }
        let recipients = active.filter { $0.id != "housing" }
        let pool = recipients.isEmpty ? active : recipients
        let poolTotal = pool.reduce(Int64(0)) { $0 + $1.amountMinor }
        guard poolTotal > 0 else { return counts }
        let exact = pool.map { Double($0.amountMinor) / Double(poolTotal) * Double(remaining) }
        var extra = exact.map { Int(floor($0)) }
        var leftover = remaining - extra.reduce(0, +)
        let order = exact.enumerated().map { (index: $0.offset, frac: $0.element - Double(extra[$0.offset]), indexValue: $0.offset) }
            .sorted { lhs, rhs in
                if lhs.frac != rhs.frac { return lhs.frac > rhs.frac }
                return lhs.indexValue < rhs.indexValue
            }
        var cursor = 0
        while leftover > 0 {
            extra[order[cursor % order.count].index] += 1
            leftover -= 1
            cursor += 1
        }
        for (index, row) in pool.enumerated() {
            counts[row.id, default: 0] += extra[index]
        }
        remaining = 0
        return counts
    }

    private static func splitAmount(total: Int64, count: Int, seed: String) -> [Int64] {
        if count == 1 { return [total] }
        if count <= 0 { return [] }
        var weights: [Int] = []
        var weightSum = 0
        for index in 0..<count {
            let weight = 1 + Int(hash32(seed + ":" + String(index)) % 6)
            weights.append(weight)
            weightSum += weight
        }
        let exact = weights.map { Double(total) * Double($0) / Double(weightSum) }
        var parts = exact.map { Int64(floor($0)) }
        var remainder = total - parts.reduce(0, +)
        let order = exact.enumerated().map { (index: $0.offset, frac: $0.element - Double(parts[$0.offset]), indexValue: $0.offset) }
            .sorted { lhs, rhs in
                if lhs.frac != rhs.frac { return lhs.frac > rhs.frac }
                return lhs.indexValue < rhs.indexValue
            }
        var cursor = 0
        while remainder > 0 {
            parts[order[cursor % order.count].index] += 1
            remainder -= 1
            cursor += 1
        }
        return parts
    }

    private static func chosenDays(year: Int, month: Int, count: Int, maxDay: Int) -> [Int] {
        var days = Set<Int>([2])
        let prefix = monthKey(year, month)
        for row in unconvertedRows where row.date.hasPrefix(prefix) {
            if let day = Int(row.date.suffix(2)) { days.insert(day) }
        }
        let seed = prefix + "|days"
        var cursor = 1
        while days.count < count {
            let candidate = 1 + Int(hash32(seed + ":" + String(cursor)) % UInt32(maxDay))
            days.insert(candidate)
            cursor += 1
        }
        return days.sorted()
    }

    private static func prototypeLeaf(root: String, index: Int, seed: String) -> String {
        let leaves = prototypeLeaves[root] ?? []
        if leaves.count == 1 { return leaves[0] }
        let offset = Int(hash32(seed) % UInt32(leaves.count))
        return leaves[(index + offset) % leaves.count]
    }

    private static func buildBaseTransactions() -> [LedgerTransaction] {
        var result: [LedgerTransaction] = []
        var sequence = 0
        for year in 2024...2026 {
            for month in 1...12 {
                let key = monthKey(year, month)
                let incomplete = year == 2026 && month == 12
                let maxDay = incomplete ? 21 : DateOnly(year: year, month: month, day: 1)!.lastDayOfMonth.day
                var drafts: [Draft] = []

                let roots: [(id: String, amountMinor: Int64)] = categoryOrder.map { root in
                    let whole = categoryAmounts[root]?[year]?[month - 1] ?? 0
                    return (root, Int64(whole) * 100)
                }
                let counts = allocateCounts(totalCount: expenseCounts[year]![month - 1], roots: roots)
                let days = chosenDays(year: year, month: month,
                                      count: recordDays[year]![month - 1], maxDay: maxDay)

                for root in roots {
                    let count = counts[root.id] ?? 0
                    let amounts = splitAmount(total: root.amountMinor, count: count,
                                              seed: key + "|" + root.id + "|amounts")
                    for (index, amount) in amounts.enumerated() {
                        let seed = key + "|" + root.id + "|" + String(index)
                        let leaf = prototypeLeaf(root: root.id, index: index, seed: seed)
                        let merchantKeys = merchantsForLeaf[leaf] ?? ["cafe"]
                        let merchantKey = merchantKeys[Int(hash32(seed + "|merchant") % UInt32(merchantKeys.count))]
                        drafts.append(Draft(
                            id: "p412-" + pad2(year) + pad2(month) + "-" + String(format: "%04d", sequence),
                            type: .expense,
                            amountMinor: amount,
                            categoryId: appLeaf[leaf] ?? "cat-expense-other",
                            merchant: merchantNames[merchantKey] ?? merchantKey,
                            date: key + "-02",
                            root: root.id
                        ))
                        sequence += 1
                    }
                }

                let incomeTotal = Int64(incomeByYear[year]![month - 1]) * 100
                let incomeCount = incomeCounts[year]![month - 1]
                let incomes = splitAmount(total: incomeTotal, count: incomeCount, seed: key + "|income")
                for (index, amount) in incomes.enumerated() {
                    drafts.append(Draft(
                        id: "p412-inc-" + pad2(year) + pad2(month) + "-" + String(format: "%04d", sequence),
                        type: .income,
                        amountMinor: amount,
                        categoryId: "cat-income-salary",
                        merchant: merchantNames["salary"] ?? "工资",
                        date: key + "-01",
                        root: "income"
                    ))
                    sequence += 1
                }

                let rest = drafts.filter { $0.root != "housing" }
                let housing = drafts.filter { $0.root == "housing" }
                if let index = drafts.firstIndex(where: { $0.root == "housing" }) {
                    drafts[index].date = key + "-02"
                }
                for (index, row) in rest.enumerated() {
                    let day = days[index % days.count]
                    if let draftIndex = drafts.firstIndex(where: { $0.id == row.id }) {
                        drafts[draftIndex].date = key + "-" + pad2(day)
                    }
                }
                _ = housing
                drafts.sort { lhs, rhs in
                    if lhs.date != rhs.date { return lhs.date < rhs.date }
                    return lhs.id < rhs.id
                }
                for draft in drafts {
                    result.append(makeTransaction(
                        id: draft.id, type: draft.type, amountMinor: draft.amountMinor,
                        date: draft.date, categoryId: draft.categoryId,
                        merchant: draft.merchant, currency: "CNY", baseCurrency: "CNY",
                        baseAmountMinor: draft.amountMinor, conversionStatus: "converted"
                    ))
                }
            }
        }
        return result
    }

    private static func makeTransaction(id: String, type: TransactionType, amountMinor: Int64,
                                        date: String, categoryId: String, merchant: String?,
                                        currency: String, baseCurrency: String?,
                                        baseAmountMinor: Int64?, conversionStatus: String) -> LedgerTransaction {
        LedgerTransaction(
            id: id, type: type, amountMinor: amountMinor, transactionDate: date,
            categoryId: categoryId, merchant: merchant, note: nil,
            createdAt: "\(date)T12:00:00.000Z", updatedAt: "\(date)T12:00:00.000Z",
            importBatchId: nil, sourceRecordId: nil,
            originalCurrency: currency, baseCurrency: baseCurrency,
            baseAmountMinor: baseAmountMinor,
            exchangeRate: conversionStatus == "unconverted" ? nil : "1",
            rateSource: conversionStatus == "unconverted" ? nil : "base",
            rateRecordedAt: conversionStatus == "unconverted" ? nil : "\(date)T12:00:00.000Z",
            conversionStatus: conversionStatus
        )
    }

    private static func makeUnconverted(_ rows: [UnconvertedRow], prefix: String = "p412-u") -> [LedgerTransaction] {
        rows.enumerated().map { index, row in
            makeTransaction(
                id: prefix + "-" + String(index), type: row.type,
                amountMinor: row.amountMinor, date: row.date,
                categoryId: "cat-expense-digital", merchant: merchantNames["electronics"],
                currency: row.currency, baseCurrency: nil, baseAmountMinor: nil,
                conversionStatus: "unconverted"
            )
        }
    }

    private static func makeSparse() -> [LedgerTransaction] {
        [makeTransaction(
            id: "p412-sparse-1", type: .expense, amountMinor: 6_800,
            date: "2026-12-08", categoryId: "cat-expense-lunch", merchant: "小餐馆",
            currency: "CNY", baseCurrency: "CNY", baseAmountMinor: 6_800,
            conversionStatus: "converted"
        )]
    }

    private static func makeNovemberIncomeOnly() -> [LedgerTransaction] {
        [
            makeTransaction(id: "p412-inc-1", type: .income, amountMinor: 1_200_000,
                            date: "2026-11-05", categoryId: "cat-income-salary",
                            merchant: "工资", currency: "CNY", baseCurrency: "CNY",
                            baseAmountMinor: 1_200_000, conversionStatus: "converted"),
            makeTransaction(id: "p412-inc-2", type: .income, amountMinor: 850_000,
                            date: "2026-11-15", categoryId: "cat-income-salary",
                            merchant: "工资", currency: "CNY", baseCurrency: "CNY",
                            baseAmountMinor: 850_000, conversionStatus: "converted"),
            makeTransaction(id: "p412-oct-1", type: .expense, amountMinor: 50_000,
                            date: "2026-10-01", categoryId: "cat-expense-lunch",
                            merchant: "食堂", currency: "CNY", baseCurrency: "CNY",
                            baseAmountMinor: 50_000, conversionStatus: "converted")
        ]
    }

    private static let performanceExpenseCategories = [
        "cat-expense-breakfast", "cat-expense-lunch", "cat-expense-dinner",
        "cat-expense-snack", "cat-expense-bus", "cat-expense-metro",
        "cat-expense-taxi", "cat-expense-daily", "cat-expense-clothes",
        "cat-expense-digital", "cat-expense-rent", "cat-expense-utilities"
    ]

    /// Mirrors the P4.1.1 benchmark dataset for arbitrary sizes: converted rows
    /// spread across 2024-01-01 … 2026-11-30. UI performance evidence can then
    /// measure the real page, not the repository in isolation.
    private static func makePerformance(count: Int) -> [LedgerTransaction] {
        let start = DateOnly(string: "2024-01-01")!
        let end = DateOnly(string: "2026-11-30")!
        let totalDays = start.days(to: end) + 1
        return (0..<count).map { index in
            let isIncome = index % 20 == 0
            let date = start.adding(days: (index * totalDays) / count).string
            let amount = isIncome
                ? Int64(800_000 + (index % 7) * 100_000)
                : Int64(100 + (index * 37 % 50_000))
            let category = isIncome ? "cat-income-salary"
                : performanceExpenseCategories[index % performanceExpenseCategories.count]
            return makeTransaction(
                id: String(format: "p412perf-%06d", index),
                type: isIncome ? .income : .expense,
                amountMinor: amount, date: date, categoryId: category,
                merchant: nil, currency: "CNY", baseCurrency: "CNY",
                baseAmountMinor: amount, conversionStatus: "converted"
            )
        }
    }

    /// A small deterministic fixture with >50 shopping bills in November so the
    /// real 50-row pagination path can be exercised quickly by a UI test.
    private static func makePaginationFixture() -> [LedgerTransaction] {
        var rows = buildBaseTransactions()
        for index in 0..<60 {
            let day = 1 + index % 28
            let date = "2026-11-" + pad2(day)
            let amount = Int64(1_000 + (index * 37) % 9_000)
            rows.append(makeTransaction(
                id: "p412-pg-" + String(format: "%03d", index),
                type: .expense, amountMinor: amount, date: date,
                categoryId: "cat-expense-daily", merchant: "分页测试",
                currency: "CNY", baseCurrency: "CNY", baseAmountMinor: amount,
                conversionStatus: "converted"
            ))
        }
        return rows
    }

    private static func largeAmountCurrency(_ scenario: String) -> String? {
        switch scenario {
        case "largeCNY": return "CNY"
        case "largeUSD": return "USD"
        case "largeJPY": return "JPY"
        case "largeKRW": return "KRW"
        case "largeKWD": return "KWD"
        default: return nil
        }
    }

    /// Large-value boundary fixture. The minor units are chosen to display
    /// 12,345,678.90 / 123,456,789 / 123,456.789 according to the currency's
    /// real fraction digits, with an intentionally negative net balance.
    private static func makeLargeAmounts(currency: String) -> [LedgerTransaction] {
        let incomeMinor: Int64 = ["JPY", "KRW", "KWD"].contains(currency) ? 123_456_789 : 1_234_567_890
        let expenseMinor: Int64 = ["JPY", "KRW", "KWD"].contains(currency) ? 200_000_000 : 2_000_000_000
        return [
            makeTransaction(id: "p413-large-inc-1", type: .income, amountMinor: incomeMinor,
                            date: "2026-11-01", categoryId: "cat-income-salary",
                            merchant: "工资", currency: currency, baseCurrency: currency,
                            baseAmountMinor: incomeMinor, conversionStatus: "converted"),
            makeTransaction(id: "p413-large-exp-1", type: .expense, amountMinor: expenseMinor,
                            date: "2026-11-05", categoryId: "cat-expense-shopping",
                            merchant: "大额购物", currency: currency, baseCurrency: currency,
                            baseAmountMinor: expenseMinor, conversionStatus: "converted"),
            makeTransaction(id: "p413-large-prev-inc", type: .income, amountMinor: 1_000_000,
                            date: "2026-10-01", categoryId: "cat-income-salary",
                            merchant: "工资", currency: currency, baseCurrency: currency,
                            baseAmountMinor: 1_000_000, conversionStatus: "converted"),
            makeTransaction(id: "p413-large-prev-exp", type: .expense, amountMinor: 500_000,
                            date: "2026-10-05", categoryId: "cat-expense-shopping",
                            merchant: "上月购物", currency: currency, baseCurrency: currency,
                            baseAmountMinor: 500_000, conversionStatus: "converted")
        ]
    }

    private static func transactions(for scenario: String) -> [LedgerTransaction] {
        switch scenario {
        case "empty":
            return []
        case "sparse":
            return makeSparse()
        case "unconvertedOnly":
            return makeUnconverted(unconvertedRows.filter { $0.date.hasPrefix("2026-11") }, prefix: "p412-uo")
        case "standard":
            return buildBaseTransactions()
        case "unconverted":
            return buildBaseTransactions() + makeUnconverted(unconvertedRows)
        case "previousUnconvertedOnly":
            return buildBaseTransactions().filter { !$0.transactionDate.hasPrefix("2026-10") }
                + makeUnconverted([
                    .init(date: "2026-10-05", currency: "USD", type: .expense, amountMinor: 1_850),
                    .init(date: "2026-10-15", currency: "USD", type: .expense, amountMinor: 650)
                ], prefix: "p412-prev-u")
        case "noCurrent":
            return buildBaseTransactions().filter { !$0.transactionDate.hasPrefix("2026-11") }
        case "onlyIncome":
            return makeNovemberIncomeOnly()
        case "onlyExpense":
            return buildBaseTransactions().filter {
                !($0.type == .income && $0.transactionDate.hasPrefix("2026-11"))
            }
        case "novemberOnly":
            return buildBaseTransactions().filter { $0.transactionDate.hasPrefix("2026-11") }
        case "noPrevious":
            return buildBaseTransactions().filter {
                $0.transactionDate.hasPrefix("2026-11") || $0.transactionDate.hasPrefix("2026-09")
            }
        case "currencyMismatch":
            return buildBaseTransactions()
        case "pagination":
            return makePaginationFixture()
        case "performance1000":
            return makePerformance(count: 1_000)
        case "performance10000":
            return makePerformance(count: 10_000)
        case "performance50k":
            return makePerformance(count: 50_000)
        case "largeCNY", "largeUSD", "largeJPY", "largeKRW", "largeKWD":
            return makeLargeAmounts(currency: largeAmountCurrency(scenario) ?? "CNY")
        default:
            return buildBaseTransactions()
        }
    }

    static func seed(scenario: String, manager: DatabaseManager) throws {
        let rows = transactions(for: scenario)
        try manager.write { db in
            if var settings = try AppSettingsRecord.fetchOne(db, key: 1) {
                settings.currency = largeAmountCurrency(scenario) ?? "CNY"
                try settings.update(db)
            }
            for row in rows { try row.insert(db) }

            switch scenario {
            case "currencyMismatch":
                try db.execute(sql: """
                    UPDATE transactions SET base_currency = 'USD'
                     WHERE id = (
                        SELECT id FROM transactions
                         WHERE transaction_date >= '2026-11-01' AND transaction_date <= '2026-11-30'
                           AND type = 'expense' AND conversion_status = 'converted'
                         ORDER BY id LIMIT 1
                     )
                    """)
            case "previousUnconvertedOnly":
                try db.execute(sql: "DELETE FROM transactions WHERE transaction_date LIKE '2026-10%' AND conversion_status <> 'unconverted'")
            default:
                break
            }
        }
    }
}
#endif
