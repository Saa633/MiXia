enum Skin: String, CaseIterable, Sendable {
    case ocean, graphite, violet, mist
    var title: String {
        switch self {
        case .ocean: "深海蓝"
        case .graphite: "石墨黑钛"
        case .violet: "暮紫极光"
        case .mist: "雾白玻璃"
        }
    }
    var detail: String {
        switch self {
        case .ocean: "深蓝玻璃与天蓝色匙孔光，搭配由浅入深的蓝色按钮。"
        case .graphite: "深空灰转盘配香槟色光点，按钮使用暖金色和深色文字。"
        case .violet: "紫罗兰面板映出蜜桃和天蓝光斑，按钮从紫色过渡到兰粉色。"
        case .mist: "暖色微光透过雾白面板，白瓷转盘搭配薄荷绿到天蓝色的渐变。"
        }
    }
}
