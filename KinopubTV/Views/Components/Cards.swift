import SwiftUI

// MARK: - Layout

enum Layout {
    static let posterWidth: CGFloat = 250
    static let posterHeight: CGFloat = 375
    static let wideWidth: CGFloat = 470
    static let wideHeight: CGFloat = 264
    static let rowSpacing: CGFloat = 48
    static let sectionSpacing: CGFloat = 60
    static let corner: CGFloat = 14
}

// MARK: - Button style

/// Кнопка без системного «пузыря» фокуса: эффект подъёма рисует сама
/// карточка (через `\.isFocused`), а кнопка лишь чуть «нажимается».
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    /// Вызывает `action`, когда элемент получает фокус.
    func onFocusGained(_ action: @escaping () -> Void) -> some View {
        modifier(FocusGainedModifier(action: action))
    }
}

private struct FocusGainedModifier: ViewModifier {
    @FocusState private var focused: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .onChange(of: focused) { _, isFocused in
                if isFocused { action() }
            }
    }
}

/// Подъём карточки при фокусе — в духе системных постеров tvOS.
private struct FocusLift: ViewModifier {
    let focused: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(focused ? 1.09 : 1)
            .shadow(color: .black.opacity(focused ? 0.55 : 0.2), radius: focused ? 26 : 8, y: focused ? 18 : 4)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: focused)
    }
}

// MARK: - Poster

struct PosterCard: View {
    let item: KinopubItem
    @Environment(\.isFocused) private var focused

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .topTrailing) {
                RemoteImage(url: item.bestPoster) {
                    PosterPlaceholder(title: item.russianTitle)
                }
                .frame(width: Layout.posterWidth, height: Layout.posterHeight)
                .clipShape(RoundedRectangle(cornerRadius: Layout.corner, style: .continuous))

                if item.is4K {
                    Text("4K")
                        .font(.caption2.weight(.heavy))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
                        .padding(10)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: Layout.corner, style: .continuous)
                    .strokeBorder(.white.opacity(focused ? 0.5 : 0.06), lineWidth: focused ? 3 : 1)
            }
            .modifier(FocusLift(focused: focused))

            VStack(alignment: .leading, spacing: 4) {
                Text(item.russianTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(focused ? .primary : .secondary)
                    .lineLimit(1)
                MetaLine(year: item.year, rating: item.rating)
            }
            .frame(width: Layout.posterWidth, alignment: .leading)
            .offset(y: focused ? 14 : 0)
            .animation(.easeOut(duration: 0.2), value: focused)
        }
        .frame(width: Layout.posterWidth, alignment: .leading)
    }
}

struct MetaLine: View {
    let year: Int?
    let rating: Double?

    var body: some View {
        HStack(spacing: 8) {
            if let year {
                Text(verbatim: String(year))
            }
            if let rating {
                HStack(spacing: 4) {
                    Image(systemName: "star.fill").foregroundStyle(.yellow)
                    Text(String(format: "%.1f", rating))
                }
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

// MARK: - Wide card

/// Широкая карточка 16:9: «Продолжить просмотр», история, серии.
struct WideCard: View {
    let image: URL?
    let title: String
    var subtitle: String? = nil
    var badge: String? = nil
    var progress: Double = 0
    var watched = false
    var width: CGFloat = Layout.wideWidth

    @Environment(\.isFocused) private var focused

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(url: image) {
                    PosterPlaceholder()
                }
                .frame(width: width, height: width * 9 / 16)

                LinearGradient(
                    colors: [.clear, .black.opacity(0.65)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 10) {
                    if let badge {
                        HStack(spacing: 6) {
                            Image(systemName: watched ? "checkmark.circle.fill" : "play.fill")
                            Text(badge)
                        }
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    if progress > 0.01 {
                        WatchProgressBar(fraction: progress)
                    }
                }
                .padding(14)
            }
            .frame(width: width, height: width * 9 / 16)
            .clipShape(RoundedRectangle(cornerRadius: Layout.corner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Layout.corner, style: .continuous)
                    .strokeBorder(.white.opacity(focused ? 0.5 : 0.06), lineWidth: focused ? 3 : 1)
            }
            .modifier(FocusLift(focused: focused))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(focused ? .primary : .secondary)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(width: width, alignment: .leading)
            .offset(y: focused ? 12 : 0)
            .animation(.easeOut(duration: 0.2), value: focused)
        }
        .frame(width: width, alignment: .leading)
    }
}

struct WatchProgressBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.3))
                Capsule()
                    .fill(.white)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 6)
    }
}

// MARK: - Rows

/// Горизонтальная «полка» с заголовком.
struct Shelf<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(title)
                .font(.title3.weight(.bold))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Layout.rowSpacing) {
                    content()
                }
                .padding(.vertical, 30)
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }
}

/// Ряд постеров, ведущих на карточку тайтла.
struct PosterShelf: View {
    let title: String
    let items: [KinopubItem]
    var onFocus: ((KinopubItem) -> Void)? = nil

    var body: some View {
        Shelf(title: title) {
            ForEach(items) { item in
                NavigationLink(value: item) {
                    PosterCard(item: item)
                }
                .buttonStyle(CardButtonStyle())
                .onFocusGained { onFocus?(item) }
            }
        }
    }
}

// MARK: - Pills

/// Капсульная кнопка действия (Смотреть / Трейлер / фильтры).
struct PillLabel: View {
    let title: String
    var systemImage: String? = nil
    var prominent = false
    var tint: Color = .white

    @Environment(\.isFocused) private var focused

    var body: some View {
        HStack(spacing: 12) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
                .lineLimit(1)
        }
        .font(.headline)
        .padding(.horizontal, 34)
        .padding(.vertical, 18)
        .foregroundStyle(focused ? Color.black : Color.white)
        .background(
            Capsule().fill(focused ? AnyShapeStyle(Color.white) : (prominent ? AnyShapeStyle(tint.opacity(0.55)) : AnyShapeStyle(.white.opacity(0.16))))
        )
        .scaleEffect(focused ? 1.06 : 1)
        .shadow(color: .black.opacity(focused ? 0.4 : 0), radius: 16, y: 8)
        .animation(.easeOut(duration: 0.18), value: focused)
    }
}

// MARK: - States

struct LoadingView: View {
    var body: some View {
        ProgressView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyStateView: View {
    let title: String
    let systemImage: String
    var message: String? = nil
    var retry: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 30) {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
            } description: {
                if let message { Text(message) }
            }
            if let retry {
                Button("Повторить", action: retry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
