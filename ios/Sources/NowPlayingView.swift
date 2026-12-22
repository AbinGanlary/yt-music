import SwiftUI
import AVKit

struct NowPlayingView: View {
    private enum Page { case cover, lyrics, queue }
    @Environment(PlayerModel.self) private var player
    @Environment(\.colorScheme) private var scheme
    @Environment(\.look) private var look
    @State private var page = Page.cover
    @State private var fullLyrics = false

    var body: some View {
        let t = player.current
        let tint = PlayerTint(player.coverTint, dark: scheme == .dark)
        VStack(spacing: 14) {
            Capsule().fill(Color.primary.opacity(0.3)).frame(width: 40, height: 5).padding(.top, 8)

            Group {
                switch page {
                case .lyrics: LyricsView(tint: tint, expand: { fullLyrics = true })
                case .queue: QueueView()
                case .cover: CoverStage().padding(.horizontal, 20)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 14) {
                title(t, tint)
                ScrubberView(tint: tint.color).padding(.horizontal, 24)
                PlayerControls(tint: tint)
                tools(t, tint)
            }
            .glassPanel(look)

            Text(player.status)
                .font(.caption2)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 28)
                .padding(.bottom, 10)
        }
        .background { CoverBackdrop() }
        .animation(.easeOut(duration: 0.4), value: player.coverTint)
        .task(id: t.id) { await player.loadBeat() }
        .fullScreenCover(isPresented: $fullLyrics) { FullLyricsView() }
        #if DEBUG
        .task {                                             // screenshots in the simulator
            switch UserDefaults.standard.string(forKey: "openScreen") {
            case "lyrics": page = .lyrics
            case "queue": page = .queue
            case "lyricsFull": try? await Task.sleep(nanoseconds: 1_500_000_000); fullLyrics = true
            default: break
            }
        }
        #endif
    }

    private func title(_ t: Track, _ tint: PlayerTint) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(t.title).font(.title2.bold()).lineLimit(1)
                Text(t.artist).font(.body).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { tap(.medium); player.dislike(t) } label: {
                Image(systemName: player.lib.isDisliked(t) ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                    .font(.title3)
                    .foregroundStyle(player.lib.isDisliked(t) ? tint.color : Theme.muted)
                    .frame(width: 44, height: 48)
            }
            .accessibilityLabel("Not interested")
            Button { tap(.medium); player.toggleLike(t) } label: {
                Image(systemName: player.liked.contains(t.id) ? "heart.fill" : "heart")
                    .font(.title2)
                    .foregroundStyle(player.liked.contains(t.id) ? tint.color : Color.primary)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(player.liked.contains(t.id) ? "Remove from liked" : "Like")
        }
        .buttonStyle(.plain)
        .padding(.leading, 24).padding(.trailing, 14)
    }

    /// Lyrics and queue (tap again for the cover), sleep timer, AirPlay, and a menu with the rest.
    private func tools(_ t: Track, _ tint: PlayerTint) -> some View {
        HStack {
            pageButton(.lyrics, "quote.bubble", "Lyrics", tint)
            Spacer()
            Menu {
                Button("Off") { player.setSleep(minutes: nil) }
                Button("15 minutes") { player.setSleep(minutes: 15) }
                Button("30 minutes") { player.setSleep(minutes: 30) }
                Button("60 minutes") { player.setSleep(minutes: 60) }
                Button("End of this song") { player.setSleep(minutes: 0) }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: player.sleepLabel == nil ? "moon.zzz" : "moon.zzz.fill")
                    if let s = player.sleepLabel { Text(s).font(.caption.weight(.semibold)) }
                }
                .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Sleep timer")
            .accessibilityValue(player.sleepLabel ?? "Off")
            Spacer()
            AirPlayButton().frame(width: 44, height: 44)
            Spacer()
            Menu {
                Button { player.startRadio(t) } label: { Label("Start radio", systemImage: "dot.radiowaves.left.and.right") }
                Button { player.saveToFiles(t) } label: { Label("Save to Files…", systemImage: "square.and.arrow.up") }
                Menu {
                    ForEach([0.75, 1, 1.25, 1.5, 2] as [Float], id: \.self) { s in
                        Button { player.setSpeed(s) } label: {
                            if player.speed == s { Label(String(format: "%g×", s), systemImage: "checkmark") } else { Text(String(format: "%g×", s)) }
                        }
                    }
                } label: { Label(String(format: "Speed: %g×", player.speed), systemImage: "speedometer") }
            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel("More")
            Spacer()
            pageButton(.queue, "list.bullet", "Queue", tint)
        }
        .font(.title3)
        .foregroundStyle(Color.primary.opacity(0.85))
        .buttonStyle(.plain)
        .padding(.horizontal, 24)
    }

