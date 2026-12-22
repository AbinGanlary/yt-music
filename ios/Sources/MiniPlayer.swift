import SwiftUI

/// The bar above the tabs: tap it or swipe it up for Now Playing, swipe sideways for the next or previous song.
struct MiniPlayer: View {
    @Environment(PlayerModel.self) private var player
    @Environment(\.colorScheme) private var scheme
    @Environment(\.look) private var look
    let open: () -> Void
    @State private var drag: CGSize = .zero

    var body: some View {
        let t = player.current
        let tint = PlayerTint(player.coverTint, dark: scheme == .dark)
        let liked = player.liked.contains(t.id)
        let shape = RoundedRectangle(cornerRadius: look == .minimal ? 6 : 30, style: .continuous)
        HStack(spacing: 4) {
            HStack(spacing: 12) {
                Cover(track: t, radius: 0).clipShape(Circle()).frame(width: 42, height: 42)
                    .padding(5)
                    .overlay { MiniRing(color: tint.color) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(t.artist).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens Now Playing")
            .accessibilityAction { open() }
            button(liked ? "heart.fill" : "heart", liked ? "Remove from liked" : "Like", liked ? tint.color : Color.primary) { player.toggleLike(t) }
            button(player.isPlaying ? "pause.fill" : "play.fill", player.isPlaying ? "Pause" : "Play", Color.primary) { player.toggle() }
            button("forward.fill", "Next", Color.primary) { player.next() }
        }
        .padding(.leading, 5).padding(.trailing, 8).padding(.vertical, 5)
        .background {
            if look == .minimal { shape.fill(Theme.surface) } else {
                shape.fill(.regularMaterial)
                shape.fill(LinearGradient(colors: [tint.color.opacity(0.34), tint.color.opacity(0.10)], startPoint: .leading, endPoint: .trailing))
            }
        }
        .overlay(shape.strokeBorder(Color.primary.opacity(0.1)))
        .shadow(color: Color.black.opacity(look == .minimal ? 0 : 0.14), radius: 14, y: 5)
        .animation(.easeOut(duration: 0.4), value: player.coverTint)
        .offset(drag)
        .contentShape(Rectangle())
        .onTapGesture { tap(); open() }
        .gesture(
            DragGesture(minimumDistance: 16)
                .onChanged { v in
                    let w = v.translation.width, h = v.translation.height
                    drag = abs(w) > abs(h) ? CGSize(width: max(-90, min(90, w * 0.6)), height: 0) : CGSize(width: 0, height: max(-40, min(0, h * 0.5)))
                }
                .onEnded { v in
                    let w = v.translation.width, h = v.translation.height
                    if abs(w) > abs(h) {
                        if w < -72 { tap(.medium); player.next() } else if w > 72 { tap(.medium); player.previous() }
                    } else if h < -36 { tap(.medium); open() }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { drag = .zero }
                }
        )
    }

    private func button(_ icon: String, _ name: String, _ color: Color, _ go: @escaping () -> Void) -> some View {
        Button { tap(); go() } label: {
            Image(systemName: icon).font(.title3).foregroundStyle(color).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

/// How far the song is, as a ring around the mini player's cover. It is its own view so only it redraws as the song plays.
struct MiniRing: View {
    @Environment(PlaybackClock.self) private var time
    let color: Color
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.15), lineWidth: 3)
            Circle().trim(from: 0, to: min(1, max(0, time.elapsed / max(1, time.duration))))
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(1.5)
        .accessibilityHidden(true)
    }
}

/// Leaves room at the bottom of a scrolling screen for the mini player, so the last rows are not hidden behind it.
struct MiniPlayerClearance: ViewModifier {
    @Environment(PlayerModel.self) private var player
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: player.hasTrack ? 96 : 0) }
    }
}
extension View {
    func miniPlayerClearance() -> some View { modifier(MiniPlayerClearance()) }
}
