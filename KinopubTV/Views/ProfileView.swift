import SwiftUI

/// Профиль и настройки: подписка, качество видео, выход.
struct ProfileView: View {
    @EnvironmentObject private var auth: AuthService
    @EnvironmentObject private var api: APIClient

    @State private var user: UserInfo?
    @State private var quality = AppConfig.preferredQuality
    @State private var confirmLogout = false
    @AppStorage("kinopub.backgroundTrailers") private var backgroundTrailers = false

    var body: some View {
        HStack(alignment: .top, spacing: 100) {
            VStack(spacing: 30) {
                RemoteImage(url: user?.avatarURL) {
                    ZStack {
                        Circle().fill(.white.opacity(0.12))
                        Image(systemName: "person.fill")
                            .font(.system(size: 120))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 320, height: 320)
                .clipShape(Circle())

                Text(user?.displayName ?? "Профиль")
                    .font(.title2.weight(.bold))

                if let end = user?.subscriptionEnd {
                    Text("Подписка до \(Self.dateFormatter.string(from: end))")
                        .foregroundStyle(.secondary)
                } else if let user {
                    Text(user.subscription?.active == true ? "Подписка активна" : "Подписка неактивна")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 560)
            .padding(.top, 60)

            Form {
                Section("Воспроизведение") {
                    Picker("Качество видео", selection: $quality) {
                        ForEach(AppConfig.qualityOptions, id: \.value) { option in
                            Text(option.title).tag(option.value)
                        }
                    }
                    Toggle("Трейлеры на фоне", isOn: $backgroundTrailers)
                }

                Section("Аккаунт") {
                    LabeledContent("Логин", value: user?.username ?? "—")
                    if let days = user?.subscription?.days, days > 0 {
                        LabeledContent("Осталось дней", value: String(Int(days)))
                    }
                    LabeledContent("Сервер", value: AppConfig.apiBase)
                }

                Section {
                    Button("Выйти из аккаунта", role: .destructive) {
                        confirmLogout = true
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kinopub для Apple TV \(Self.version)")
                            .font(.caption.weight(.semibold))
                        Text("Неофициальный клиент kino.watch. Не связан с администрацией сервиса.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Разработчик: github.com/ShelyGanz")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    .focusable()
                }
            }
        }
        .onChange(of: quality) { _, value in
            AppConfig.preferredQuality = value
        }
        .task {
            user = try? await api.user()
        }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $confirmLogout) {
            Button("Выйти", role: .destructive) { auth.logout() }
            Button("Отмена", role: .cancel) {}
        }
    }

    private static let version: String = {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        return short
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMMM yyyy"
        return f
    }()
}
