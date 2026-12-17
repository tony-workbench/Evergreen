import SwiftUI

/// The sky a workout happens under: the one place Evergreen gets its colour from. It follows the hour of the workout
/// on screen, or the rain due on it, so a morning run and an evening run never look the same.
enum Sky: CaseIterable {
    case morning, noon, evening, rain

    /// The sky at an hour of the day: morning to 10, the middle of the day to 4 PM, evening after it.
    static func at(hour: Int) -> Sky {
        switch hour {
        case 4..<10: .morning
        case 10..<16: .noon
        default: .evening
        }
    }

    static func at(_ date: Date, calendar: Calendar) -> Sky { at(hour: calendar.component(.hour, from: date)) }

    /// The sky at a wall-clock time ("07:00").
    static func at(clock: String) -> Sky { at(hour: Int(clock.prefix(2)) ?? 12) }

    /// The flat colours of one sky. `bands` go from the top down; the words sit on the first one.
    struct Palette {
        let bands: [Color]
        let sun: Color?
        /// Far to near, never green, so the buddy stands out on them.
        let hills: [Color]
    }

    func palette(dark: Bool) -> Palette { dark ? darkPalette : lightPalette }

    /// The hill a small picture's white words stand on: the near one, and at night the far one, which stands out from
    /// the dark page around it.
    func wordHill(dark: Bool) -> Color {
        let hills = palette(dark: dark).hills
        return dark ? hills[0] : hills[hills.count - 1]
    }

    private var lightPalette: Palette {
        switch self {
        case .morning:
            Palette(
                bands: [.hex(0xBFE3F5), .hex(0xDDECEB), .hex(0xFFE0B5), .hex(0xFFC48F)], sun: .hex(0xFF8552),
                hills: [.hex(0xAFBCE0), .hex(0x8593C6), .hex(0x4F5D98)])
        case .noon:
            Palette(
                bands: [.hex(0xA5DAF4), .hex(0xBCE4F7), .hex(0xD2EDFA), .hex(0xE6F5FC)], sun: .hex(0xFFD04F),
                hills: [.hex(0xF8E2A6), .hex(0xEFC76F), .hex(0x94631A)])
        case .evening:
            Palette(
                bands: [.hex(0xCDBDEB), .hex(0xEDBBD0), .hex(0xFFC1A1), .hex(0xFFA678)], sun: .hex(0xF2664A),
                hills: [.hex(0xB79CD2), .hex(0x8C6AB0), .hex(0x5A3F84)])
        case .rain:
            Palette(
                bands: [.hex(0xB3C6D7), .hex(0xC0D1DF), .hex(0xCDDBE6), .hex(0xDAE5ED)], sun: nil,
                hills: [.hex(0xA3B2C6), .hex(0x788AA2), .hex(0x4A5A72)])
        }
    }

    private var darkPalette: Palette {
        switch self {
        case .morning: Palette(bands: [.hex(0x1A2144), .hex(0x2E2F5F), .hex(0x6B4168), .hex(0xB8605C)], sun: .hex(0xFF9A6B), hills: Self.nightHills)
        case .noon: Palette(bands: [.hex(0x17305A), .hex(0x1F4272), .hex(0x2A588B), .hex(0x3A719F)], sun: .hex(0xFFD77A), hills: Self.nightHills)
        case .evening: Palette(bands: [.hex(0x231C50), .hex(0x44306F), .hex(0x853F73), .hex(0xC4605F)], sun: .hex(0xFFB37A), hills: Self.nightHills)
        case .rain: Palette(bands: [.hex(0x1F2A3F), .hex(0x2A384F), .hex(0x364860), .hex(0x445A72)], sun: nil, hills: Self.nightHills)
        }
    }

    private static let nightHills: [Color] = [.hex(0x454A78), .hex(0x343963), .hex(0x232849)]
}

