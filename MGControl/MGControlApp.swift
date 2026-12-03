import SwiftUI

@main
struct MGControlApp: App {
    @State private var store = VehicleStore(service: MockVehicleService(), mode: .demo, capabilities: .demo)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(.mgRed)
                .preferredColorScheme(.light)
        }
    }

    static func personalOnlineStore(
        configuration: PersonalOnlineConfiguration,
        authenticationConfiguration: SaicAuthenticationConfiguration,
        vehicleSigner: RequestSigning,
        authenticationSigner: RequestSigning
    ) -> VehicleStore {
        let keychain = KeychainStore()
        let clock = SystemMGClock()
        let authenticationBackend = SaicAuthenticationBackend(
            configuration: authenticationConfiguration,
            signer: authenticationSigner,
            keychain: keychain,
            clock: clock
        )
        let auth = AuthService(backend: authenticationBackend, keychain: keychain, clock: clock)
        let client = APIClient(
            baseURL: configuration.baseURL,
            signer: vehicleSigner,
            authService: auth,
            staticHeaders: configuration.staticHeaders,
            clock: clock
        )
        let service = ZOneVehicleService(
            client: client,
            configuration: configuration,
            keychain: keychain,
            clock: clock
        )
        return VehicleStore(
            service: service,
            authService: auth,
            mode: .online,
            capabilities: .online(configuration: configuration),
            clock: clock
        )
    }
}
