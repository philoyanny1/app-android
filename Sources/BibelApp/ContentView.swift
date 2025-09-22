#if canImport(SwiftUI)
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var userSession: UserSession
    
    var body: some View {
        Group {
            if userSession.isLoggedIn {
                if userSession.isEventMode {
                    if userSession.isEventAdmin {
                        AdminDashboardView()
                    } else {
                        EventDashboardView()
                    }
                } else if let role = userSession.role {
                    MainTabView(userRole: role, onLogout: userSession.logout)
                } else {
                    LoadingView()
                        .onAppear {
                            userSession.checkAuthState()
                        }
                }
            } else {
                LoginView()
            }
        }
        .animation(.easeInOut, value: userSession.isLoggedIn)
        .transition(.slide)
    }
}

struct LoadingView: View {
    var body: some View {
        VStack {
            ProgressView("Lade Benutzerinformationen...")
                .progressViewStyle(CircularProgressViewStyle())
                .padding()
        }
    }
}
#endif
