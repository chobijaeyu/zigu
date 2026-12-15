import SwiftUI
import ZiguEngine

public extension WubiZone {
    var tintColor: Color {
        switch self {
        case .heng: return Color(red: 0.88, green: 0.45, blue: 0.22) // 横：暖陶橙
        case .shu:  return Color(red: 0.16, green: 0.62, blue: 0.47) // 竖：青竹绿
        case .pie:  return Color(red: 0.20, green: 0.50, blue: 0.86) // 撇：群青蓝
        case .na:   return Color(red: 0.49, green: 0.36, blue: 0.84) // 捺：靛紫
        case .zhe:  return Color(red: 0.82, green: 0.30, blue: 0.52) // 折：胭脂红
        }
    }
}
