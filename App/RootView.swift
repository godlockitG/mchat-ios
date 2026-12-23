import SwiftUI

struct RootView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            app.palette.bg.ignoresSafeArea()
            switch app.route {
            case .loading:
                LoadingView()
            case .login:
                LoginView()
            case .chats:
                ChatsView()
            case .chat(let id, let title):
                ChatView(chatId: id, initialTitle: title).id(id)
            case .settings:
                SettingsView()
            case .profile(let uid):
                ProfileView(uid: uid).id(uid)
            case .cloud:
                CloudView()
            }
        }
        .preferredColorScheme(app.palette.isDark ? .dark : .light)
        .tint(app.palette.accent)
        .toast($app.toast)
        .onAppear { app.bootstrap() }
        .onChange(of: scenePhase) { phase in
            app.handleScenePhase(phase)
        }
    }
}
