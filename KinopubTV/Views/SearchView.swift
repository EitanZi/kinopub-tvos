import SwiftUI

/// Поиск с системной клавиатурой tvOS (и диктовкой с пульта).
struct SearchView: View {
    @EnvironmentObject private var api: APIClient

    @State private var query = ""
    @State private var results: [KinopubItem] = []
    @State private var loading = false

    private let columns = Array(repeating: GridItem(.fixed(Layout.posterWidth), spacing: 52), count: 6)

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            if loading && results.isEmpty {
                ProgressView().frame(maxWidth: .infinity, minHeight: 400)
            } else if results.isEmpty {
                if !trimmed.isEmpty {
                    EmptyStateView(
                        title: "Ничего не найдено",
                        systemImage: "magnifyingglass",
                        message: "Попробуйте другое название"
                    )
                    .frame(minHeight: 400)
                }
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 70) {
                    ForEach(results) { item in
                        NavigationLink(value: item) {
                            PosterCard(item: item)
                        }
                        .buttonStyle(CardButtonStyle())
                    }
                }
                .padding(.vertical, 40)
            }
        }
        .scrollClipDisabled()
        .searchable(text: $query, prompt: "Фильмы, сериалы, аниме")
        .task(id: trimmed) { await search() }
    }

    private var trimmed: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func search() async {
        let q = trimmed
        guard !q.isEmpty else {
            results = []
            return
        }
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled else { return }
        loading = true
        let found = (try? await api.search(q)) ?? []
        guard !Task.isCancelled else { return }
        results = found
        loading = false
    }
}
