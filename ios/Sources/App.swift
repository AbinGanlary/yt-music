import SwiftUI

@main
struct YTMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var player = PlayerModel()

    init() {
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)      // covers stay cached between launches
    }
    @State private var engine = EngineHost.shared
    @AppStorage("theme") private var theme = 0              // 0 dark, 1 light, 2 follow the phone
    @AppStorage("accent") private var accentHex = "#ff6a3d"
    @AppStorage("look") private var look: AppLook = .standard

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(player)
                .environment(player.time)
                .environment(engine)
                .environment(\.look, look)
                .background(EngineView().frame(width: 1, height: 1).opacity(0.01).allowsHitTesting(false))
                .preferredColorScheme(theme == 0 ? .dark : theme == 1 ? .light : nil)
                .tint(accentHex == "art" ? (player.artAccent ?? Color(hex: "#ff6a3d")) : Color(hex: accentHex))
        }
    }
}

/// The app is portrait, except the DJ view, which turns the screen to landscape.
final class AppDelegate: NSObject, UIApplicationDelegate {
    nonisolated(unsafe) static var mask: UIInterfaceOrientationMask = .portrait
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { Self.mask }
}

enum ScreenOrientation {
    @MainActor static func set(landscape: Bool) {
        let mask: UIInterfaceOrientationMask = landscape ? .landscape : .portrait
        guard AppDelegate.mask != mask else { return }
        AppDelegate.mask = mask
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for w in scene.windows {
                var vc = w.rootViewController
                while let c = vc { c.setNeedsUpdateOfSupportedInterfaceOrientations(); vc = c.presentedViewController }
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: landscape ? .landscapeRight : .portrait)) { _ in }
        }
    }
}

struct RootView: View {
    @Environment(PlayerModel.self) private var player
    @Environment(EngineHost.self) private var engine
    @State private var showNow = false
    #if DEBUG
    @State private var debugSettings = false
    #endif
    @State private var newName = ""
    @State private var renameText = ""
    @State private var router = TabRouter()

    var body: some View {
        @Bindable var player = player
        TabView(selection: $router.tab) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            MixView()
                .tabItem { Label("Mix", systemImage: "dot.radiowaves.left.and.right") }.tag(1)
            ExploreView()
                .tabItem { Label("Explore", systemImage: "safari") }.tag(2)
            LibraryView()
                .tabItem { Label("Library", systemImage: "books.vertical.fill") }.tag(3)
            AnalyticsView()
                .tabItem { Label("Analytics", systemImage: "chart.bar.fill") }.tag(4)
        }
        .environment(router)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if player.hasTrack {                            // nothing has played yet: no mini player
                MiniPlayer(open: { if player.party != nil { player.showParty = true } else { showNow = true } })
                    .padding(.horizontal, 10)
                    .padding(.bottom, 52)                   // sits just above the tab bar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: player.hasTrack)
        .overlay(alignment: .top) { Toast() }
        .alert("New playlist", isPresented: $player.naming) {
            TextField("Name", text: $newName)
            Button("Create") { player.createPlaylist(named: newName); newName = "" }
            Button("Cancel", role: .cancel) { player.cancelPlaylist(); newName = "" }
        }
        .alert("Rename playlist", isPresented: Binding(get: { player.renaming != nil }, set: { if !$0 { player.renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Save") { if let id = player.renaming { player.lib.rename(id, to: renameText) }; player.renaming = nil }
            Button("Cancel", role: .cancel) { player.renaming = nil }
        }
        .onChange(of: player.renaming) { _, id in
            if let id = id { renameText = player.lib.playlist(id)?.name ?? "" }
        }
        .animation(.easeOut(duration: 0.25), value: player.message)
        .sheet(item: $player.shareItem) { item in ShareSheet(url: item.url).ignoresSafeArea() }
        .fullScreenCover(isPresented: $player.showParty) {
            PartyView().environment(engine).environment(player).environment(player.time)
        }
        #if DEBUG
        .task {                                             // screenshots in the simulator (Tests/screens/shoot.sh)
            switch UserDefaults.standard.string(forKey: "openScreen") {
            case "explore": router.tab = 2
            case "mix": router.tab = 1
            case "library": router.tab = 3
            case "analytics": router.tab = 4
            case "now", "lyrics", "lyricsFull", "queue": showNow = true
            case "settings": debugSettings = true
            default: break
            }
        }
        .sheet(isPresented: $debugSettings) { SettingsView() }
        #endif
        .sheet(isPresented: $showNow) {
            NowPlayingView()
                .environment(player)
                .environment(player.time)
        }
    }

    private func placeholder(_ title: String, _ icon: String) -> some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 40)).foregroundStyle(Theme.accent)
                Text(title).font(.title2.bold())
                Text("Not part of this test").foregroundStyle(Theme.muted)
            }
        }
    }
}

struct Toast: View {
    @Environment(PlayerModel.self) private var player
    var body: some View {
        if let m = player.message {
            Text(m)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
