import SwiftUI
import ZiguEngine

/// 独立「五笔拆字探索器」（场景 C）：
/// 专门回答「为什么这么拆」「为什么直觉拆法不对」「单字简码与词码怎么不打架」，
/// 同时承接用户在系统输入法里一键收藏的疑惑单字。
public final class WubiExplorerModel: ObservableObject {
    @Published public var selectedLessonID: String = ExplorerCatalog.lessons.first?.id ?? ""
    @Published public var selectedBookmarkChar: String? = nil

    public init() {}

    public var activeLesson: ContrastLesson? {
        ExplorerCatalog.lessons.first { $0.id == selectedLessonID }
    }

    public func selectLesson(_ lesson: ContrastLesson) {
        selectedBookmarkChar = nil
        selectedLessonID = lesson.id
    }

    public func selectBookmark(_ char: String) {
        selectedBookmarkChar = char
        if let matched = ExplorerCatalog.lesson(matching: char) {
            selectedLessonID = matched.id
        }
    }
}

public struct WubiExplorerView: View {
    @ObservedObject public var engine: ZiguEngine
    @ObservedObject public var model: WubiExplorerModel
    public var onClose: () -> Void

    public init(
        engine: ZiguEngine,
        model: WubiExplorerModel,
        onClose: @escaping () -> Void
    ) {
        self.engine = engine
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            HStack(spacing: 0) {
                sidebar
                Divider()
                detailPane
            }
        }
        .frame(width: 780, height: 540)
        .onAppear {
            engine.reloadBookmarks()
        }
    }

    private var topBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("五笔拆字探索器")
                    .font(.system(size: 16, weight: .bold))
                Text("输入法负责在日常打字里反复重逢，这里专门把「为什么这么拆」一次看懂")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("关闭") {
                onClose()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("首批 7 组核心对照课")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)

                    ForEach(ExplorerCatalog.lessons) { lesson in
                        let isSelected = (model.selectedBookmarkChar == nil && model.selectedLessonID == lesson.id)
                        Button {
                            model.selectLesson(lesson)
                        } label: {
                            HStack(spacing: 6) {
                                Text(lesson.title)
                                    .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                                Spacer(minLength: 4)
                                Text(lesson.category)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(isSelected ? Color.white.opacity(0.9) : .secondary)
                            }
                            .foregroundStyle(isSelected ? .white : .primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isSelected ? Color.accentColor : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Divider().padding(.horizontal, 8)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("收藏的疑惑字 (\(engine.bookmarkedChars.count))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            engine.reloadBookmarks()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("刷新来自系统输入法的收藏")
                    }
                    .padding(.horizontal, 8)

                    if engine.bookmarkedChars.isEmpty {
                        Text("在输入法候选条点书签图标，即可把遇到的疑惑单字存到这里。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary.opacity(0.8))
                            .padding(.horizontal, 8)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 6)], spacing: 6) {
                            ForEach(engine.bookmarkedChars, id: \.self) { ch in
                                let isPicked = (model.selectedBookmarkChar == ch)
                                Button {
                                    model.selectBookmark(ch)
                                } label: {
                                    Text(ch)
                                        .font(.system(size: 15, weight: isPicked ? .bold : .medium))
                                        .foregroundStyle(isPicked ? .white : .primary)
                                        .frame(width: 40, height: 34)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(isPicked ? Color.orange : Color.primary.opacity(0.06))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 8)
                    }
                }
            }
            .padding(10)
        }
        .frame(width: 224)
    }

    private var detailPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let bookmarkChar = model.selectedBookmarkChar {
                    bookmarkDetailView(for: bookmarkChar)
                } else if let lesson = model.activeLesson {
                    lessonDetailView(lesson)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func lessonDetailView(_ lesson: ContrastLesson) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(lesson.title)
                    .font(.system(size: 24, weight: .bold))
                Text(lesson.category)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
            }

            Text(lesson.question)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)

            if let mistake = lesson.commonMistake {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.red)
                        .font(.system(size: 13))
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("常见直觉误区")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.red)
                        Text(mistake)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.primary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.red.opacity(0.07))
                )
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                    .font(.system(size: 13))
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("一句话看懂")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.green)
                    Text(lesson.takeaway)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.green.opacity(0.08))
            )

            Text(lesson.explanation)
                .font(.system(size: 13))
                .lineSpacing(4)
                .foregroundStyle(.primary.opacity(0.9))

            // 核对例字对照卡
            VStack(alignment: .leading, spacing: 8) {
                Text("98 五笔核对拆解")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)

                ForEach(lesson.samples) { sample in
                    HStack(alignment: .center, spacing: 12) {
                        Text(sample.char)
                            .font(.system(size: 26, weight: .bold))
                            .frame(width: 44, height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.055))
                            )

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text("全码 \(sample.code)")
                                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.primary)
                                if let short = sample.shortCode {
                                    Text("单字简码 \(short)")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                                }
                            }

                            HStack(spacing: 5) {
                                ForEach(sample.components, id: \.self) { comp in
                                    Text(comp)
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                                .fill(Color.primary.opacity(0.06))
                                        )
                                }
                            }

                            Text(sample.note)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                    )
                }
            }

            // 隔天自测验收题
            VStack(alignment: .leading, spacing: 4) {
                Text("隔天理解验收")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.orange)
                Text(lesson.checkQuestion)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.orange.opacity(0.08))
            )
        }
    }

    @ViewBuilder
    private func bookmarkDetailView(for ch: String) -> some View {
        HStack {
            Text(ch)
                .font(.system(size: 36, weight: .bold))
            Spacer()
            Button("取消收藏") {
                engine.toggleBookmark(for: ch)
                model.selectedBookmarkChar = nil
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }

        if let entry = engine.entry(for: ch) {
            HStack(spacing: 10) {
                Text("98 全码：\(entry.wubiFull.uppercased())")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                if let short = entry.wubiShort, short != entry.wubiFull {
                    Text("单字简码：\(short.uppercased())")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.accentColor)
                }
            }

            if entry.isVerified {
                Text(entry.ruleSummary)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
            } else {
                Text("该字的逐码部件尚未人工审核，为避免误导此处仅展示 98 编码，不强行编造部件名。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
        }

        if let matched = ExplorerCatalog.lesson(matching: ch) {
            Divider()
            Text("关联对照课")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            lessonDetailView(matched)
        }
    }
}
