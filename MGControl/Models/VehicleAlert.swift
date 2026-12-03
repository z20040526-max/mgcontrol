import Foundation

struct VehicleAlert: Identifiable, Equatable {
    enum Level: String, Equatable {
        case info
        case warning
        case critical
    }

    let id: UUID
    let code: String
    var title: String
    var message: String
    var date: Date
    var level: Level
    var isRead: Bool
    var imageURL: URL?

    init(
        id: UUID = UUID(),
        code: String,
        title: String,
        message: String,
        date: Date = Date(),
        level: Level,
        isRead: Bool = false,
        imageURL: URL? = nil
    ) {
        self.id = id
        self.code = code
        self.title = title
        self.message = message
        self.date = date
        self.level = level
        self.isRead = isRead
        self.imageURL = imageURL
    }

    static let samples: [VehicleAlert] = [
        VehicleAlert(
            code: "window",
            title: "车窗未关闭",
            message: "检测到 1 扇车窗处于开启状态，建议及时关闭。",
            date: Date().addingTimeInterval(-600),
            level: .warning
        ),
        VehicleAlert(
            code: "tire",
            title: "左后轮胎压偏低",
            message: "当前胎压 2.2 bar，低于标准值 2.4 bar，请检查轮胎。",
            date: Date().addingTimeInterval(-3600),
            level: .critical
        ),
        VehicleAlert(
            code: "service",
            title: "保养提醒",
            message: "距离下次保养还有 800 km，建议提前预约。",
            date: Date().addingTimeInterval(-86400),
            level: .info,
            isRead: true
        )
    ]
}
