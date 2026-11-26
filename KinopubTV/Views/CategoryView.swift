import SwiftUI

/// Каталог «Фильмы» / «Сериалы» / «Аниме» / «Мультфильмы»: фильтры
/// kino.watch (жанр, страна, год, сортировка) и бесконечная сетка постеров.
struct CategoryView: View {
    let type: String?
    let title: String
    /// Если задан — каталог жёстко ограничен одним жанром (аниме/мультфильмы).
    var fixedGenreID: Int? = nil

    @EnvironmentObject private var api: APIClient

    @State private var items: [KinopubItem] = []
    @State private var page = 1
    @State private var hasMore = true
    @State private var loading = true
    @State private var loadingMore = false

    @State private var genres: [Genre] = []
    @State private var countries: [Country] = []
    @State private var genre: Genre?
    @State private var country: Country?
    @State private var year: Int?
    @State private var sort: SortOption = .updated

    enum SortOption: String, CaseIterable, Identifiable {
        case updated = "updated-"
        case created = "created-"
        case views = "views-"
        case rating = "rating-"
        case year = "year-"

        var id: String { rawValue }
        var title: String {
            switch self {
            case .updated: return "Обновлённые"
            case .created: return "Новые"
            case .views: return "Популярные"
            case .rating: return "По рейтингу"
            case .year: return "По году"
            }
        }
    }

    private let columns = Array(repeating: GridItem(.fixed(Layout.posterWidth), spacing: 52), count: 6)

    private var filterKey: String {
        "\(genre?.id ?? 0)|\(country?.id ?? 0)|\(year ?? 0)|\(sort.rawValue)"
    }

    private var filtered: Bool { genre != nil || country != nil || year != nil }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 40) {
                header

                if loading {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 500)
                } else if items.isEmpty {
                    EmptyStateView(
                        title: "Ничего не найдено",
                        systemImage: "line.3.horizontal.decrease.circle",
                        message: filtered ? "Измените фильтры" : "Здесь пока нет тайтлов"
                    )
                    .frame(minHeight: 500)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 70) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            NavigationLink(value: item) {
                                PosterCard(item: item)
                            }
                            .buttonStyle(CardButtonStyle())
                            .onAppear {
                                if index >= items.count - 12 {
                                    Task { await loadMore() }
                                }
                            }
                        }
                    }
                    .focusSection()

                    if loadingMore {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.bottom, 80)
        }
        .scrollClipDisabled()
        .task { await loadFilters() }
        .task(id: filterKey) { await reload() }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 30) {
            Text(title)
                .font(.largeTitle.weight(.bold))

            HStack(spacing: 24) {
                if fixedGenreID == nil {
                    filterMenu(genre?.title ?? "Жанр", active: genre != nil) {
                        Button("Все жанры") { genre = nil }
                        ForEach(genres) { g in
                            Button(g.title) { genre = g }
                        }
                    }
                }

                filterMenu(country?.title ?? "Страна", active: country != nil) {
                    Button("Все страны") { country = nil }
                    ForEach(countries) { c in
                        Button(c.title) { country = c }
                    }
                }

                filterMenu(year.map(String.init) ?? "Год", active: year != nil) {
                    Button("Все годы") { year = nil }
                    ForEach(Self.years, id: \.self) { y in
                        Button(String(y)) { year = y }
                    }
                }

                filterMenu(sort.title, active: sort != .updated, icon: "arrow.up.arrow.down") {
                    ForEach(SortOption.allCases) { option in
                        Button(option.title) { sort = option }
                    }
                }

                if filtered {
                    Button {
                        genre = nil
                        country = nil
                        year = nil
                    } label: {
                        PillLabel(title: "Сбросить", systemImage: "xmark")
                    }
                    .buttonStyle(CardButtonStyle())
                }
            }
            .focusSection()
        }
    }

    private func filterMenu<Content: View>(
        _ label: String,
        active: Bool,
        icon: String = "chevron.down",
        @ViewBuilder content: () -> Content
    ) -> some View {
        Menu {
            content()
        } label: {
            PillLabel(title: label, systemImage: icon, prominent: active, tint: .accentColor)
        }
        .menuStyle(.button)
        .buttonStyle(CardButtonStyle())
    }

    // MARK: - Loading

    private func loadFilters() async {
        guard genres.isEmpty else { return }
        async let g = try? api.genres()
        async let c = try? api.countries()
        genres = await g ?? []
        countries = await c ?? []
    }

    private func reload() async {
        loading = true
        page = 1
        hasMore = true
        let result = try? await fetch(page: 1)
        guard !Task.isCancelled else { return }
        items = result?.items ?? []
        hasMore = result?.hasMore ?? false
        page = result?.page ?? 1
        loading = false
    }

    private func loadMore() async {
        guard hasMore, !loading, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        let key = filterKey
        guard let result = try? await fetch(page: page + 1), key == filterKey else { return }
        let known = Set(items.map(\.id))
        items.append(contentsOf: result.items.filter { !known.contains($0.id) })
        page = result.page
        hasMore = result.hasMore
    }

    private func fetch(page: Int) async throws -> ItemsPage {
        try await api.browse(
            type: type,
            genre: fixedGenreID ?? genre?.id,
            country: country?.id,
            year: year,
            sort: sort.rawValue,
            page: page
        )
    }

    private static let years: [Int] = {
        let current = Calendar.current.component(.year, from: Date())
        return Array(stride(from: current, through: 1950, by: -1))
    }()
}
