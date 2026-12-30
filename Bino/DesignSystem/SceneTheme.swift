import SwiftUI

struct SceneTheme: Equatable {
    let skyTop: Color
    let horizon: Color
    let ground: Color
    let horizonPosition: CGFloat

    static let day = SceneTheme(
        skyTop: Color("Scene/DaySkyTop"),
        horizon: Color("Scene/DayHorizon"),
        ground: Color("Scene/DayGround"),
        horizonPosition: 0.6
    )

    static let evening = SceneTheme(
        skyTop: Color("Scene/EveningSkyTop"),
        horizon: Color("Scene/EveningHorizon"),
        ground: Color("Scene/EveningGround"),
        horizonPosition: 0.6
    )
}
