public struct MediaId: Hashable {
    public var namespace: Int32
    public var id: Int64
    public init(namespace: Int32, id: Int64) {
        self.namespace = namespace
        self.id = id
    }
}

public protocol Media: AnyObject {}
