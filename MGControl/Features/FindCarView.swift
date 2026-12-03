import Foundation
import MapKit
import SwiftUI

struct FindCarView: View {
    @Environment(VehicleStore.self) private var store
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        NavigationStack {
            Group {
                if let status = store.status, let coordinate = status.coordinate {
                    mapContent(status, coordinate: coordinate)
                } else if store.status != nil {
                    noLocationContent
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.mgBackground)
                }
            }
            .navigationTitle("寻车")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { center(on: store.status?.coordinate) } label: {
                        Image(systemName: "location.fill").font(.system(size: 15, weight: .semibold))
                    }
                    .tint(.mgInk)
                    .disabled(store.status?.coordinate == nil)
                }
            }
        }
    }

    private var noLocationContent: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.slash.fill")
                .font(.system(size: 42))
                .foregroundStyle(Color.mgGray)
            Text("暂无车辆定位")
                .font(.headline)
                .foregroundStyle(Color.mgInk)
            Text("遥测未返回有效经纬度。可刷新后重试，应用不会使用演示坐标代替。")
                .font(.footnote)
                .foregroundStyle(Color.mgGray)
                .multilineTextAlignment(.center)
            Button("刷新车辆状态") { Task { await store.refresh() } }
                .buttonStyle(.bordered)
                .tint(.mgRed)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.mgBackground)
    }

    private func mapContent(_ status: VehicleStatus, coordinate: CLLocationCoordinate2D) -> some View {
        ZStack(alignment: .bottom) {
            Map(position: $position) {
                Annotation("我的车辆", coordinate: coordinate) {
                    ZStack {
                        Circle().fill(Color.mgRed.opacity(0.18)).frame(width: 64, height: 64)
                        Circle()
                            .fill(Color.mgRed)
                            .frame(width: 38, height: 38)
                            .shadow(color: Color.mgRed.opacity(0.5), radius: 8)
                        Image(systemName: "car.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat))
            .ignoresSafeArea(edges: .top)
            .onAppear { center(on: coordinate) }
            infoCard(status, coordinate: coordinate)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }

    private func infoCard(_ status: VehicleStatus, coordinate: CLLocationCoordinate2D) -> some View {
        CardContainer(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.mgRed)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("车辆位置").font(.caption).foregroundStyle(Color.mgGray)
                        Text(status.address ?? "车辆坐标已同步")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.mgInk)
                        Text(status.lastUpdated.map { "更新于 " + $0.formatted(date: .omitted, time: .shortened) } ?? "定位时间未知")
                            .font(.caption2)
                            .foregroundStyle(Color.mgGray)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 12) {
                    if store.capabilities.hornAndFlash {
                        actionButton(title: "鸣笛", icon: "speaker.wave.3.fill", tag: .horn) {
                            Task { await store.horn() }
                        }
                        actionButton(title: "闪灯", icon: "light.max", tag: .flash) {
                            Task { await store.flash() }
                        }
                    }
                    Button { openInMaps(coordinate) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                            Text("导航前往")
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .foregroundStyle(.white)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.mgInk))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func actionButton(title: String, icon: String, tag: ControlTag, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if store.busyTag == tag { ProgressView().tint(.mgRed) } else { Image(systemName: icon) }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .foregroundStyle(Color.mgRed)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.mgRed.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .disabled(store.isSending)
    }

    private func center(on coordinate: CLLocationCoordinate2D?) {
        guard let coordinate else { return }
        withAnimation(.easeInOut(duration: 0.5)) {
            position = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
                )
            )
        }
    }

    private func openInMaps(_ coordinate: CLLocationCoordinate2D) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = store.vehicle?.name ?? "我的车辆"
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
}
