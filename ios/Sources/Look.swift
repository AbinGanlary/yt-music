import SwiftUI
import CoreImage

/// How the app looks (Settings → Appearance → Look).
enum AppLook: String, CaseIterable, Sendable {
    case standard, vinyl, glass, minimal

    var name: String {
        switch self {
        case .standard: return "Default"
        case .vinyl: return "Vinyl"
        case .glass: return "Glass"
        case .minimal: return "Minimal"
        }
    }
    var note: String {
        switch self {
        case .standard: return "The cover's colours drift behind Now Playing."
        case .vinyl: return "Now Playing shows a record that turns while the song plays."
        case .glass: return "Frosted panels, and every screen takes a hint of the cover's colour."
        case .minimal: return "Flat background, square corners, no glow or shadows."
        }
    }
    /// Corner rounding for covers and cards.
    func radius(_ r: CGFloat) -> CGFloat { self == .minimal ? min(r, 3) : r }
}

private struct LookKey: EnvironmentKey { static let defaultValue: AppLook = .standard }
extension EnvironmentValues {
    var look: AppLook {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

/// A colour taken from a cover, made readable before it is used on buttons and sliders.
struct RGB: Equatable, Sendable {
    var r: Double, g: Double, b: Double

    static let white = RGB(r: 1, g: 1, b: 1)
    static let black = RGB(r: 0, g: 0, b: 0)
    static func background(dark: Bool) -> RGB { dark ? RGB(r: 12 / 255, g: 12 / 255, b: 15 / 255) : RGB(r: 244 / 255, g: 241 / 255, b: 236 / 255) }

    var color: Color { Color(red: r, green: g, blue: b) }

    /// Relative luminance and contrast ratio, as in WCAG.
    var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
    func contrast(_ o: RGB) -> Double {
        let a = luminance, b = o.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
    func mixed(_ o: RGB, _ k: Double) -> RGB { RGB(r: r + (o.r - r) * k, g: g + (o.g - g) * k, b: b + (o.b - b) * k) }

    /// Lightened (dark theme) or darkened (light theme) just enough to stand out from the background, at least 3.5 to 1.
    func legible(dark: Bool) -> RGB {
        let bg = RGB.background(dark: dark), toward = dark ? RGB.white : RGB.black
        var out = self, k = 0.0
        while out.contrast(bg) < 3.5, k < 1 {
            k += 0.05
            out = mixed(toward, k)
        }
        return out
    }
    /// Black or white, whichever reads better on top of this colour.
    var ink: Color { contrast(.black) >= contrast(.white) ? .black : .white }
}

/// The colours the player's controls use: from the cover, or the app's accent when the cover has no strong colour.
struct PlayerTint {
    let color: Color
    let ink: Color
    init(_ cover: RGB?, dark: Bool) {
        if let c = cover?.legible(dark: dark) { color = c.color; ink = c.ink } else { color = Theme.accent; ink = .black }
    }
}

/// Small blurred copies of covers. The blur is done once here, so the moving backdrop only has to move a picture.
enum SoftCover {
    static func load(_ thumbnail: URL?) async -> UIImage? {
        guard let u = sizedURL(thumbnail?.absoluteString, 120) ?? thumbnail,
              let (d, _) = try? await URLSession.shared.data(from: u),
              let cg = UIImage(data: d)?.cgImage else { return nil }
        let src = CIImage(cgImage: cg)
        let soft = src.clampedToExtent().applyingGaussianBlur(sigma: Double(cg.width) * 0.12).cropped(to: src.extent)
        guard let out = CIContext().createCGImage(soft, from: src.extent) else { return nil }
        return UIImage(cgImage: out)
    }
}

/// The cover's colours, blurred, slowly drifting behind the player. They swell on each beat when the song's beat is known.
struct CoverBackdrop: View {
    @Environment(PlayerModel.self) private var player
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var soft: UIImage?

    var body: some View {
        let t = player.current
        ZStack {
            Theme.bg
            if look != .minimal {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { ctx in
                    let s = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate
                    let beat = reduceMotion ? 0 : player.beatPulse
                    Color.clear
                        .overlay {
                            if let img = soft { Image(uiImage: img).resizable().scaledToFill() } else { t.art }
                        }
                        .scaleEffect(1.45 + 0.08 * sin(s / 9) + 0.05 * beat)
                        .rotationEffect(.degrees(10 * sin(s / 14)))
                        .offset(x: 26 * sin(s / 11), y: 34 * cos(s / 13))
                        .opacity(0.6 + 0.12 * beat)
                }
                LinearGradient(colors: [Theme.bg.opacity(0.25), Theme.bg.opacity(0.88)], startPoint: .top, endPoint: .bottom)
            }
        }
        .clipped()
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task(id: t.id) {
            let img = await SoftCover.load(t.thumbnail)
            if !Task.isCancelled { soft = img }
        }
    }
}

/// The background of every ordinary screen: plain, or with a hint of the cover's colour in the Glass look.
struct ScreenBackdrop: View {
    @Environment(PlayerModel.self) private var player: PlayerModel?
    @Environment(\.look) private var look
    var body: some View {
        ZStack {
            Theme.bg
            if look == .glass, let c = player?.coverTint {
                LinearGradient(colors: [c.color.opacity(0.32), c.color.opacity(0.06)], startPoint: .topLeading, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    func screenBackground() -> some View { background { ScreenBackdrop() } }

    /// A frosted panel around the player's controls, in the Glass look only.
    @ViewBuilder func glassPanel(_ look: AppLook) -> some View {
        if look == .glass {
            padding(.vertical, 14)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
                .padding(.horizontal, 10)
        } else { self }
    }
}

/// The big picture in Now Playing: the cover, or a turning record in the Vinyl look.
struct CoverStage: View {
    @Environment(PlayerModel.self) private var player
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let still = reduceMotion || !player.isPlaying || (look != .vinyl && player.beat == nil)
        TimelineView(.animation(minimumInterval: look == .vinyl ? nil : 1 / 30, paused: still)) { _ in
            if look == .vinyl {
                record.rotationEffect(.degrees(reduceMotion ? 0 : (player.livePosition * 40).truncatingRemainder(dividingBy: 360)))
                    .shadow(color: .black.opacity(0.45), radius: 24, y: 14)
            } else {
                BigCover(track: player.current, radius: 18)
                    .shadow(color: .black.opacity(look == .minimal ? 0 : 0.45), radius: 28, y: 16)
                    .scaleEffect(still || look == .minimal ? 1 : 1 + 0.015 * player.beatPulse)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .scaleEffect(player.isPlaying ? 1 : 0.92)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.75), value: player.isPlaying)
    }

    private var record: some View {
        GeometryReader { g in
            let w = min(g.size.width, g.size.height)
            ZStack {
                Circle().fill(Color(white: 0.07))
                ForEach(0..<9, id: \.self) { i in
                    Circle().strokeBorder(Color.white.opacity(i % 3 == 0 ? 0.10 : 0.05), lineWidth: 1).padding(w * CGFloat(0.02 + 0.025 * Double(i)))
                }
                Circle().fill(AngularGradient(colors: [.white.opacity(0.14), .clear, .white.opacity(0.10), .clear, .white.opacity(0.14)], center: .center))
                BigCover(track: player.current, radius: 0).frame(width: w * 0.52, height: w * 0.52).clipShape(Circle())
                Circle().fill(Color(white: 0.07)).frame(width: w * 0.05, height: w * 0.05)
            }
            .frame(width: w, height: w)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// A cover sharp enough for the full width of the phone, over the small one that is usually loaded already.
struct BigCover: View {
    let track: Track
    var radius: CGFloat
    @Environment(\.look) private var look
    var body: some View {
        let big = sizedURL(track.thumbnail?.absoluteString, 1000)
        Cover(track: track, radius: radius)
            .overlay { Color.clear.overlay { CachedImage(url: big).id(big) }.clipShape(RoundedRectangle(cornerRadius: look.radius(radius), style: .continuous)) }
    }
}

/// One choice in Settings → Appearance → Look, with a tiny drawing of it.
struct LookTile: View {
    let look: AppLook
    let on: Bool
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(look == .minimal ? AnyShapeStyle(Theme.bg) : AnyShapeStyle(LinearGradient(colors: [Theme.accent.opacity(0.75), .indigo.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                switch look {
                case .vinyl:
                    Circle().fill(.black).frame(width: 36, height: 36)
                        .overlay { Circle().fill(Theme.accent).frame(width: 15, height: 15) }
                case .glass:
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.ultraThinMaterial).frame(width: 44, height: 34)
                case .minimal:
                    Rectangle().fill(Color.primary.opacity(0.75)).frame(width: 30, height: 30)
                case .standard:
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.9)).frame(width: 32, height: 32)
                }
            }
            .frame(height: 62)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Color.primary : Color.primary.opacity(0.15), lineWidth: on ? 2.5 : 1))
            Text(look.name).font(.caption.weight(on ? .bold : .regular)).foregroundStyle(on ? Color.primary : Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Settings → Appearance → Look: the four looks side by side, and what the chosen one does.
struct LookPicker: View {
    @AppStorage("look") private var look: AppLook = .standard
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Look")
            HStack(spacing: 10) {
                ForEach(AppLook.allCases, id: \.self) { l in
                    Button { look = l; tap() } label: { LookTile(look: l, on: look == l) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(look == l ? .isSelected : [])
                }
            }
            Text(look.note).font(.footnote).foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 6)
    }
}
