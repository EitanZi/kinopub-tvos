import SwiftUI

/// Вход через device-flow kino.watch: код на экране + QR-код страницы входа.
struct LoginView: View {
    @EnvironmentObject private var auth: AuthService

    @State private var device: AuthService.DeviceAuth?
    @State private var loading = false
    @State private var refreshTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.16, green: 0.18, blue: 0.24), Color(red: 0.06, green: 0.06, blue: 0.09)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            HStack(alignment: .center, spacing: 120) {
                VStack(alignment: .leading, spacing: 36) {
                    HStack(spacing: 24) {
                        Image(systemName: "play.tv.fill")
                            .font(.system(size: 64))
                        Text("Kinopub")
                            .font(.system(size: 76, weight: .bold))
                    }

                    Text("Войдите в аккаунт kino.watch")
                        .font(.title2.weight(.semibold))

                    VStack(alignment: .leading, spacing: 18) {
                        step(1, "Откройте на телефоне или компьютере")
                        Text(displayURL)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.tint)
                            .padding(.leading, 64)
                        step(2, "Введите код:")
                    }

                    codeView
                        .padding(.leading, 64)

                    if let error = auth.authError {
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }

                    Button {
                        Task { await start() }
                    } label: {
                        Label("Получить новый код", systemImage: "arrow.clockwise")
                    }
                    .disabled(loading)
                    .padding(.top, 10)
                }
                .frame(maxWidth: 900, alignment: .leading)

                VStack(spacing: 24) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(.white)
                        if let url = device?.verificationURL {
                            QRCodeView(text: url.absoluteString)
                                .padding(28)
                        } else if loading {
                            ProgressView().tint(.black)
                        } else {
                            Image(systemName: "qrcode")
                                .font(.system(size: 160))
                                .foregroundStyle(.black.opacity(0.15))
                        }
                    }
                    .frame(width: 400, height: 400)

                    Text("Или отсканируйте QR-код")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(80)
        }
        .task { await start() }
        .onDisappear {
            refreshTask?.cancel()
            auth.cancelAuthorization()
        }
    }

    private var displayURL: String {
        guard let url = device?.verificationURL else { return "kino.watch/device" }
        let host = url.host ?? ""
        return host + url.path
    }

    @ViewBuilder
    private var codeView: some View {
        if let code = device?.userCode {
            Text(code)
                .font(.system(size: 88, weight: .heavy, design: .monospaced))
                .tracking(14)
                .padding(.horizontal, 44)
                .padding(.vertical, 16)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        } else if loading {
            HStack(spacing: 20) {
                ProgressView()
                Text("Получаю код…").foregroundStyle(.secondary)
            }
            .frame(height: 140)
        } else {
            Text("— — — —")
                .font(.system(size: 88, weight: .heavy, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(height: 140)
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(spacing: 20) {
            Text("\(number)")
                .font(.headline)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.15), in: Circle())
            Text(text)
                .font(.headline)
        }
    }

    private func start() async {
        loading = true
        device = nil
        refreshTask?.cancel()
        defer { loading = false }
        do {
            let result = try await auth.startDeviceAuth()
            device = result
            // Код живёт ограниченное время — обновляем его заранее сами,
            // чтобы на экране всегда был действующий.
            refreshTask = Task {
                let delay = max(30, result.expiresIn - 10)
                try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
                guard !Task.isCancelled, !auth.isAuthenticated else { return }
                await start()
            }
        } catch {
            auth.authError = error.localizedDescription
        }
    }
}
