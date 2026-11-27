/// Identity and capabilities of one evdev device, as read with the evdev ioctls.
public struct DeviceCapabilities: Equatable, Sendable {
    public var name: String
    public var busType: UInt16
    public var vendor: UInt16
    public var product: UInt16
    public var version: UInt16
    public var eventTypes: EvdevBitSet
    public var keys: EvdevBitSet
    public var relativeAxes: EvdevBitSet
    public var miscEvents: EvdevBitSet
    public var properties: EvdevBitSet

    public init(
        name: String, busType: UInt16, vendor: UInt16, product: UInt16, version: UInt16,
        eventTypes: EvdevBitSet, keys: EvdevBitSet, relativeAxes: EvdevBitSet,
        miscEvents: EvdevBitSet, properties: EvdevBitSet
    ) {
        self.name = name
        self.busType = busType
        self.vendor = vendor
        self.product = product
        self.version = version
        self.eventTypes = eventTypes
        self.keys = keys
        self.relativeAxes = relativeAxes
        self.miscEvents = miscEvents
        self.properties = properties
    }
}

/// How Gesto treats a device.
public enum DeviceRole: Equatable, Sendable {
    /// A relative pointing device with a right button: Gesto grabs it and mirrors it.
    case mouse
    /// One of Gesto's own uinput devices. Never grabbed, or Gesto would read its own output.
    case ownVirtualDevice
    /// Keyboards, touchpads and everything else. Left alone.
    case other
}

/// Names of Gesto's own uinput devices. The prefix keeps Gesto from grabbing its own twins.
public enum VirtualDeviceIdentity {
    public static let namePrefix = "Gesto virtual"
    public static let keyboardName = "Gesto virtual keyboard"
    private static let mouseNamePrefix = "Gesto virtual mouse: "
    /// uinput names are limited to 80 bytes including the terminating NUL.
    private static let maximumNameBytes = 79

    /// "Gesto virtual mouse: <source>", at most 79 UTF-8 bytes, cut on a character boundary.
    public static func mouseName(mirroring source: String) -> String {
        var name = mouseNamePrefix
        var bytes = name.utf8.count
        for character in source {
            let length = String(character).utf8.count
            if bytes + length > maximumNameBytes { break }
            name.append(character)
            bytes += length
        }
        return name
    }
}

public extension DeviceCapabilities {
    /// Own twins are recognized by name first, then a device counts as a mouse if it has relative
    /// X/Y motion and a right button but no absolute axes (touchpads, tablets) and no finger touch.
    var role: DeviceRole {
        if name.hasPrefix(VirtualDeviceIdentity.namePrefix) { return .ownVirtualDevice }
        let hasPointerMotion = eventTypes.contains(Int(EventType.rel))
            && relativeAxes.contains(Int(EventCode.relX))
            && relativeAxes.contains(Int(EventCode.relY))
        let hasRightButton = keys.contains(Int(EventCode.btnRight))
        let isTouchDevice = eventTypes.contains(Int(EventType.abs))
            || keys.contains(Int(EventCode.btnTouch))
            || keys.contains(Int(EventCode.btnToolFinger))
        return hasPointerMotion && hasRightButton && !isTouchDevice ? .mouse : .other
    }
}

/// Capabilities of the uinput twin that mirrors one mouse.
public struct VirtualDeviceSpec: Equatable, Sendable {
    public var name: String
    public var busType: UInt16
    public var vendor: UInt16
    public var product: UInt16
    public var version: UInt16
    public var eventTypes: [UInt16]
    public var keys: [UInt16]
    public var relativeAxes: [UInt16]
    public var miscEvents: [UInt16]
    public var properties: [UInt16]

    /// Mirrors keys, relative axes, misc events and properties of `source`. Event types are limited
    /// to SYN, KEY, REL and MSC: the twin never carries absolute or force-feedback events.
    public init(mirroring source: DeviceCapabilities) {
        let mirrored: Set<UInt16> = [EventType.syn, EventType.key, EventType.rel, EventType.msc]
        name = VirtualDeviceIdentity.mouseName(mirroring: source.name)
        busType = EventCode.busVirtual
        vendor = source.vendor
        product = source.product
        version = source.version
        eventTypes = source.eventTypes.setBits.map { UInt16($0) }.filter { mirrored.contains($0) }
        keys = source.keys.setBits.map { UInt16($0) }
        relativeAxes = source.relativeAxes.setBits.map { UInt16($0) }
        miscEvents = source.miscEvents.setBits.map { UInt16($0) }
        properties = source.properties.setBits.map { UInt16($0) }
    }

    /// `true` for events the twin can carry.
    public func forwards(_ event: InputEvent) -> Bool {
        eventTypes.contains(event.type)
    }
}
