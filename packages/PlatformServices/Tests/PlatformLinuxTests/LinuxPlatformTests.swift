import Foundation
import PlatformLinux
import PlatformServices
import XCTest

final class LinuxPlatformTests: XCTestCase {
    #if os(Linux)
    /// Needs a desktop session. PORTAL_SMOKE names a program that operates the dialog; it gets the step name and the folder.
    func testFilePanelsInADesktopSession() throws {
        guard let driver = ProcessInfo.processInfo.environment["PORTAL_SMOKE"] else { throw XCTSkip("PORTAL_SMOKE is not set") }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("portal-" + UUID().uuidString, isDirectory: true)
        let nested = folder.appendingPathComponent("Папка", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["a b.txt", "c#1%.txt", "Отчёт №1.txt"] { try Data().write(to: folder.appendingPathComponent(name)) }

        let previous = Platform.current
        defer { Platform.install(previous) }
        let connection = try DBusConnection()
        Platform.install(LinuxPlatform(base: previous, filePanels: PortalFilePanels(bus: SessionPortalBus(connection)),
                                       notifications: previous.notifications))
        let panels = Platform.current.filePanels
        let text = ["txt"]

        func drive(_ step: String) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: driver)
            process.arguments = [step, folder.path]
            try process.run()
        }
        func check<Value>(_ step: String, _ expected: String, _ names: @escaping (Value) -> [String],
                          _ show: (@escaping (PlatformPanelResult<Value>) -> Void) -> PlatformPanel, act: ((PlatformPanel) -> Void)? = nil) throws {
            var results: [String] = []
            let finished = expectation(description: step)
            let panel = show { result in
                switch result {
                case let .chosen(value): results.append(names(value).joined(separator: ", "))
                case .cancelled: results.append("cancelled")
                case .failed: results.append("failed")
                }
                finished.fulfill()
            }
            try drive(step)
            if let act = act { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { act(panel) } }
            wait(for: [finished], timeout: 40)
            print("portal smoke: \(step): \(results.joined(separator: " | "))")
            XCTAssertEqual(results, [expected], step)
        }
        let names: ([URL]) -> [String] = { $0.map(\.lastPathComponent) }

