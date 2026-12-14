import Foundation

/// 单个部件对应的真实笔画索引集合与质心坐标（Make Me a Hanzi 1024×1024 坐标系）。
public struct StrokeCluster: Codable, Equatable, Sendable {
    public let indices: [Int]
    public let centroid: [Double]

    public var centroidX: Double { centroid.count > 0 ? centroid[0] : 512.0 }
    public var centroidY: Double { centroid.count > 1 ? centroid[1] : 512.0 }
}

/// 单字的真实矢量笔画库条目（源自 Make Me a Hanzi 开源笔画数据）。
public struct CharacterStrokeData: Codable, Equatable, Identifiable, Sendable {
    public var id: String { char }
    public let char: String
    public let strokes: [String]
    public let stepStrokeGroups: [StrokeCluster]
    public let skippedStrokeGroups: [StrokeCluster]
}

/// 负责加载内置的矢量笔画分组数据。
public enum StrokeDataStore {
    public static func loadBundledDemo() -> [String: CharacterStrokeData] {
        guard let url = Bundle.module.url(forResource: "stroke_groups_demo", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let items = try? JSONDecoder().decode([CharacterStrokeData].self, from: data) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: items.map { ($0.char, $0) })
    }
}
