import SwiftUI

/// 极简 SVG 路径解析器，专门解析 Make Me a Hanzi 矢量笔画（支持 M/L/Q/C/Z 指令）
/// 并自动将 Make Me a Hanzi 坐标（1024×1024，Y 轴朝上，基线 900）映射为 SwiftUI 屏幕坐标。
public enum HanziSVGPathParser {
    public static func parse(svgPath: String, in rect: CGRect) -> Path {
        var path = Path()
        let tokens = tokenize(svgPath)
        var i = 0
        var currentCmd: String = ""

        let scaleX = rect.width / 1024.0
        let scaleY = rect.height / 1024.0

        func mapPoint(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(
                x: rect.minX + CGFloat(x) * scaleX,
                y: rect.minY + CGFloat(900.0 - y) * scaleY
            )
        }

        func nextDouble() -> Double? {
            guard i < tokens.count, let v = Double(tokens[i]) else { return nil }
            i += 1
            return v
        }

        while i < tokens.count {
            let tok = tokens[i]
            if tok.count == 1, let ch = tok.first, ch.isLetter {
                currentCmd = tok
                i += 1
                if currentCmd == "Z" || currentCmd == "z" {
                    path.closeSubpath()
                }
                continue
            }

            switch currentCmd {
            case "M":
                guard let x = nextDouble(), let y = nextDouble() else { i += 1; continue }
                path.move(to: mapPoint(x, y))
                currentCmd = "L"
            case "L":
                guard let x = nextDouble(), let y = nextDouble() else { i += 1; continue }
                path.addLine(to: mapPoint(x, y))
            case "Q":
                guard let cx = nextDouble(), let cy = nextDouble(),
                      let x = nextDouble(), let y = nextDouble() else { i += 1; continue }
                path.addQuadCurve(to: mapPoint(x, y), control: mapPoint(cx, cy))
            case "C":
                guard let c1x = nextDouble(), let c1y = nextDouble(),
                      let c2x = nextDouble(), let c2y = nextDouble(),
                      let x = nextDouble(), let y = nextDouble() else { i += 1; continue }
                path.addCurve(to: mapPoint(x, y), control1: mapPoint(c1x, c1y), control2: mapPoint(c2x, c2y))
            default:
                i += 1
            }
        }

        return path
    }

    private static func tokenize(_ raw: String) -> [String] {
        var result: [String] = []
        var current = ""

        for ch in raw {
            if ch.isLetter {
                if !current.isEmpty {
                    result.append(current)
                    current = ""
                }
                result.append(String(ch))
            } else if ch == " " || ch == "," || ch == "\n" || ch == "\t" {
                if !current.isEmpty {
                    result.append(current)
                    current = ""
                }
            } else if ch == "-" {
                if !current.isEmpty {
                    result.append(current)
                }
                current = "-"
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }
}

/// 将一组真实 Make Me a Hanzi 矢量笔画渲染为一个独立可平移/缩放/染色的 SwiftUI 图形。
public struct HanziStrokeClusterView: View {
    public let strokePaths: [String]
    public let color: Color
    public let size: CGFloat

    public init(strokePaths: [String], color: Color, size: CGFloat) {
        self.strokePaths = strokePaths
        self.color = color
        self.size = size
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let rect = CGRect(origin: .zero, size: canvasSize)
            for svg in strokePaths {
                let path = HanziSVGPathParser.parse(svgPath: svg, in: rect)
                context.fill(path, with: .color(color))
            }
        }
        .frame(width: size, height: size)
    }
}
