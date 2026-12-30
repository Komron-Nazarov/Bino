import SwiftUI

struct AppMark: View {
    var body: some View {
        Image(.mark)
            .resizable()
            .clipShape(RoundedRectangle(cornerRadius: Metrics.Radius.icon, style: .continuous))
    }
}
