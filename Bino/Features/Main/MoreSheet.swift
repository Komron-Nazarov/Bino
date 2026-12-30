import SwiftUI

struct MoreSheet: View {
    let model: MainViewModel
    let apartment: ApartmentViewModel

    var body: some View {
        SheetFrame(title: Strings.mode(model.mode)) {
            switch model.mode {
            case .project: ProjectMore(model: model)
            case .construction: ConstructionMore(model: model)
            case .sales: SalesMore(model: model)
            case .apartment: ApartmentMore(model: model, apartment: apartment)
            }
        }
        .presentationDetents([.medium, .large])
    }
}
