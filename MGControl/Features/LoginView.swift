import SwiftUI

struct LoginView: View {
    @Environment(VehicleStore.self) private var store
    @State private var phone = ""
    @State private var code = ""
    @State private var countdown = 0
    @State private var countdownTask: Task<Void, Never>?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case phone
        case code
    }

    private var canLogin: Bool {
        phone.count >= 11 && code.count >= 4
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.mgInk, Color.mgDeepRed],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    header
                        .padding(.top, 72)
                        .padding(.bottom, 40)
                    formCard
                    Text("演示模式：任意 11 位手机号 + 任意 4 位验证码即可登录，车辆数据均为模拟数据。")
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                        .padding(.top, 18)
                        .padding(.horizontal, 20)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onDisappear {
            countdownTask?.cancel()
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.mgRed, lineWidth: 3)
                    .frame(width: 74, height: 74)
                    .rotationEffect(.degrees(45))
                Text("MG")
                    .font(.system(size: 27, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 120, height: 108)

            Text("MG 控车")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("远程掌控，随时出发")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.6))
        }
    }

    private var formCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "iphone")
                    .foregroundStyle(Color.mgGray)
                TextField("请输入手机号", text: $phone)
                    .keyboardType(.numberPad)
                    .textContentType(.telephoneNumber)
                    .focused($focusedField, equals: .phone)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.mgBackground)
            )

            HStack(spacing: 12) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(Color.mgGray)
                TextField("验证码", text: $code)
                    .keyboardType(.numberPad)
                    .focused($focusedField, equals: .code)
                Button(countdown > 0 ? "\(countdown)s" : "获取验证码") {
                    sendCode()
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(countdown > 0 ? Color.mgGray : Color.mgRed)
                .disabled(countdown > 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.mgBackground)
            )

            Button {
                focusedField = nil
                Task { await store.login(phone: phone, code: code) }
            } label: {
                HStack(spacing: 8) {
                    if store.isLoading {
                        ProgressView().tint(.white)
                    }
                    Text("登录并连接车辆")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .foregroundStyle(.white)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(canLogin ? Color.mgRed : Color.mgRed.opacity(0.35))
                )
            }
            .disabled(!canLogin || store.isLoading)
            .padding(.top, 4)

            Button("一键体验演示账号") {
                phone = "13800138000"
                code = "8888"
                Task { await store.login(phone: phone, code: code) }
            }
            .font(.footnote)
            .foregroundStyle(Color.mgGray)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white)
        )
        .shadow(color: Color.black.opacity(0.2), radius: 24, x: 0, y: 12)
    }

    private func sendCode() {
        guard countdown == 0 else { return }
        focusedField = .code
        countdown = 60
        countdownTask?.cancel()
        countdownTask = Task {
            while !Task.isCancelled && countdown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                countdown -= 1
            }
        }
    }
}
