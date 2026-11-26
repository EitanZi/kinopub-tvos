import SwiftUI

/// История просмотров по дням; выбор карточки продолжает просмотр.
struct HistoryView: View {
    @EnvironmentObject private var api: APIClient
    @EnvironmentObject private var player: PlayerCoordinator

    @State private var entries: [HistoryEntry] = []
    @State private var loading = true

    private let columns = Array(repeating: GridItem(.fixed(400), spacing: 48), count: 4)

    var body: some View {
        Group {
            if loading {
                LoadingView()
            } else if entries.isEmpty {
                EmptyStateView(
                    title: "История пуста",
                    systemImage: "clock",
                    message: "Просмотры будут отображаться здесь"
                )
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 40) {
                        Text("История")
                            .font(.largeTitle.weight(.bold))

                        ForEach(days) { day in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(Self.title(for: day.date))
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.secondary)

                                LazyVGrid(columns: columns, alignment: .leading, spacing: 60) {
                                    ForEach(day.entries) { entry in
                                        Button {
                                            Playback.resume(entry, api: api, player: player)
                                        } label: {
                                            WideCard(
                                                image: entry.thumbnail,
                                                title: entry.item.russianTitle,
                                                subtitle: entry.episodeLine,
                                                badge: entry.isInProgress ? entry.remainingText : nil,
                                                progress: entry.progress,
                                                width: 400
                                            )
                                        }
                                        .buttonStyle(CardButtonStyle())
                                    }
                                }
                                .padding(.vertical, 20)
                            }
                            .focusSection()
                        }
                    }
                    .padding(.bottom, 80)
                }
                .scrollClipDisabled()
            }
        }
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .kinopubPlaybackDidEnd)) { _ in
            Task { await load() }
        }
    }

    private func load() async {
        if let history = try? await api.history() {
            entries = history.dedupedByItem()
        }
        loading = false
    }

    // MARK: - Grouping

    private struct Day: Identifiable {
        let date: Date
        let entries: [HistoryEntry]
        var id: Date { date }
    }

    private var days: [Day] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.lastSeenDate) }
        return grouped.keys.sorted(by: >).map { day in
            Day(date: day, entries: grouped[day]!.sorted { ($0.lastSeen ?? 0) > ($1.lastSeen ?? 0) })
        }
    }

    private static func title(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Сегодня" }
        if calendar.isDateInYesterday(date) { return "Вчера" }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: Date())
        return (sameYear ? dayFormatter : dayYearFormatter).string(from: date)
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMMM"
        return f
    }()

    private static let dayYearFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMMM yyyy"
        return f
    }()
}