        try check("open", "Отчёт №1.txt", names, { panels.open(PlatformOpenPanelRequest(allowedFileExtensions: text, directoryURL: folder), host: .modal, completion: $0) })
        try check("open-many", "a b.txt, c#1%.txt, Отчёт №1.txt", names, {
            panels.open(PlatformOpenPanelRequest(allowsMultipleSelection: true, allowedFileExtensions: text, directoryURL: folder), host: .modal, completion: $0)
        })
        try check("folder", "Папка", names, {
            panels.open(PlatformOpenPanelRequest(canChooseFiles: false, canChooseDirectories: true, directoryURL: nested), host: .modal, completion: $0)
        })
        try check("save", "Отчёт 2.txt", { [$0.lastPathComponent] }, {
            panels.save(PlatformSavePanelRequest(nameFieldStringValue: "Отчёт 2", allowedFileExtensions: text, directoryURL: folder), host: .modal, completion: $0)
        })
        try check("dismiss", "cancelled", names, { panels.open(PlatformOpenPanelRequest(directoryURL: folder), host: .modal, completion: $0) })
        try check("cancel", "cancelled", names, { panels.open(PlatformOpenPanelRequest(directoryURL: folder), host: .modal, completion: $0) }, act: { $0.cancel() })
        try check("service-loss", "failed", names, { panels.open(PlatformOpenPanelRequest(directoryURL: folder), host: .modal, completion: $0) })
        XCTAssertEqual(connection.observationCount, 0)
    }

    /// Needs a desktop session with dunst. NOTIFICATION_SMOKE names a program that clicks the alert or restarts the server.
    func testNotificationsInADesktopSession() throws {
        guard let driver = ProcessInfo.processInfo.environment["NOTIFICATION_SMOKE"] else { throw XCTSkip("NOTIFICATION_SMOKE is not set") }
        let previous = Platform.current
        defer { Platform.install(previous) }
        let connection = try DBusConnection()
        Platform.install(LinuxPlatform(base: previous, filePanels: previous.filePanels,
                                       notifications: DesktopNotificationCenter(bus: SessionNotificationBus(connection))))
        let center = Platform.current.notifications
        let delegate = NotificationLog()
        center.delegate = delegate

        func drive(_ step: String) throws -> String {
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: driver)
            process.arguments = [step]
            process.standardOutput = output
            try process.run()
            let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func post(_ identifier: String, _ title: String) {
            let posted = expectation(description: title)
            center.post(PlatformNotificationRequest(identifier: identifier, title: title, body: "1 < 2 & 3", userInfo: ["accountId": Int64(1)])) { error in
                XCTAssertNil(error)
                posted.fulfill()
            }
            wait(for: [posted], timeout: 20)
        }
        func check(_ step: String, shown: String, delivered: [String], log: [String]) throws {
            let count = try drive("count-" + step)
            var identifiers: [String] = []
            let listed = expectation(description: step)
            center.delivered {
                identifiers = $0.map(\.identifier)
                listed.fulfill()
            }
            wait(for: [listed], timeout: 10)
            print("notification smoke: \(step): shown \(count), delivered \(identifiers), events \(delegate.log)")
            XCTAssertEqual(count, shown, step)
            XCTAssertEqual(identifiers, delivered, step)
            XCTAssertEqual(delegate.log, log, step)
            delegate.log = []
        }

        post("m1", "Первое")
        try check("post", shown: "1", delivered: ["m1"], log: ["delivered m1"])
        post("m1", "Второе")
        try check("replace", shown: "1", delivered: ["m1"], log: ["delivered m1"])
        let opened = expectation(description: "opened")
        delegate.onResponse = { opened.fulfill() }
        _ = try drive("click")
        wait(for: [opened], timeout: 10)
        try check("click", shown: "0", delivered: [], log: ["opened m1"])
        post("m2", "Третье")
        center.removeDelivered(identifiers: ["m2"])
        try check("clear", shown: "0", delivered: [], log: ["delivered m2"])
        post("m3", "Четвёртое")
        _ = try drive("restart")
        try check("restart", shown: "0", delivered: [], log: ["delivered m3"])
        post("m4", "Пятое")
        try check("post-after-restart", shown: "1", delivered: ["m4"], log: ["delivered m4"])
    }
    #endif

    func testOnlyTheLinuxProvidersAreReplaced() {
        let base = Platform.current
        let panels = Panels()
        let notifications = DesktopNotificationCenter(bus: SilentServer())
        let platform = LinuxPlatform(base: base, filePanels: panels, notifications: notifications)
        XCTAssertTrue(platform.filePanels === panels)
        XCTAssertTrue(platform.pasteboard(named: "drag") === base.pasteboard(named: "drag"))
        XCTAssertTrue(platform.notifications === notifications)
    }
}

private final class Panels: PlatformFilePanels {
    private final class Panel: PlatformPanel {
        func cancel() {}
    }

    func open(_ request: PlatformOpenPanelRequest, host: PlatformPanelHost, willPresent: ((PlatformPanel) -> Void)?,
              completion: @escaping (PlatformPanelResult<[URL]>) -> Void) -> PlatformPanel { Panel() }
    func save(_ request: PlatformSavePanelRequest, host: PlatformPanelHost, willPresent: ((PlatformPanel) -> Void)?,
              completion: @escaping (PlatformPanelResult<URL>) -> Void) -> PlatformPanel { Panel() }
}

private final class SilentServer: DesktopNotificationBus {
    func observe(_ handler: @escaping (DesktopNotificationSignal) -> Void) -> PlatformObservation { PlatformBlockObservation {} }
    func capabilities(_ reply: @escaping ([String]?) -> Void) {}
    func notify(_ call: DesktopNotificationCall, replaces: UInt32, reply: @escaping (UInt32?) -> Void) {}
    func close(id: UInt32) {}
}

private final class NotificationLog: PlatformNotificationsDelegate {
    var log: [String] = []
    var onResponse: (() -> Void)?

    func platformNotificationDelivered(_ notification: PlatformDeliveredNotification) { log.append("delivered " + notification.identifier) }

    func platformNotification(_ notification: PlatformDeliveredNotification, didReceive response: PlatformNotificationResponse) {
        log.append("\(response) " + notification.identifier)
        onResponse?()
    }
}
