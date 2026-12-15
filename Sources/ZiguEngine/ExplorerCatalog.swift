import Foundation

/// 拆字对照课中的单个例字卡（100% 人工核对，用于回答「为什么这么拆 / 为什么我的拆法不对」）。
public struct ContrastCharSample: Equatable, Hashable, Identifiable, Sendable {
    public var id: String { "\(char)-\(code)" }
    public let char: String
    public let code: String
    public let shortCode: String?
    public let components: [String]
    public let note: String

    public init(
        char: String,
        code: String,
        shortCode: String? = nil,
        components: [String],
        note: String
    ) {
        self.char = char
        self.code = code
        self.shortCode = shortCode
        self.components = components
        self.note = note
    }
}

/// 五笔拆字探索器的高价值对照课：每张卡片只回答初学者一个真实困惑。
public struct ContrastLesson: Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let question: String
    public let category: String
    public let relatedChars: [String]
    public let commonMistake: String?
    public let takeaway: String
    public let explanation: String
    public let samples: [ContrastCharSample]
    public let checkQuestion: String

    public init(
        id: String,
        title: String,
        question: String,
        category: String,
        relatedChars: [String],
        commonMistake: String? = nil,
        takeaway: String,
        explanation: String,
        samples: [ContrastCharSample],
        checkQuestion: String
    ) {
        self.id = id
        self.title = title
        self.question = question
        self.category = category
        self.relatedChars = relatedChars
        self.commonMistake = commonMistake
        self.takeaway = takeaway
        self.explanation = explanation
        self.samples = samples
        self.checkQuestion = checkQuestion
    }
}