    private func pageButton(_ p: Page, _ icon: String, _ name: String, _ tint: PlayerTint) -> some View {
        let on = page == p
        return Button {
            tap()
            withAnimation(.easeOut(duration: 0.25)) { page = on ? .cover : p }
        } label: {
            Image(systemName: icon)
                .foregroundStyle(on ? tint.ink : Color.primary.opacity(0.85))
                .frame(width: 44, height: 44)
                .background(on ? tint.color : .clear, in: Circle())
                .contentShape(Rectangle())
        }
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Shuffle, previous, play, next, repeat, in the cover's colour.
struct PlayerControls: View {
    @Environment(PlayerModel.self) private var player
    let tint: PlayerTint

    var body: some View {
        HStack(spacing: 14) {
            side("shuffle", on: player.shuffle, "Shuffle") { player.toggleShuffle() }
            skip("backward.fill", "Previous") { player.previous() }
            Button { tap(.medium); player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(tint.ink)
                    .frame(width: 72, height: 72)
                    .background(tint.color, in: Circle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            skip("forward.fill", "Next") { player.next() }
            side(player.repeatMode == 2 ? "repeat.1" : "repeat", on: player.repeatMode != 0, "Repeat") { player.cycleRepeat() }
        }
        .buttonStyle(.plain)
    }

    private func skip(_ icon: String, _ name: String, _ go: @escaping () -> Void) -> some View {
        Button { tap(); go() } label: { Image(systemName: icon).font(.title).frame(width: 52, height: 52).contentShape(Rectangle()) }
            .accessibilityLabel(name)
    }
    private func side(_ icon: String, on: Bool, _ name: String, _ go: @escaping () -> Void) -> some View {
        Button { tap(); go() } label: {
            Image(systemName: icon).font(.title3).foregroundStyle(on ? tint.color : Theme.muted).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Which lyric line is being sung, and how early or late each song's lyrics are shown.
enum LyricSync {
    private static let key = "lyricNudges"

    /// The last line that has started by `t`; nil before the first one.
    static func active(_ starts: [Double?], at t: Double) -> Int? {
        var hit: Int?
        for (i, s) in starts.enumerated() { if let s, s <= t + 0.15 { hit = i } }
        return hit
    }
    static func label(_ n: Double) -> String {
        n == 0 ? "In time" : String(format: "%.1f s %@", abs(n), n > 0 ? "earlier" : "later")
    }
    static func nudge(for id: String) -> Double { (UserDefaults.standard.dictionary(forKey: key) as? [String: Double])?[id] ?? 0 }
    static func save(_ n: Double, for id: String) {
        var all = (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:]
        all[id] = n == 0 ? nil : n
        UserDefaults.standard.set(all, forKey: key)
    }
}

/// Lyrics on the whole screen, over the moving cover colours. The screen stays on while they show.
struct FullLyricsView: View {
    @Environment(PlayerModel.self) private var player
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = player.current
        let tint = PlayerTint(player.coverTint, dark: scheme == .dark)
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Cover(track: t, radius: 8).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.headline).lineLimit(1)
                    Text(t.artist).font(.subheadline).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Button { tap(); dismiss() } label: {
                    Image(systemName: "xmark").font(.body.weight(.bold)).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close full screen lyrics")
            }
            .padding(.leading, 20).padding(.trailing, 10).padding(.top, 6)

            LyricsView(tint: tint, large: true)
            ScrubberView(tint: tint.color).padding(.horizontal, 24)
            PlayerControls(tint: tint).padding(.bottom, 10)
        }
        .background { CoverBackdrop() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

struct LyricsView: View {
    @Environment(PlayerModel.self) private var player
    @Environment(PlaybackClock.self) private var time
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tint: PlayerTint
    var large = false
    var expand: (() -> Void)? = nil

    var body: some View {
        Group {
            switch player.lyricsState {
            case .idle, .loading:
                VStack { Spacer(); ProgressView(); Text("Looking for lyrics…").font(.footnote).foregroundStyle(Theme.muted).padding(.top, 6); Spacer() }
                    .frame(maxWidth: .infinity)
            case .none:
                VStack(spacing: 6) {
                    Spacer()
                    Text("No lyrics for this song").font(.headline)
                    Text("Lyrics show here and follow the song line by line when they are available.").font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(.horizontal, 36)
            case .ready(let l):
                if let lines = l.lines, !lines.isEmpty, l.hasTimestamps == true {
                    VStack(spacing: 0) {
                        bar(timed: true)
                        synced(lines, source: l.source)
                    }
                } else {
                    VStack(spacing: 0) {
                        bar(timed: false)
                        plain(l)
                    }
                }
            }
        }
        .task(id: player.current.id) { await player.loadLyrics() }
    }

    /// Lyrics that run early or late can be moved half a second at a time; the middle button puts them back.
    private func bar(timed: Bool) -> some View {
        HStack(spacing: 0) {
            if timed {
                Button { tap(); player.nudgeLyrics(-0.5) } label: { Image(systemName: "minus").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Show lyrics half a second later")
                Button { tap(); player.nudgeLyrics(nil) } label: {
                    Text(LyricSync.label(player.lyricNudge)).monospacedDigit().frame(minWidth: 88, minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityHint("Puts the lyrics back in time")
                Button { tap(); player.nudgeLyrics(0.5) } label: { Image(systemName: "plus").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Show lyrics half a second earlier")
            }
            Spacer()
            if let expand {
                Button { tap(); expand() } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Full screen lyrics")
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Theme.muted)
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
    }

    private func opacity(_ i: Int, _ active: Int?) -> Double {
        guard let a = active else { return 0.5 }
        return i == a ? 1 : i < a ? 0.28 : 0.5
    }

    private func synced(_ lines: [LyricLine], source: String?) -> some View {
        let active = LyricSync.active(lines.map(\.start), at: time.elapsed + player.lyricNudge)
        let glow = look != .minimal
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: large ? 24 : 18) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        let on = i == active
                        Text(line.text.isEmpty ? "♪" : line.text)
                            .font(large ? .title.bold() : .title2.bold())
                            .foregroundStyle(Color.primary.opacity(opacity(i, active)))
                            .shadow(color: tint.color.opacity(on && glow ? 0.75 : 0), radius: 14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .scaleEffect(on && !reduceMotion ? 1.05 : 1, anchor: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture { if let s = line.start { tap(); player.seekTo(seconds: s - player.lyricNudge) } }
                            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                            .id(i)
                    }
                    if let s = source { Text(s).font(.caption).foregroundStyle(Theme.muted).padding(.top, 12) }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 40)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: active)
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.07), .init(color: .black, location: 0.92), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .onAppear { if let a = active { proxy.scrollTo(a, anchor: .center) } }
            .onChange(of: active) { _, i in
                guard let i else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { proxy.scrollTo(i, anchor: .center) }
            }
        }
    }

    private func plain(_ l: Lyrics) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                Text(l.lyrics ?? "").font(large ? .title2.weight(.semibold) : .title3.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                if let s = l.source { Text(s).font(.caption).foregroundStyle(Theme.muted) }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
        }
    }
}

struct QueueView: View {
    @Environment(PlayerModel.self) private var player

    var body: some View {
        List {
            ForEach(Array(player.queue.enumerated()), id: \.element.id) { i, t in
                TrackRow(track: t, playing: i == player.index)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .onTapGesture { tap(); player.jump(to: i) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        if i != player.index {
                            Button(role: .destructive) { tap(.medium); player.removeFromQueue(at: i) } label: { Label("Remove", systemImage: "trash") }
                        }
                    }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

/// The seek bar and the two times. It is the only part of Now Playing that redraws as the song plays.
struct ScrubberView: View {
    @Environment(PlayerModel.self) private var player
    @Environment(PlaybackClock.self) private var time
    var tint: Color = Theme.accent
    @State private var scrubbing: Double?

    var body: some View {
        let total = max(1, time.duration)
        let fraction = scrubbing ?? min(1, time.elapsed / total)
        VStack(spacing: 4) {
            Slider(
                value: Binding(get: { fraction }, set: { scrubbing = $0 }),
                in: 0...1,
                onEditingChanged: { editing in
                    if !editing, let s = scrubbing { player.seek(s); scrubbing = nil; tap() }
                }
            )
            .tint(tint)
            .accessibilityLabel("Position in the song")
            .accessibilityValue(clock(fraction * total))
            HStack {
                Text(clock(fraction * total))
                Spacer()
                Text("-" + clock((1 - fraction) * total))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(Theme.muted)
        }
    }
}

/// The system AirPlay / output picker.
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = UIColor.label.withAlphaComponent(0.8)
        v.activeTintColor = UIColor.tintColor
        return v
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
