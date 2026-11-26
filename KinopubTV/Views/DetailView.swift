import SwiftUI

/// Карточка тайтла: кадр на весь экран, логотип, описание, кнопки,
/// сезоны и серии с прогрессом, похожие тайтлы.
struct DetailView: View {
    let item: KinopubItem

    @EnvironmentObject private var api: APIClient
    @EnvironmentObject private var player: PlayerCoordinator

    @State private var full: KinopubItem?
    @State private var loaded = false
    @State private var artwork: MetadataService.Artwork?
    @State private var similar: [KinopubItem] = []
    @State private var tint: Color = .gray
    @State private var seasonNumber: Int?

    @FocusState private var primaryFocused: Bool
    @StateObject private var trailer = TrailerController()
    @AppStorage("kinopub.backgroundTrailers") private var backgroundTrailers = false
    @State private var trailerOn = false

    private var info: KinopubItem { full ?? item }
    private var seasons: [Season] { (info.seasons ?? []).sorted { $0.number < $1.number } }
    private var currentSeason: Season? {
        seasons.first { $0.number == seasonNumber } ?? seasons.first
    }
    private var nextRef: Playback.EpisodeRef? { info.isSeries ? Playback.nextEpisode(info) : nil }

    var body: some View {
        ZStack(alignment: .topLeading) {
            background

            ScrollViewReader { scroll in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    header
                        .frame(minHeight: 840, alignment: .bottomLeading)

                    episodesSection
                        .id("episodes")

                    if !similar.isEmpty {
                        PosterShelf(title: "Похожее", items: similar)
                    }

                    aboutSection
                }
                .padding(.bottom, 80)
            }
            .scrollClipDisabled()
            #if DEBUG
            // Отладка без пульта: SIMCTL_CHILD_KINOPUB_DBG_SCROLL=episodes
            .task(id: loaded) {
                guard loaded, ProcessInfo.processInfo.environment["KINOPUB_DBG_SCROLL"] == "episodes" else { return }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                withAnimation { scroll.scrollTo("episodes", anchor: UnitPoint(x: 0, y: 0.45)) }
            }
            #endif
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .task(id: item.id) { await load() }
        .task(id: "\(info.trailerURL?.absoluteString ?? "")-\(backgroundTrailers)") { await startTrailerSoon() }
        .onChange(of: player.presenting) { _, presenting in
            if presenting { trailer.pause() } else if trailerOn { trailer.player.play() }
        }
        .onDisappear {
            trailerOn = false
            trailer.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: .kinopubPlaybackDidEnd)) { _ in
            Task { await reloadProgress() }
        }
    }

    // MARK: - Background

    private var background: some View {
        ZStack {
            Color.black
            RemoteImage(url: artwork?.backdrop ?? info.widePoster) { Color.black }
            TrailerSurface(player: trailer.player)
                .opacity(trailerOn && trailer.isRendering ? 1 : 0)
                .animation(.easeInOut(duration: 1.2), value: trailerOn && trailer.isRendering)
            LinearGradient(
                colors: [.black.opacity(0.95), .black.opacity(0.6), .clear],
                startPoint: .leading,
                endPoint: UnitPoint(x: 0.8, y: 0.5)
            )
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.3),
                    .init(color: .black.opacity(0.85), location: 0.8),
                    .init(color: .black, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            tint.opacity(0.18).blendMode(.color)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: tint)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 28) {
            Spacer(minLength: 0)

            Group {
                if let logo = artwork?.logo {
                    RemoteImage(url: logo, contentMode: .fit) { titleText }
                        .frame(maxWidth: 760, maxHeight: 240, alignment: .bottomLeading)
                } else {
                    titleText
                }
            }
            .shadow(color: .black.opacity(0.5), radius: 12, y: 4)

            metaRow

            if let plot = info.plot, !plot.isEmpty {
                Text(plot)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(4)
                    .frame(maxWidth: 1100, alignment: .leading)
            }

            if let director = info.director, !director.isEmpty {
                credit("Режиссёр", director)
            }
            if let cast = info.cast, !cast.isEmpty {
                credit("В ролях", cast)
            }

            actions
                .padding(.top, 14)
        }
    }

    private var titleText: some View {
        Text(info.russianTitle)
            .font(.system(size: 76, weight: .heavy))
            .foregroundStyle(.white)
            .lineLimit(2)
            .frame(maxWidth: 1200, alignment: .leading)
    }

    private var metaRow: some View {
        HStack(spacing: 22) {
            if let year = info.year { Text(verbatim: String(year)) }
            if let rating = info.imdbRating, rating > 0 {
                ratingView("IMDb", rating)
            }
            if let rating = info.kinopoiskRating, rating > 0 {
                ratingView("КП", rating)
            }
            if let minutes = info.minutes, !info.isSeries {
                Text(Format.duration(minutes * 60))
            }
            if info.isSeries, !seasons.isEmpty {
                Text(seasonsLabel(seasons.count))
            }
            if let genres = info.genres?.prefix(3), !genres.isEmpty {
                Text(genres.map(\.title).joined(separator: ", "))
            }
            if info.is4K { Badge("4K") }
        }
        .font(.callout.weight(.semibold))
        .foregroundStyle(.white.opacity(0.9))
    }

    private func ratingView(_ source: String, _ value: Double) -> some View {
        HStack(spacing: 6) {
            Text(source).font(.caption.weight(.heavy)).foregroundStyle(.yellow)
            Text(String(format: "%.1f", value))
        }
    }

    private func credit(_ title: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(title)
                .foregroundStyle(.white.opacity(0.55))
            Text(text)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
        }
        .font(.caption)
        .frame(maxWidth: 1100, alignment: .leading)
    }

    // MARK: - Actions

    private var actions: some View {
        HStack(spacing: 30) {
            if let title = primaryTitle {
                Button(action: playPrimary) {
                    PillLabel(title: title, systemImage: "play.fill", prominent: true, tint: tint)
                }
                .buttonStyle(CardButtonStyle())
                .focused($primaryFocused)
            }

            if !info.isSeries, let video = info.videos?.first,
               video.progress > 0.01, video.progress < Playback.watchedThreshold {
                Button {
                    if let request = Playback.movieRequest(info, logo: artwork?.logo, fromStart: true) {
                        player.open(request)
                    }
                } label: {
                    PillLabel(title: "С начала", systemImage: "backward.end.fill")
                }
                .buttonStyle(CardButtonStyle())
            }

            if info.trailerURL != nil {
                Button {
                    Playback.trailer(info, logo: artwork?.logo, player: player)
                } label: {
                    PillLabel(title: "Трейлер", systemImage: "film")
                }
                .buttonStyle(CardButtonStyle())
            }

            if !loaded {
                ProgressView()
            } else if primaryTitle == nil {
                Text("Видео пока недоступно")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .focusSection()
        .defaultFocus($primaryFocused, true)
    }

    /// «Смотреть», «Продолжить · 40 мин осталось», «Смотреть S2 · E5».
    private var primaryTitle: String? {
        guard loaded || full != nil else { return nil }
        if info.isSeries {
            guard let ref = nextRef,
                  let episode = episode(ref) else { return nil }
            let label = "S\(ref.season) · E\(ref.episode)"
            if episode.progress > 0.01 && episode.progress < Playback.watchedThreshold {
                return "Продолжить \(label)"
            }
            return "Смотреть \(label)"
        }
        guard let video = info.videos?.first, video.files?.preferredURL != nil else { return nil }
        if video.progress > 0.01 && video.progress < Playback.watchedThreshold {
            if let duration = video.duration, duration > 0 {
                return "Продолжить · \(Format.duration(duration - video.watchTime))"
            }
            return "Продолжить"
        }
        return "Смотреть"
    }

    private func episode(_ ref: Playback.EpisodeRef) -> Season.Episode? {
        seasons.first { $0.number == ref.season }?.episodes?.first { $0.number == ref.episode }
    }

    private func playPrimary() {
        let request: PlayRequest?
        if info.isSeries {
            request = nextRef.flatMap { Playback.seriesRequest(info, from: $0, logo: artwork?.logo) }
        } else {
            request = Playback.movieRequest(info, logo: artwork?.logo)
        }
        if let request { player.open(request) }
    }

    // MARK: - Episodes

    @ViewBuilder
    private var episodesSection: some View {
        if info.isSeries, let season = currentSeason {
            VStack(alignment: .leading, spacing: 10) {
                if seasons.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 24) {
                            ForEach(seasons, id: \.number) { s in
                                Button {
                                    withAnimation { seasonNumber = s.number }
                                } label: {
                                    SeasonPill(
                                        title: "Сезон \(s.number)",
                                        selected: s.number == season.number,
                                        tint: tint
                                    )
                                }
                                .buttonStyle(CardButtonStyle())
                            }
                        }
                        .padding(.vertical, 20)
                    }
                    .scrollClipDisabled()
                    .focusSection()
                } else {
                    Text("Сезон \(season.number)")
                        .font(.title3.weight(.bold))
                }

                episodesRow(season)
            }
        }
    }

    private func episodesRow(_ season: Season) -> some View {
        let episodes = (season.episodes ?? []).sorted { $0.number < $1.number }
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 40) {
                    ForEach(episodes) { episode in
                        Button {
                            if let request = Playback.seriesRequest(
                                info,
                                from: .init(season: season.number, episode: episode.number),
                                logo: artwork?.logo
                            ) {
                                player.open(request)
                            }
                        } label: {
                            WideCard(
                                image: episode.thumbnailURL,
                                title: "\(episode.number). \(episode.russianTitle ?? "Серия \(episode.number)")",
                                subtitle: episode.duration.map { Format.duration($0) },
                                badge: episodeBadge(episode),
                                progress: episode.progress,
                                watched: episode.progress >= Playback.watchedThreshold,
                                width: 400
                            )
                        }
                        .buttonStyle(CardButtonStyle())
                        .disabled(episode.files?.preferredURL == nil)
                        .id(episode.number)
                    }
                }
                .padding(.vertical, 30)
            }
            .scrollClipDisabled()
            .focusSection()
            .onAppear { scrollToNext(in: season, proxy: proxy) }
            .onChange(of: season.number) { _, _ in scrollToNext(in: season, proxy: proxy) }
        }
    }

    private func scrollToNext(in season: Season, proxy: ScrollViewProxy) {
        guard let ref = nextRef, ref.season == season.number else { return }
        proxy.scrollTo(ref.episode, anchor: .leading)
    }

    private func episodeBadge(_ episode: Season.Episode) -> String? {
        if episode.progress >= Playback.watchedThreshold { return "Просмотрено" }
        if episode.progress > 0.01, let duration = episode.duration {
            return Format.duration(max(0, duration - episode.watchTime)) + " осталось"
        }
        return nil
    }

    // MARK: - About

    @ViewBuilder
    private var aboutSection: some View {
        let countries = info.countries?.map(\.title).joined(separator: ", ") ?? ""
        let genres = info.genres?.map(\.title).joined(separator: ", ") ?? ""
        if !countries.isEmpty || !genres.isEmpty || !(info.cast ?? "").isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                Text(info.isSeries ? "О сериале" : "О фильме").font(.title3.weight(.bold))
                HStack(alignment: .top, spacing: 80) {
                    if let plot = info.plot, !plot.isEmpty {
                        Text(plot)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: 900, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        if !genres.isEmpty { aboutLine("Жанр", genres) }
                        if !countries.isEmpty { aboutLine("Страна", countries) }
                        if let director = info.director, !director.isEmpty { aboutLine("Режиссёр", director) }
                        if let cast = info.cast, !cast.isEmpty { aboutLine("В ролях", cast) }
                    }
                }
            }
            .focusable()
        }
    }

    private func aboutLine(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(text).font(.caption).lineLimit(3)
        }
    }

    private func seasonsLabel(_ count: Int) -> String {
        let mod10 = count % 10, mod100 = count % 100
        if mod10 == 1 && mod100 != 11 { return "\(count) сезон" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "\(count) сезона" }
        return "\(count) сезонов"
    }

    // MARK: - Trailer

    /// Через пару секунд кадр сменяется беззвучным трейлером.
    private func startTrailerSoon() async {
        guard backgroundTrailers, let url = info.trailerURL else {
            trailerOn = false
            trailer.stop()
            return
        }
        try? await Task.sleep(nanoseconds: 3_500_000_000)
        guard !Task.isCancelled, !player.presenting else { return }
        trailer.play(url)
        trailerOn = true
    }

    // MARK: - Loading

    private func load() async {
        async let fullTask = try? api.item(id: item.id)
        async let artworkTask = MetadataService.shared.artwork(for: item)
        async let similarTask = try? api.similar(to: item.id)

        artwork = await artworkTask
        if let fetched = await fullTask {
            full = fetched
            if seasonNumber == nil {
                seasonNumber = Playback.nextEpisode(fetched)?.season ?? fetched.seasons?.first?.number
            }
        }
        loaded = true
        similar = await similarTask ?? []

        if let url = artwork?.backdrop ?? info.widePoster,
           let color = await ArtworkPalette.shared.color(for: url) {
            tint = color
        }
    }

    private func reloadProgress() async {
        if let fetched = try? await api.item(id: item.id) {
            full = fetched
        }
    }
}

private struct SeasonPill: View {
    let title: String
    let selected: Bool
    let tint: Color
    @Environment(\.isFocused) private var focused

    var body: some View {
        Text(title)
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 30)
            .padding(.vertical, 14)
            .foregroundStyle(focused ? Color.black : Color.white)
            .background(
                Capsule().fill(
                    focused ? AnyShapeStyle(Color.white)
                        : selected ? AnyShapeStyle(tint.opacity(0.7)) : AnyShapeStyle(.white.opacity(0.12))
                )
            )
            .scaleEffect(focused ? 1.06 : 1)
            .animation(.easeOut(duration: 0.18), value: focused)
    }
}