/// 首批 7 组经 98 五笔核对的高价值对照课（按初学认知顺序编排）。
public enum ExplorerCatalog {
    public static let lessons: [ContrastLesson] = [
        ContrastLesson(
            id: "wo-vs-zhao",
            title: "我 / 找",
            question: "为什么「我」不能拆成「手 + 戈」？",
            category: "拆字铁律",
            relatedChars: ["我", "找"],
            commonMistake: "直觉把「我」看成手(R) + 戈(A)",
            takeaway: "同一笔画不能重复用；「我」只有一笔贯通的长横，给了扌之后右边就不够拼「戈」了。",
            explanation: "先忘掉字母，只数中间的横：「我」只有一笔贯通左右的长横，而「找」左右各有一笔独立的短横。按笔顺，「我」开头四笔是撇、横、竖钩、提（不是「手」的撇横横竖钩），横给了「扌(R)」之后，右边只剩斜钩(N)、撇(T，超过4码略过)和末笔点(Y)，所以 98 全码是 TRNY。而「找」左右不共用横，可以干脆拆成「扌(R) + 戈(A) + 识别码(Y)」。",
            samples: [
                ContrastCharSample(char: "我", code: "TRNY", shortCode: "Q", components: ["丿 T", "扌 R", "㇂ N", "丶 Y"], note: "全码取前三末一（略过倒数第二笔撇）"),
                ContrastCharSample(char: "找", code: "RAY", shortCode: "RA", components: ["扌 R", "戈 A", "识 Y"], note: "左右各有独立横画，真正拆成 扌+戈")
            ],
            checkQuestion: "不看提示：为什么同样 7 画，「找」能拆出「戈」，「我」却不能？"
        ),
        ContrastLesson(
            id: "wo-vs-women",
            title: "我 / 我们",
            question: "单打「我」用 Q，为什么「我们」变成 TRWU？",
            category: "简码与词码",
            relatedChars: ["我", "们"],
            commonMistake: "以为「我们」应该用单字简码 Q + WU",
            takeaway: "一级简码 Q 只是给单字「我」的快捷入口；组词永远只取每个字「全码」的前两码。",
            explanation: "五笔分三层：单字全码（「我」= TRNY、「们」= WUN）、单字快捷简码（「我」= Q、「们」= WU）、二字词取码（各取全码前两码）。「我们」取 [TR]NY + [WU]N = TRWU。容易让人困惑的是，「们」的二级简码恰好也是 WU，看起来像「们」用了简码而「我」没用——其实两边执行的是完全同一条规则。",
            samples: [
                ContrastCharSample(char: "我", code: "TRNY", shortCode: "Q", components: ["[TR] NY"], note: "单字可按 Q，组词永远取前两码 TR"),
                ContrastCharSample(char: "们", code: "WUN", shortCode: "WU", components: ["[WU] N"], note: "前两码恰好与二级简码 WU 重合")
            ],
            checkQuestion: "不看提示：为什么打「我们」不用 Q，而要敲 TRWU？"
        ),
        ContrastLesson(
            id: "men-wen-jian",
            title: "们 / 问 / 间",
            question: "「门」为什么在 U 键，和「立」有什么关系？",
            category: "同键不同根",
            relatedChars: ["们", "问", "间", "闻", "立"],
            commonMistake: "看到 U 键写着「立」，误以为「们」里拆出了「立」",
            takeaway: "「立」只是 U 键的键名，同一个键住着多个码元；「门」前两笔是点(4区)、竖(2位)→42→U。",
            explanation: "98 五笔只有 25 个键，却要装下两百多个码元，所以每个键都会住着好几个不同部件。U 键的键名是「立」，但「门」也住在 U 键——顺手记法是看「门」的笔顺：首笔点（4区捺）、次笔竖（第2位）→ 42 就是 U。以后见到「问、间、闻」，只要外框是门，全都去 U 键找。（注：首笔定区、次笔定位在很多字根上好记，但并非万能公式，比如「木」是约定在 S 键。）",
            samples: [
                ContrastCharSample(char: "们", code: "WUN", shortCode: "WU", components: ["亻 W", "门 U", "识 N"], note: "右边是「门」不是「立」"),
                ContrastCharSample(char: "问", code: "UKD", shortCode: "UK", components: ["门 U", "口 K", "识 D"], note: "外框「门」照样取 U"),
                ContrastCharSample(char: "间", code: "UJD", shortCode: "UJ", components: ["门 U", "日 J", "识 D"], note: "外框「门」U + 里面「日」J"),
                ContrastCharSample(char: "闻", code: "UBD", shortCode: nil, components: ["门 U", "耳 B", "识 D"], note: "迁移验证：新字「闻」也能一眼认出 门→U")
            ],
            checkQuestion: "不看提示：第一次遇到「闻」，外框是什么码元、去哪个键找？"
        ),
        ContrastLesson(
            id: "ta-vs-di",
            title: "他 / 地",
            question: "「他」和「地」右边的「也」为什么在 B 键？",
            category: "同键不同根",
            relatedChars: ["他", "地", "也"],
            commonMistake: "把 B 键的键名「子」当成「他」拆出来的部件",
            takeaway: "「也」住在折区第 2 位 B 键（和子/了/耳同住），所以「他」是 亻W+也B，「地」是 土F+也B。",
            explanation: "「也」的第一笔是横折钩（属 5 区折区），在 98 五笔里归在折区第 2 位 B 键。B 键的键名是「子」，但拆「他」和「地」时拆出来的部件都是「也」，绝对不是「子」。单打「地」有一级简码 F，但组词（如「地方」）依然取全码前两码 FB。",
            samples: [
                ContrastCharSample(char: "他", code: "WBN", shortCode: "WB", components: ["亻 W", "也 B", "识 N"], note: "单人旁 W + 也 B"),
                ContrastCharSample(char: "地", code: "FBN", shortCode: "F", components: ["土 F", "也 B", "识 N"], note: "单字简码 F，组词取前两码 FB")
            ],
            checkQuestion: "按「二字词各取前两码」，「地方」里「地」应该取 F 还是 FB？"
        ),
        ContrastLesson(
            id: "ren-family",
            title: "人 / 亻 / 八",
            question: "为什么「今、们、八」都去 W 键？",
            category: "同键家族",
            relatedChars: ["人", "今", "全", "认", "们", "八"],
            commonMistake: "只记住「人」在 W，遇到单人旁「亻」或「八」时不敢按 W",
            takeaway: "W 键（撇区第 4 位）专门收撇捺撑开的「人、亻、八」这一家。",
            explanation: "撇区 5 键（T R E W Q）从中间向左数，第 4 位是 W。字形相近的「人」「单人旁 亻」「八」同住在 W 键。认识这一个键，就能同时覆盖「今/全/会/认/们/他/八」一大片高频字。",
            samples: [
                ContrastCharSample(char: "今", code: "WYN", shortCode: nil, components: ["人 W", "丶 Y", "乛 N"], note: "「人」在上面，第 1 码 W"),
                ContrastCharSample(char: "认", code: "YWY", shortCode: "YW", components: ["讠 Y", "人 W", "识 Y"], note: "「人」换到右边，第 2 码依然是 W"),
                ContrastCharSample(char: "八", code: "WTY", shortCode: "WT", components: ["八 W", "丿 T", "丶 Y"], note: "成字码元：先报键 W，再补首笔撇 T、次笔捺 Y")
            ],
            checkQuestion: "「认识」和「全部」里，哪一格是 W 键的「人」？"
        ),
        ContrastLesson(
            id: "tian-tai-da",
            title: "天 / 太 / 大",
            question: "「大」在字里换了位置，键位会变吗？",
            category: "同根迁移",
            relatedChars: ["天", "太", "大", "因"],
            commonMistake: "死记整词字母（记住「今天」是 WYGD，遇到「太阳」却反应不过来 D）",
            takeaway: "字根不随位置变键：「大」在「天」下面取第 2 码 D，在「太」里变第 1 码还是 D。",
            explanation: "五笔真正省脑子的地方是「认部件不背整词」：横区左手中排从中间向左数 G(一) → F(土) → D(大)。只要在字里认出完整的「大」，不管它在下面（天 GD）、主体（太 DY）还是框里（因 LD），统统按 D。",
            samples: [
                ContrastCharSample(char: "天", code: "GDI", shortCode: "GD", components: ["一 G", "大 D", "识 I"], note: "「大」在第 2 码"),
                ContrastCharSample(char: "太", code: "DYI", shortCode: "DY", components: ["大 D", "丶 Y", "识 I"], note: "「大」移到第 1 码，依然按 D"),
                ContrastCharSample(char: "大", code: "DDDD", shortCode: "DD", components: ["键名字 D"], note: "键名字四连，组词取前两码 DD")
            ],
            checkQuestion: "不看提示：「因」外面是口框(L)，里面的「大」应该按哪个键？"
        ),
        ContrastLesson(
            id: "ming-shi-jiu",
            title: "明 / 时 / 旧",
            question: "「日」在左边和右边，为什么都是 J？",
            category: "同根迁移",
            relatedChars: ["明", "时", "旧", "间"],
            commonMistake: "只记住「明」以 J 开头，遇到「旧、间」里靠后的「日」却忘了按 J",
            takeaway: "J 是右食指基准键（竖区第 2 位），「日」无论在左、在右还是在框里，永远是 J。",
            explanation: "竖区右手中排 H(目) → J(日) → K(口) → L(田)。J 键上有盲打凸点，非常好找。练熟「明(JE)、时(JF)」之后，遇到「旧(HJG)」和「间(UJD)」里的「日」，不需要重新背词，直接伸右食指按 J。",
            samples: [
                ContrastCharSample(char: "明", code: "JEG", shortCode: "JE", components: ["日 J", "月 E", "识 G"], note: "「日」在左边，第 1 码 J"),
                ContrastCharSample(char: "时", code: "JFY", shortCode: "JF", components: ["日 J", "寸 F", "识 Y"], note: "「日」在左边，第 1 码 J"),
                ContrastCharSample(char: "旧", code: "HJG", shortCode: "HJ", components: ["丨 H", "日 J", "识 G"], note: "「日」移到右边，第 2 码仍是 J")
            ],
            checkQuestion: "「时间」的二字词码是 JF·UJ，其中哪两码对应「日」和「门」？"
        )
    ]

