import SwiftUI
import UsageCore

/// The day's winner over the arena; a click saves its picture.
struct CeremonyBanner: View {
    let ceremony: Ceremony
    let save: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let name = LiteTools.shortName(ceremony.winner).uppercased(with: Locale(identifier: "en_US"))
        Button(action: save) {
            VStack(spacing: 5) {
                PixelText(text: name, pixel: PixelText.fit(name, sizes: [4, 3.5, 3], width: 230), color: LiteTools.color(ceremony.winner))
                Text(L("won the day, \(ceremony.points.formatted(.number.locale(locale))) points"))
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Ink.text).padding(.top, 2)
                ForEach(ceremony.lines(locale), id: \.self) { Text($0).font(.system(size: 10.5)).foregroundStyle(Ink.second) }
                if let belt = ceremony.belt {
                    Text(L("\(LiteTools.shortName(belt)) takes the week's belt")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Ink.sun)
                }
            }
            .lineLimit(1)
            .padding(.vertical, 10)
            .frame(width: 262)
            .background(Ink.well)
            .overlay(Rectangle().strokeBorder(Ink.sun, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Click to save as a picture"))
    }
}

extension Ceremony {
    /// The day's best marks, as far as they were seen.
    func lines(_ locale: Locale) -> [String] {
        [marks?.hardest.map { L("Hardest blow: \(Format.tokens($0.value, locale: locale)), \(LiteTools.shortName($0.tool))") },
         marks?.combo.flatMap { $0.value > 1 ? L("Longest combo: x\(String($0.value)), \(LiteTools.shortName($0.tool))") : nil }].compactMap(\.self)
    }
}

/// The picture to share: the winner in the day's arena.
struct CeremonyCard: View {
    let ceremony: Ceremony
    private let scene: CGImage?
    private static let side: CGFloat = 540

    private init(_ ceremony: Ceremony) {
        self.ceremony = ceremony
        let fight = Fight(seed: 11)
        let corners = Standings.cast([ceremony.winner]).map {
            Corner(tool: $0, isAwake: true, hasBelt: $0 == ceremony.belt)
        }
        fight.update(corners: corners, leader: nil, lava: 0)
        fight.celebrate(team: corners.firstIndex { $0.tool == ceremony.winner })
        // A moment with fireworks in the sky.
        for _ in 0..<250 where fight.rings.count < 3 { fight.step(40) }
        let evening = ArenaPlace(at: ceremony.date)
        scene = ArenaPicture(place: ArenaPlace(ground: evening.ground, light: .moon)).frame(of: fight).image()
    }

    var body: some View {
        VStack(spacing: 0) {
            CeremonyBanner(ceremony: ceremony) {}.scaleEffect(1.5).frame(width: Self.side, height: 190)
            if let scene {
                Image(decorative: scene, scale: 1).interpolation(.none).resizable()
                    .frame(width: CGFloat(Raster.columns) * 4, height: CGFloat(Raster.rows) * 4)
            }
            HStack {
                Text(ceremony.date, format: .dateTime.day().month(.wide).year())
                Spacer()
                Text(verbatim: "Burnrate Lite")
            }
            .font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.second).padding(.horizontal, 24).frame(height: 50)
        }
        .frame(width: Self.side, height: Self.side)
        .background(Ink.well)
    }

    @MainActor static func picture(_ ceremony: Ceremony, locale: Locale) -> Data? {
        let renderer = ImageRenderer(content: CeremonyCard(ceremony).environment(\.locale, locale).environment(\.colorScheme, .dark))
        renderer.scale = 2
        renderer.isOpaque = true
        return renderer.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }
}
