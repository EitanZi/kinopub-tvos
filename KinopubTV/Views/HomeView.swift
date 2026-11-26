import SwiftUI

/// Главная: hero-карусель горячих фильмов на весь экран, «Продолжить
/// просмотр» и полки подборок. Фон следует за карточкой в фокусе.
struct HomeView: View {
    @EnvironmentObject private var api: APIClient
    @EnvironmentObject private var player: PlayerCoordinator

    @State private var continueEntries: [HistoryEntry] = []
    @State private var hotMovies: [KinopubItem] = []
    @State private var hotSeries: [KinopubItem] = []
    @State private var popularMovies: [KinopubItem] = []
    @State private var popularSeries: [KinopubItem] = []
    @State private var freshMovies: [KinopubItem] = []
    @State private var freshSeries: [KinopubItem] = []
    @State private var loading = true

    @State private var heroIndex = 0
    @State private var artworks: [Int: MetadataService.Artwork] = [:]
    /// Тайтл, чей кадр сейчас на фоне.
    @State private var backdropItem: KinopubItem?
    @State private var pendingBackdrop: KinopubItem?
    @FocusState private var heroButton: HeroButton?
    @State private var heroFocusChangedAt = Date.distantPast
    @StateObject private var trailer = TrailerController()
    /// Фоновые трейлеры — по умолчанию выключены, включаются в Профиле.
    @AppStorage("kinopub.backgroundTrailers") private var backgroundTrailers = false
    @State private var trailerOn = false
    @State private var trailerURLs: [Int: URL?] = [:]

    private enum HeroButton: Hashable { case play, details }

    private var heroItems: [KinopubItem] { Array(hotMovies.prefix(6)) }
    private var heroItem: KinopubItem? {
        heroItems.indices.contains(heroIndex) ? heroItems[heroIndex] : heroItems.first
    }
    private var heroFocused: Bool { heroButton != nil }
    private var shownBackdropItem: KinopubItem? {
        heroFocused || backdropItem == nil ? heroItem : backdropItem
    }

    var body: some View {
        ZStack {
            backdrop

            if loading {
                LoadingView()
            } else if hotMovies.isEmpty && hotSeries.isEmpty && continueEntries.isEmpty {
                EmptyStateView(
                    title: "Не удалось загрузить",
                    systemImage: "wifi.exclamationmark",
                    message: "Проверьте подключение к интернету",
                    retry: { Task { await load() } }
                )
            } else {
                content
            }
        }
        .task { await load() }
        .task(id: pendingBackdrop?.id) { await applyPendingBackdrop() }
        .task(id: "hero-\(heroIndex)-\(heroFocused)-\(loading)-\(backgroundTrailers)") { await heroCycle() }
        .onChange(of: player.presenting) { _, presenting in
            if presenting { trailer.pause() } else if trailerOn { trailer.player.play() }
        }
        .onAppear { if trailerOn { trailer.player.play() } }
        .onDisappear { trailer.pause() }
        .onReceive(NotificationCenter.default.publisher(for: .kinopubPlaybackDidEnd)) { _ in
            Task { await reloadContinue() }
        }
    }

    // MARK: - Content

    private var content: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                if let heroItem {
                    hero(heroItem)
                        .frame(height: 760, alignment: .bottomLeading)
                }

                if !continueEntries.isEmpty {
                    Shelf(title: "Продолжить просмотр") {
                        ForEach(continueEntries) { entry in
                            Button {
                                Playback.resume(entry, api: api, player: player)
                            } label: {
                                WideCard(
                                    image: entry.thumbnail,
                                    title: entry.item.russianTitle,
                                    subtitle: entry.episodeLine,
                                    badge: entry.remainingText ?? "Продолжить",
                                    progress: entry.progress
                                )
                            }
                            .buttonStyle(CardButtonStyle())
                            .onFocusGained { focus(entry.item) }
                        }
                    }
                }

