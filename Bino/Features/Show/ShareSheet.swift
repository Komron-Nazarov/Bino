import BinoCore
import SwiftUI

// A card of the flat to send: picture or PDF. Nothing leaves the phone except through the system menu.
struct FlatCard: View {
    @Environment(\.theme) private var theme
    let item: BoardUnit
    let house: House
    let apartment: ApartmentViewModel
    let photo: CGImage?

    static let size = CGSize(width: 420, height: 668)

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.m) {
            Group {
                if let photo {
                    Image(decorative: photo, scale: 1).resizable().scaledToFill()
                } else {
                    Image("House-\(house.type.id)").resizable().scaledToFill()
                }
            }
            .frame(width: Self.size.width, height: 300)
            .clipped()
            VStack(alignment: .leading, spacing: Metrics.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Strings.Sales.title(item.unit)).font(Typography.title)
                    Spacer()
                    Text(Formats.money(item.price)).font(Typography.title)
                }
                Text("\(house.type.name) · \(Strings.Sales.place(item.unit, in: house))").font(Typography.detail)
                Text("\(Formats.area(item.area)) · \(Strings.Sales.kind(item)) · \(Strings.Show.windows(house.windowSides(of: item.unit)))").font(Typography.detail)
            }
            .padding(.horizontal, Metrics.Space.l)
            PlanCanvas(model: apartment).frame(height: 250).padding(.horizontal, Metrics.Space.s)
            HStack {
                Text(Strings.appName).font(Typography.control)
                Spacer()
                Text(Strings.demoData).font(Typography.caption)
            }
            .foregroundStyle(theme.textSecondary)
            .padding(.horizontal, Metrics.Space.l)
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.text)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(theme.surface)
        .dynamicTypeSize(.large)
    }
}

struct ShareSheet: View {
    let model: MainViewModel
    let apartment: ApartmentViewModel
    let scene: SceneController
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
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.Radius.control, style: .continuous))
                        .accessibilityLabel(model.selectedUnit.map(Strings.Sales.spoken) ?? "")
                } else if hasFailed {
                    Label(Strings.Show.failed, systemImage: "exclamationmark.triangle")
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: Metrics.sketch)
                }
            } footer: {
                SectionHeader(text: Strings.Show.shareNote)
            }
            if let files {
                Section {
                    ShareLink(item: files.image) { Label(Strings.Show.picture, systemImage: "photo") }
                    ShareLink(item: files.document) { Label(Strings.Show.document, systemImage: "doc.richtext") }
                }
            }
        }
        .task { await make() }
    }

    private func make() async {
        guard let item = model.selectedUnit, apartment.unit?.number == item.unit.number else { return hasFailed = true }
        let photo = await scene.photo()
        let card = FlatCard(item: item, house: model.plan.house, apartment: apartment, photo: photo).environment(\.theme, Theme(id: .day)).environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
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
