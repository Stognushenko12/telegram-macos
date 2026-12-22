import Foundation
import PlatformServices

#if !os(Windows)
public final class SessionNotificationBus: DesktopNotificationBus {
    private static let service = "org.freedesktop.Notifications"
    private static let path = "/org/freedesktop/Notifications"
    private let connection: DBusConnection

    public init(_ connection: DBusConnection) { self.connection = connection }

    public func observe(_ handler: @escaping (DesktopNotificationSignal) -> Void) -> PlatformObservation {
        let observations = [
            signal("NotificationClosed") { if case let .uint32(id)? = $0.first { handler(.closed(id)) } },
            signal("ActionInvoked") { if $0.count == 2, case let .uint32(id) = $0[0], let action = $0[1].text { handler(.invoked(id, action: action)) } },
            signal("NotificationReplied") { if $0.count == 2, case let .uint32(id) = $0[0], let text = $0[1].text { handler(.replied(id, text: text)) } },
            connection.observeOwner(of: Self.service) { _ in handler(.serverChanged) }
        ]
        return PlatformBlockObservation { observations.forEach { $0.cancel() } }
    }

    public func capabilities(_ reply: @escaping ([String]?) -> Void) {
        call("GetCapabilities") { reply((try? $0.get())?.first?.elements?.compactMap(\.text)) }
    }

    public func notify(_ call: DesktopNotificationCall, replaces: UInt32, reply: @escaping (UInt32?) -> Void) {
        self.call("Notify", call.arguments(replaces: replaces)) { result in
            guard case let .uint32(id)? = (try? result.get())?.first else { return reply(nil) }
            reply(id)
        }
    }

    public func close(id: UInt32) { call("CloseNotification", [.uint32(id)]) }

    private func signal(_ member: String, _ handler: @escaping ([DBusValue]) -> Void) -> PlatformObservation {
        connection.observe(sender: Self.service, path: Self.path, interface: Self.service, member: member, handler)
    }

    private func call(_ member: String, _ body: [DBusValue] = [], reply: ((Result<[DBusValue], DBusError>) -> Void)? = nil) {
        connection.call(Self.service, path: Self.path, interface: Self.service, member: member, body, reply: reply)
    }
}
#endif

extension DesktopNotificationCall {
    func arguments(replaces: UInt32) -> [DBusValue] {
        [.string("Telegram"), .uint32(replaces), .string("telegram"), .string(summary), .string(body), .array(of: "s", actions.map(DBusValue.string)),
         .dictionary(hints.mapValues { hint in
             switch hint {
             case let .string(text): return .string(text)
             case let .flag(value): return .bool(value)
             }
         }), .int32(-1)]
    }
}