extension Color {
    fileprivate static func hex(_ value: UInt32) -> Color {
        Color(red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

/// The picture: flat bands of sky, the sun or a cloud, and three hills. Everything drawn stays in the bottom `picture`
/// points, so words above it always sit on one plain colour.
struct SkyPicture: View, @MainActor Animatable {
    let sky: Sky
    let picture: CGFloat
    /// How far the sun is up, 0 (behind the hills) to 1, its place.
    var rise: CGFloat = 1
    /// How far the rain has fallen, 0 to 1; at 1 every drop is where another one began, so it can go on without a jump.
    var fall: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(rise, fall) }
        set { (rise, fall) = (newValue.first, newValue.second) }
    }
    @Environment(\.colorScheme) private var scheme

    /// Under this width the sun or the cloud is in the middle, so a small tile never cuts it.
    private static let narrow: CGFloat = 120
    /// How far under its place the sun starts, as a share of the picture.
    private static let sunSet: CGFloat = 0.5
    /// Drops fall through this share of the picture, from under the headline to behind the hills, and start again.
    private static let rainShare: CGFloat = 0.9
    /// The drawing itself, in shares of the picture: where the bands above the first start, how far their edges swing,
    /// the sun's radius and the cloud's size.
    private static let bandTops: [CGFloat] = [1.0, 0.76, 0.52]
    private static let bandSwing: CGFloat = 0.06
    private static let sunRadius: CGFloat = 0.2
    private static let cloudSize = CGSize(width: 0.72, height: 0.34)
    /// How strong the white of the cloud and the rain is, by day and by night, and a drop's width in points.
    private static let rainLight = (day: 0.9, night: 0.35)
    private static let dropWidth: CGFloat = 2.5

    var body: some View {
        Canvas { context, size in
            let colours = sky.palette(dark: scheme == .dark)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colours.bands[0]))
            for (colour, share) in zip(colours.bands.dropFirst(), Self.bandTops) {
                let y = size.height - picture * share
                context.fill(wave(y, rise: picture * Self.bandSwing, in: size), with: .color(colour))
            }
            if let sun = colours.sun {
                let radius = picture * Self.sunRadius
                let centre = CGPoint(
                    x: size.width * (size.width < Self.narrow ? 0.5 : 0.78), y: size.height - picture * ((sky == .noon ? 0.76 : 0.5) - (1 - rise) * Self.sunSet)
                )
                context.fill(Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)), with: .color(sun))
            } else {
                rain(in: &context, size: size)
            }
            hills(colours.hills, in: &context, size: size)
        }
        .accessibilityHidden(true)
    }

    private func wave(_ y: CGFloat, rise: CGFloat, in size: CGSize) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: y + rise))
            path.addCurve(
                to: CGPoint(x: size.width, y: y + rise),
                control1: CGPoint(x: size.width * 0.33, y: y - rise), control2: CGPoint(x: size.width * 0.66, y: y + rise * 3))
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height))
            path.closeSubpath()
        }
    }

    /// Far, middle and near: where each starts, peaks and ends, as shares of the picture's height.
    private static let shapes: [(left: CGFloat, first: CGFloat, second: CGFloat, right: CGFloat)] = [
        (0.36, 0.66, 0.2, 0.5), (0.2, 0.52, 0.14, 0.34), (0.16, 0.0, 0.26, 0.15),
    ]

    private func hills(_ colours: [Color], in context: inout GraphicsContext, size: CGSize) {
        for (colour, shape) in zip(colours, Self.shapes) {
            let path = Path { path in
                path.move(to: CGPoint(x: 0, y: size.height - picture * shape.left))
                path.addCurve(
                    to: CGPoint(x: size.width, y: size.height - picture * shape.right),
                    control1: CGPoint(x: size.width * 0.35, y: size.height - picture * shape.first),
                    control2: CGPoint(x: size.width * 0.62, y: size.height - picture * shape.second))
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: 0, y: size.height))
                path.closeSubpath()
            }
            context.fill(path, with: .color(colour))
        }
    }

    /// One cloud and a few drops, each a short slanted line.
    private func rain(in context: inout GraphicsContext, size: CGSize) {
        let light = Color.white.opacity(scheme == .dark ? Self.rainLight.night : Self.rainLight.day)
        let width = picture * Self.cloudSize.width
        let cloud = CGRect(
            x: size.width < Self.narrow ? (size.width - width) / 2 : size.width * 0.56, y: size.height - picture * 0.94, width: width,
            height: picture * Self.cloudSize.height)
        var shape = Path(
            roundedRect: CGRect(x: cloud.minX, y: cloud.midY - picture * 0.02, width: cloud.width, height: cloud.height * 0.56),
            cornerRadius: cloud.height * 0.28)
        shape.addEllipse(in: CGRect(x: cloud.minX + cloud.width * 0.2, y: cloud.minY, width: cloud.height, height: cloud.height))
        shape.addEllipse(
            in: CGRect(x: cloud.minX + cloud.width * 0.5, y: cloud.minY + cloud.height * 0.2, width: cloud.height * 0.76, height: cloud.height * 0.76))
        var drops = Path()
        for (x, y) in [
            (0.06, 0.48), (0.08, 0.86), (0.2, 0.3), (0.3, 0.1), (0.36, 0.66), (0.45, 0.8), (0.5, 0.22),
            (0.64, 0.5), (0.7, 0.05), (0.78, 0.4), (0.88, 0.56), (0.95, 0.74),
        ] {
            let height = y - fall * Self.rainShare
            let top = CGPoint(x: size.width * x, y: size.height - picture * (height < 0 ? height + Self.rainShare : height))
            drops.move(to: top)
            drops.addLine(to: CGPoint(x: top.x - picture * 0.035, y: top.y + picture * 0.1))
        }
        context.stroke(drops, with: .color(light), style: StrokeStyle(lineWidth: Self.dropWidth, lineCap: .round))
        context.fill(shape, with: .color(light))
    }
}

/// A day's small picture: its sky, and what is said about it on the near hill. With no words, only the picture.
struct SkyTile: View {
    static let width: CGFloat = 44
    static let height: CGFloat = 56
    private static let picture: CGFloat = 46

    let sky: Sky

    var body: some View {
        SkyPicture(sky: sky, picture: Self.picture)
            .frame(width: Self.width, height: Self.height)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusButton, style: .continuous))
    }
}
