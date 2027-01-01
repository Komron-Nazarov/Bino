import SwiftUI

struct SceneTheme: Equatable {
    let skyTop: Color
    let horizon: Color
    let ground: Color
    let horizonPosition: CGFloat

    // For drawings of houses.
    static let concrete = Color("Scene/Concrete")
    static let glass = Color("Scene/Glass")
    static let leaves = Color("Scene/Leaves")

    // Captions straight on the picture.
    static let caption = Color.white
    static let captionShadow = Color.black.opacity(Metrics.pressedOpacity)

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
