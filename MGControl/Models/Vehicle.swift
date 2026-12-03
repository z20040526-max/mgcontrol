import Foundation

struct Vehicle: Identifiable, Equatable {
    let id: UUID
    var brand: String
    var name: String
    var model: String
    var plateNumber: String
    var isOnline: Bool?
    var imageURL: URL?

    static let demo = Vehicle(
        id: UUID(uuidString: "A1B2C3D4-0000-0000-0000-000000000001") ?? UUID(),
        brand: "MG",
        name: "我的 MG4",
        model: "MG4 EV 520km 旗舰版",
        plateNumber: "沪A·D88888",
        isOnline: true,
        imageURL: nil
    )
}
