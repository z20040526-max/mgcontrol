import SwiftUI

struct RootView: View {
    @Environment(VehicleStore.self) private var store

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                if store.isLoggedIn {
                    MainTabView()
                        .transition(.opacity)
                } else {
                    LoginView()
                        .transition(.opacity)
                }
            }

            if let toast = store.toast {
                ToastView(toast: toast)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.isLoggedIn)
        .background(Color.mgBackground.ignoresSafeArea())
    }
}
