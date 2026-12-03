import SwiftUI

struct CardContainer<Content: View>: View {
    var padding: CGFloat
    let content: Content

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 12, x: 0, y: 6)
    }
}

struct BatteryRing: View {
    let level: Int
    var size: CGFloat = 120
    var lineWidth: CGFloat = 12

    private var ringColor: Color {
        if level <= 20 { return .mgRed }
        if level <= 40 { return .mgAmber }
        return .mgGreen
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.mgDivider, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(level, 100))) / 100)
                .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.7), value: level)
            VStack(spacing: 2) {
                Text("\(level)%")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.mgInk)
                Text("电量")
                    .font(.caption2)
                    .foregroundStyle(Color.mgGray)
            }
        }
        .frame(width: size, height: size)
    }
}

struct QuickActionButton: View {
    let title: String
    let subtitle: String
    let systemImage: String
    var isActive: Bool = false
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(isActive ? Color.mgRed : Color.mgRed.opacity(0.08))
                        .frame(width: 40, height: 40)
                    if isLoading {
                        ProgressView()
                            .tint(isActive ? .white : .mgRed)
                    } else {
                        Image(systemName: systemImage)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(isActive ? Color.white : Color.mgRed)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.mgInk)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Color.mgGray)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isActive ? Color.mgRed.opacity(0.35) : Color.mgDivider, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
    }
}

struct ControlRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let isOn: Bool
    var isBusy: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isOn ? Color.mgRed : Color.mgGray)
                    .frame(width: 42, height: 42)
                    .background(
                        Circle().fill(isOn ? Color.mgRed.opacity(0.12) : Color.mgBackground)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.mgInk)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.mgGray)
                }

                Spacer(minLength: 8)

                if isBusy {
                    ProgressView().tint(.mgRed)
                } else {
                    Text(isOn ? "已开启" : "已关闭")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isOn ? Color.mgRed : Color.mgGray)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(isOn ? Color.mgRed.opacity(0.12) : Color.mgBackground)
                        )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }
}

struct AlertRow: View {
    let alert: VehicleAlert

    private var iconColor: Color {
        switch alert.level {
        case .info: return .mgGray
        case .warning: return .mgAmber
        case .critical: return .mgRed
        }
    }

    private var iconName: String {
        switch alert.level {
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "exclamationmark.octagon.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: iconName)
                .font(.system(size: 16))
                .foregroundStyle(iconColor)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(alert.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.mgInk)
                    if !alert.isRead {
                        Circle()
                            .fill(Color.mgRed)
                            .frame(width: 6, height: 6)
                    }
                }
                Text(alert.message)
                    .font(.caption)
                    .foregroundStyle(Color.mgGray)
                    .fixedSize(horizontal: false, vertical: true)
                if let imageURL = alert.imageURL {
                    AsyncImage(url: imageURL) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                                .frame(width: 112, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .frame(width: 112, height: 72)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.mgBackground))
                }
                Text(alert.date.formatted(date: .numeric, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(Color.mgGray.opacity(0.8))
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}

struct ToastView: View {
    let toast: VehicleStore.Toast

    private var iconName: String {
        switch toast.style {
        case .success: return "checkmark.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        case .info: return "info.circle.fill"
        }
    }

    private var backgroundColor: Color {
        switch toast.style {
        case .success: return Color.mgInk
        case .error: return Color.mgRed
        case .info: return Color.mgInk
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: iconName)
                .font(.system(size: 15, weight: .semibold))
            Text(toast.text)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.leading)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            Capsule().fill(backgroundColor)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
        .padding(.horizontal, 20)
    }
}
