import Foundation
import MapKit
import SwiftUI

struct FindCarView: View {
    @Environment(VehicleStore.self) private var store
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        NavigationStack {
            Group {
                if let status = store.status {
                    mapContent(status)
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
                    Button {
                        center(on: store.status?.coordinate)
                    } label: {
                        Image(systemName: "location.fill")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .tint(.mgInk)
                }
            }
        }
    }

    private func mapContent(_ status: VehicleStatus) -> some View {
        ZStack(alignment: .bottom) {
            Map(position: $position) {
                Annotation("我的车辆", coordinate: status.coordinate) {
                    ZStack {
                        Circle()
                            .fill(Color.mgRed.opacity(0.18))
                            .frame(width: 64, height: 64)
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
            .onAppear {
                center(on: status.coordinate)
            }

            infoCard(status)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }

    private func infoCard(_ status: VehicleStatus) -> some View {
        CardContainer(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.mgRed)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("车辆位置")
                            .font(.caption)
                            .foregroundStyle(Color.mgGray)
                        Text(status.address)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.mgInk)
                        Text("更新于 " + status.lastUpdated.formatted(date: .omitted, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(Color.mgGray)
                    }

                    Spacer(minLength: 0)
                }

                HStack(spacing: 12) {
                    actionButton(title: "鸣笛", icon: "speaker.wave.3.fill", tag: .horn) {
                        Task { await store.horn() }
                    }

                    actionButton(title: "闪灯", icon: "light.max", tag: .flash) {
                        Task { await store.flash() }
                    }

                    Button {
                        openInMaps(status.coordinate)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                            Text("导航前往")
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .foregroundStyle(.white)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.mgInk)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func actionButton(
        title: String,
        icon: String,
        tag: ControlTag,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if store.busyTag == tag {
                    ProgressView().tint(.mgRed)
                } else {
                    Image(systemName: icon)
                }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .foregroundStyle(Color.mgRed)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.mgRed.opacity(0.1))
            )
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
        let placemark = MKPlacemark(coordinate: coordinate)
        let item = MKMapItem(placemark: placemark)
        item.name = store.vehicle?.name ?? "我的车辆"
        let options: [String: Any] = [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
        ]
        item.openInMaps(launchOptions: options)
    }
}
