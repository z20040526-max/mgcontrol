import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem {
                    Label("首页", systemImage: "house.fill")
                }

            ControlView()
                .tabItem {
                    Label("控车", systemImage: "steeringwheel")
                }

            FindCarView()
                .tabItem {
                    Label("寻车", systemImage: "location.fill")
                }

            VehicleStatusView()
                .tabItem {
                    Label("车辆", systemImage: "gauge.with.dots.needle.67percent")
                }
        }
        .tint(.mgRed)
    }
}
