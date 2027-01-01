import BinoCore
import SwiftUI

// A card of the flat to send: picture or PDF. Nothing leaves the phone except through the system menu.
struct FlatCard: View {
    @Environment(\.theme) private var theme
    let item: BoardUnit
    let house: House
    let apartment: ApartmentViewModel
    let photo: CGImage?

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.m) {
            Group {
                if let photo {
                    Image(decorative: photo, scale: 1).resizable().scaledToFill()
                } else {
                    Image("House-\(house.type.id)").resizable().scaledToFill()
                }
            }
            .frame(width: Metrics.Card.size.width - Metrics.Card.frame * 2, height: Metrics.Card.photo)
            .clipped()
            .overlay(alignment: .bottom) { theme.line.frame(height: Metrics.hairline) }
            .padding([.top, .horizontal], Metrics.Card.frame)
            VStack(alignment: .leading, spacing: Metrics.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Strings.Sales.title(item.unit)).font(Typography.stamp)
                    Spacer()
                    Text(Formats.money(item.price)).font(Typography.stamp)
                }
                Text("\(Strings.Sales.place(item.unit, in: house).capitalizedFirst) · \(Strings.Show.windows(house.windowSides(of: item.unit)))").font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, Metrics.Space.xl)
            PlanCanvas(model: apartment).frame(height: Metrics.Card.plan).padding(.horizontal, Metrics.Space.l)
            stamp
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.text)
        .frame(width: Metrics.Card.size.width, height: Metrics.Card.size.height)
        .background(theme.surface)
        .overlay { Rectangle().inset(by: Metrics.Card.frame).strokeBorder(theme.line, lineWidth: Metrics.hairline) }
        .dynamicTypeSize(.large)
    }

    // The corner stamp of a drawing: who, which house, what flat.
    private var stamp: some View {
        HStack(spacing: Metrics.Space.m) {
            Glyph(size: Metrics.touchTarget)
            VStack(alignment: .leading, spacing: 0) {
                Text(Strings.appName).font(Typography.title)
                Text(Strings.demoData).font(Typography.detail).foregroundStyle(theme.textSecondary)
            }
            .fixedSize()
            theme.line.frame(width: Metrics.hairline)
            VStack(alignment: .leading, spacing: 0) {
                Text(house.type.name).font(Typography.title)
                Text("\(Formats.area(item.area)) · \(Strings.Sales.kind(item))").font(Typography.detail).foregroundStyle(theme.textSecondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(Typography.tightScale)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: Metrics.Card.stamp)
        .overlay(alignment: .top) { theme.line.frame(height: Metrics.hairline) }
        .overlay(alignment: .bottom) { theme.line.frame(height: Metrics.hairline) }
        .padding(.horizontal, Metrics.Space.xl)
    }
}

struct ShareSheet: View {
    let model: MainViewModel
    let apartment: ApartmentViewModel
    let scene: SceneController
    @Environment(\.theme) private var theme
    @State private var files: (image: URL, document: URL)?
    @State private var preview: UIImage?
    @State private var hasFailed = false

    var body: some View {
        SheetFrame(title: Strings.Show.share) {
            Section {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .clipShape(Shapes.card)
                        .accessibilityLabel(model.selectedUnit.map(Strings.Sales.spoken) ?? "")
                } else if hasFailed {
                    Label { Text(Strings.Show.failed) } icon: { Image(systemName: Symbols.failure).foregroundStyle(theme.error) }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: Metrics.sketch)
                }
            } footer: {
                SectionHeader(text: Strings.Show.shareNote)
            }
            if let files {
                Section {
                    ShareLink(item: files.image) { Label(Strings.Show.picture, systemImage: Symbols.picture) }
                    ShareLink(item: files.document) { Label(Strings.Show.document, systemImage: Symbols.document) }
                }
            }
        }
        .task { await make() }
    }

    private func make() async {
        guard let item = model.selectedUnit, apartment.unit?.number == item.unit.number else { return hasFailed = true }
        let photo = await scene.photo()
        let card = FlatCard(item: item, house: model.plan.house, apartment: apartment, photo: photo).environment(\.theme, Theme(id: .day)).environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: card)
        renderer.scale = Metrics.Card.scale
        let folder = URL.temporaryDirectory.appending(path: "cards"), name = "Bino, \(Strings.Sales.title(item.unit))"
        let image = folder.appending(path: name + ".jpg"), document = folder.appending(path: name + ".pdf")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard let picture = renderer.uiImage, let data = picture.jpegData(compressionQuality: 0.9) else { return hasFailed = true }
            try data.write(to: image)
            var isDone = false
            renderer.render { size, draw in
                var page = CGRect(origin: .zero, size: size)
                guard let context = CGContext(document as CFURL, mediaBox: &page, nil) else { return }
                context.beginPDFPage(nil)
                draw(context)
                context.endPDFPage()
                context.closePDF()
                isDone = true
            }
            guard isDone else { return hasFailed = true }
            (preview, files) = (picture, (image, document))
        } catch {
            hasFailed = true
        }
    }
}
