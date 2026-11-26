import SwiftUI

@main
struct KinopubTVApp: App {
    @StateObject private var auth: AuthService
    @StateObject private var api: APIClient
    @StateObject private var player: PlayerCoordinator

    init() {
        let auth = AuthService()
        let api = APIClient(auth: auth)
        let player = PlayerCoordinator()
        player.api = api
        _auth = StateObject(wrappedValue: auth)
        _api = StateObject(wrappedValue: api)
        _player = StateObject(wrappedValue: player)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(auth)
                .environmentObject(api)
                .environmentObject(player)
                .preferredColorScheme(.dark)
        }
    }
}
