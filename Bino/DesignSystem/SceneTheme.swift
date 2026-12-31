import SwiftUI

struct SceneTheme: Equatable {
    let skyTop: Color
    let horizon: Color
    let ground: Color
    let horizonPosition: CGFloat

    static let day = SceneTheme(
        skyTop: Color("Scene/LoadingDayTop"),
        horizon: Color("Scene/LoadingDayHorizon"),
        ground: Color("Scene/LoadingDayGround"),
        horizonPosition: 0.6
    )

    static let evening = SceneTheme(
        skyTop: Color("Scene/LoadingEveningTop"),
        horizon: Color("Scene/LoadingEveningHorizon"),
        ground: Color("Scene/LoadingEveningGround"),
        horizonPosition: 0.6
    )
}