    public static func lesson(matching char: String) -> ContrastLesson? {
        lessons.first { $0.relatedChars.contains(char) }
    }
}

/// 跨进程共享的单字收藏存储（仅保存用户显式点击收藏的单字，绝不保存整句或输入历史）。
public final class ExplorerBookmarkStore: @unchecked Sendable {
    private let fileURL: URL?
    private let lock = NSLock()
    private var memoryChars: [String] = []

    public static var inMemory: ExplorerBookmarkStore {
        ExplorerBookmarkStore(fileURL: nil)
    }

    public static func defaultShared() -> ExplorerBookmarkStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let dir = base.appendingPathComponent("Zigu", isDirectory: true)
        return ExplorerBookmarkStore(fileURL: dir.appendingPathComponent("bookmarks.json"))
    }

    public init(fileURL: URL?) {
        self.fileURL = fileURL
    }

    public func load() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return loadLocked()
    }

    public func save(_ chars: [String]) {
        lock.lock()
        defer { lock.unlock() }
        saveLocked(chars)
    }

    /// 按显式意图添加或移除收藏，并经由跨进程文件协调完成读-改-写，避免双窗口依次取消把已移除项反向加回。
    @discardableResult
    public func setBookmarked(_ char: String, bookmarked: Bool) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return coordinateReadModifyWriteLocked { chars in
            if bookmarked {
                if !chars.contains(char) {
                    chars.insert(char, at: 0)
                }
            } else {
                chars.removeAll { $0 == char }
            }
        }
    }

    /// 原子读-改-写切换收藏状态（保留兼容接口；跨窗口 UI 推荐优先使用显式 `setBookmarked(_:bookmarked:)`）。
    @discardableResult
    public func toggle(_ char: String) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return coordinateReadModifyWriteLocked { chars in
            if let idx = chars.firstIndex(of: char) {
                chars.remove(at: idx)
            } else {
                chars.insert(char, at: 0)
            }
        }
    }

    private func coordinateReadModifyWriteLocked(_ mutate: (inout [String]) -> Void) -> [String] {
        guard let url = fileURL else {
            mutate(&memoryChars)
            return memoryChars
        }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var updated: [String] = []
        var coordError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(writingItemAt: url, options: .forMerging, error: &coordError) { coordinatedURL in
            var chars = Self.readDisk(at: coordinatedURL)
            mutate(&chars)
            Self.writeDisk(chars, to: coordinatedURL)
            updated = chars
        }
        if coordError != nil {
            var chars = Self.readDisk(at: url)
            mutate(&chars)
            Self.writeDisk(chars, to: url)
            updated = chars
        }
        return updated
    }

    private func loadLocked() -> [String] {
        guard let url = fileURL else {
            return memoryChars
        }
        var result: [String] = []
        var coordError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { coordinatedURL in
            result = Self.readDisk(at: coordinatedURL)
        }
        if coordError != nil {
            result = Self.readDisk(at: url)
        }
        return result
    }

    private func saveLocked(_ chars: [String]) {
        guard let url = fileURL else {
            memoryChars = chars
            return
        }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var coordError: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { coordinatedURL in
            Self.writeDisk(chars, to: coordinatedURL)
        }
        if coordError != nil {
            Self.writeDisk(chars, to: url)
        }
    }

    private static func readDisk(at url: URL) -> [String] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func writeDisk(_ chars: [String], to url: URL) {
        guard let data = try? JSONEncoder().encode(chars) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
