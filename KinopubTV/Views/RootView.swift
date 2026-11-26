import SwiftUI

enum AppTab: Hashable {
    case home, movies, series, anime, cartoons, history, search, profile
}

struct RootView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var player: PlayerCoordinator

    var body: some View {
        ZStack {
            if auth.isAuthenticated {
                MainTabView()
                    .transition(.opacity)
            } else {
                LoginView()
                    .transition(.opacity)
            }

            if player.preparing {
                PreparingOverlay(title: player.preparingTitle, artwork: player.preparingArtwork)
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: auth.isAuthenticated)
        .animation(.easeInOut(duration: 0.25), value: player.preparing)
        .alert(
            "Не удалось начать просмотр",
            isPresented: Binding(
                get: { player.errorMessage != nil },
                set: { if !$0 { player.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(player.errorMessage ?? "")
        }
    }
}

struct MainTabView: View {
    @State private var tab: AppTab = .home
    @State private var debugPath = NavigationPath()

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: AppTab.search, role: .search) {
                stack { SearchView() }
            } label: {
                Label("Поиск", systemImage: "magnifyingglass").labelStyle(.iconOnly)
            }

            Tab(value: AppTab.home) {
                NavigationStack(path: $debugPath) {
                    HomeView()
                        .navigationDestination(for: KinopubItem.self) { DetailView(item: $0) }
                }
            } label: {
                Text("Главная")
            }

            Tab(value: AppTab.movies) {
                stack { CategoryView(type: "movie", title: "Фильмы") }
            } label: {
                Text("Фильмы")
            }
            Tab(value: AppTab.series) {
                stack { CategoryView(type: "serial", title: "Сериалы") }
            } label: {
                Text("Сериалы")
            }
            Tab(value: AppTab.anime) {
                stack { CategoryView(type: nil, title: "Аниме", fixedGenreID: 25) }
            } label: {
                Text("Аниме")
            }
            Tab(value: AppTab.cartoons) {
                stack { CategoryView(type: nil, title: "Мультфильмы", fixedGenreID: 23) }
            } label: {
                Text("Мультфильмы")
            }
            Tab(value: AppTab.history) {
                stack { HistoryView() }
            } label: {
                Text("История")
            }

            Tab(value: AppTab.profile) {
                stack { ProfileView() }
            } label: {
                Text("Профиль")
            }
        }
        #if DEBUG
        .task { await applyDebugLaunchOptions() }
        #endif
    }

    #if DEBUG
    @EnvironmentObject private var api: APIClient
    @EnvironmentObject private var player: PlayerCoordinator

    /// Отладка без пульта: `SIMCTL_CHILD_KINOPUB_DBG_TAB=movies`,
    /// `SIMCTL_CHILD_KINOPUB_DBG_ITEM=<id>` при `xcrun simctl launch`.
    private func applyDebugLaunchOptions() async {
        let env = ProcessInfo.processInfo.environment
        let tabs: [String: AppTab] = [
            "home": .home, "movies": .movies, "series": .series, "anime": .anime,
            "cartoons": .cartoons, "history": .history, "search": .search, "profile": .profile,
        ]
        if let name = env["KINOPUB_DBG_TAB"], let match = tabs[name] {
            tab = match
        }
        if env["KINOPUB_DBG_PLAY"] != nil, let entry = try? await api.history().first {
            Playback.resume(entry, api: api, player: player)
            return
        }
        guard let raw = env["KINOPUB_DBG_ITEM"] else { return }
        var item: KinopubItem?
        switch raw {
        case "hotmovie": item = try? await api.hotMovies().first
        case "hotserial": item = try? await api.hotSeries().first
        case "history": item = try? await api.history().first?.item
        default: if let id = Int(raw) { item = try? await api.item(id: id) }
        }
        if let item {
            tab = .home
            debugPath.append(item)
        }
    }
    #endif

    private func stack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content()
                .navigationDestination(for: KinopubItem.self) { item in
                    DetailView(item: item)
                }
        }
    }
}

/// Экран подготовки плеера: размытый кадр + индикатор.
struct PreparingOverlay: View {
    let title: String?
    let artwork: URL?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            RemoteImage(url: artwork) { Color.black }
                .ignoresSafeArea()
                .blur(radius: 40)
                .opacity(0.45)
            VStack(spacing: 30) {
                ProgressView()
                    .scaleEffect(1.4)
                if let title {
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
    }
}