                shelf("Горячие фильмы", Array(hotMovies.dropFirst(heroItems.count)))
                shelf("Горячие сериалы", hotSeries)
                shelf("Новые фильмы", freshMovies)
                shelf("Новые сериалы", freshSeries)
                shelf("Популярные фильмы", popularMovies)
                shelf("Популярные сериалы", popularSeries)
            }
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder
    private func shelf(_ title: String, _ items: [KinopubItem]) -> some View {
        if !items.isEmpty {
            PosterShelf(title: title, items: items) { focus($0) }
        }
    }

    // MARK: - Backdrop

    private var backdrop: some View {
        let item = shownBackdropItem
        let url = item.flatMap { artworks[$0.id]?.backdrop ?? $0.widePoster }

        return ZStack {
            Color.black
            if let url {
                RemoteImage(url: url) { Color.black }
                    .id(url)
                    .transition(.opacity)
            }
            TrailerSurface(player: trailer.player)
                .opacity(trailerOn && trailer.isRendering && item?.id == heroItem?.id ? 1 : 0)
                .animation(.easeInOut(duration: 1.2), value: trailerOn && trailer.isRendering && item?.id == heroItem?.id)
            LinearGradient(
                colors: [.black.opacity(0.92), .black.opacity(0.55), .clear],
                startPoint: .leading,
                endPoint: UnitPoint(x: 0.75, y: 0.5)
            )
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.35),
                    .init(color: .black.opacity(0.75), location: 0.75),
                    .init(color: .black, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            // Притемняем, только когда фон показывает карточку из рядов ниже.
            Color.black.opacity(item?.id == heroItem?.id ? 0 : 0.45)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: url)
        .animation(.easeInOut(duration: 0.4), value: item?.id == heroItem?.id)
    }

    // MARK: - Hero

    private func hero(_ item: KinopubItem) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            Spacer(minLength: 0)

            Group {
                if let logo = artworks[item.id]?.logo {
                    RemoteImage(url: logo, contentMode: .fit) {
                        heroTitle(item)
                    }
                    .frame(maxWidth: 720, maxHeight: 220, alignment: .bottomLeading)
                } else {
                    heroTitle(item)
                }
            }
            .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
            .id("logo-\(item.id)")
            .transition(.opacity)

            HStack(spacing: 22) {
                if let year = item.year { Text(verbatim: String(year)) }
                if let rating = item.rating {
                    HStack(spacing: 6) {
                        Image(systemName: "star.fill").foregroundStyle(.yellow)
                        Text(String(format: "%.1f", rating))
                    }
                }
                if let genres = item.genres?.prefix(3), !genres.isEmpty {
                    Text(genres.map(\.title).joined(separator: ", "))
                }
                if item.is4K { Badge("4K") }
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))

            if let plot = item.plot, !plot.isEmpty {
                Text(plot)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(3)
                    .frame(maxWidth: 1000, alignment: .leading)
            }

            HStack(spacing: 30) {
                Button {
                    Playback.play(item, api: api, player: player)
                } label: {
                    PillLabel(title: "Смотреть", systemImage: "play.fill", prominent: true)
                }
                .buttonStyle(CardButtonStyle())
                .focused($heroButton, equals: .play)

                NavigationLink(value: item) {
                    PillLabel(title: "Подробнее", systemImage: "info.circle")
                }
                .buttonStyle(CardButtonStyle())
                .focused($heroButton, equals: .details)

                Spacer(minLength: 0)

                pageDots
            }
            .padding(.top, 12)
            .focusSection()
            .onMoveCommand(perform: handleHeroMove)
            .onChange(of: heroButton) { _, button in
                heroFocusChangedAt = Date()
                // Вернулись к слайду — фон снова за ним.
                if button != nil {
                    pendingBackdrop = nil
                    backdropItem = nil
                }
            }
        }
        .animation(.easeInOut(duration: 0.45), value: item.id)
        .task(id: item.id) { await loadArtwork(item) }
    }

    private func heroTitle(_ item: KinopubItem) -> some View {
        Text(item.russianTitle)
            .font(.system(size: 76, weight: .heavy))
            .foregroundStyle(.white)
            .lineLimit(2)
            .frame(maxWidth: 1100, alignment: .leading)
    }

    private var pageDots: some View {
        HStack(spacing: 12) {
            ForEach(heroItems.indices, id: \.self) { index in
                Capsule()
                    .fill(.white.opacity(index == heroIndex ? 1 : 0.35))
                    .frame(width: index == heroIndex ? 36 : 12, height: 12)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: heroIndex)
    }

    /// Влево с «Смотреть» — предыдущий слайд, вправо с «Подробнее» — следующий.
    private func handleHeroMove(_ direction: MoveCommandDirection) {
        // Команда, которая сама перевела фокус между кнопками, слайд не листает.
        guard Date().timeIntervalSince(heroFocusChangedAt) > 0.15, heroItems.count > 1 else { return }
        switch (direction, heroButton) {
        case (.left, .play):
            heroIndex = (heroIndex - 1 + heroItems.count) % heroItems.count
        case (.right, .details):
            heroIndex = (heroIndex + 1) % heroItems.count
        default:
            break
        }
    }

    /// Цикл слайда. Пока фокус на кнопках слайда, карусель стоит — человек
    /// читает описание. Иначе листаем раз в 20 с. Трейлер на фоне — только
    /// если включён в Профиле.
    private func heroCycle() async {
        trailerOn = false
        trailer.stop()
        guard !loading, let item = heroItem else { return }

        var remaining: Double = 20
        if backgroundTrailers, heroFocused || backdropItem == nil, let url = await trailerURL(for: item) {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled, !player.presenting else { return }
            trailer.play(url)
            trailerOn = true
            remaining = 27
        }
        guard !heroFocused else { return }
        try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        guard !Task.isCancelled, !player.presenting, heroItems.count > 1 else { return }
        withAnimation { heroIndex = (heroIndex + 1) % heroItems.count }
    }

    /// В списках API трейлер приходит относительным путём — абсолютная
    /// ссылка есть только в полной карточке.
    private func trailerURL(for item: KinopubItem) async -> URL? {
        if let cached = trailerURLs[item.id] { return cached }
        let url = (try? await api.item(id: item.id))?.trailerURL ?? item.trailerURL
        trailerURLs[item.id] = url
        return url
    }

    // MARK: - Focus → backdrop

    private func focus(_ item: KinopubItem) {
        pendingBackdrop = item
    }

    /// Небольшая задержка, чтобы при быстром пролистывании фон не мигал.
    private func applyPendingBackdrop() async {
        guard let item = pendingBackdrop else { return }
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled else { return }
        await loadArtwork(item)
        guard !Task.isCancelled else { return }
        backdropItem = item
    }

    private func loadArtwork(_ item: KinopubItem) async {
        guard artworks[item.id] == nil else { return }
        if let art = await MetadataService.shared.artwork(for: item) {
            artworks[item.id] = art
        }
    }

    // MARK: - Loading

    private func load() async {
        loading = hotMovies.isEmpty
        async let hm = try? api.hotMovies()
        async let hs = try? api.hotSeries()
        async let pm = try? api.popularMovies()
        async let ps = try? api.popularSeries()
        async let fm = try? api.freshMovies()
        async let fs = try? api.freshSeries()
        async let hist = try? api.history()

        hotMovies = await hm ?? []
        hotSeries = await hs ?? []
        popularMovies = await pm ?? []
        popularSeries = await ps ?? []
        freshMovies = await fm ?? []
        freshSeries = await fs ?? []
        continueEntries = Self.continueList(await hist ?? [])
        loading = false

        // Логотипы для слайдов заранее.
        for item in heroItems {
            await loadArtwork(item)
        }
    }

    private func reloadContinue() async {
        if let history = try? await api.history() {
            continueEntries = Self.continueList(history)
        }
    }

    private static func continueList(_ history: [HistoryEntry]) -> [HistoryEntry] {
        Array(history.dedupedByItem().filter(\.isInProgress).prefix(15))
    }
}

struct Badge: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption.weight(.heavy))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
