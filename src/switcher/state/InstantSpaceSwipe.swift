import Cocoa

/// Synthesizes a private Dock-swipe gesture that macOS completes in one frame. Technique from
/// https://github.com/jurplel/InstantSpaceSwitcher — an extreme velocity makes the WindowServer's
/// animation interpolator finish in a single tick, so the Space switch looks instant.
/// Used to pre-switch to a window's Space before focusing, suppressing macOS's cross-space animation.
enum InstantSpaceSwipeDirection { case left, right }

enum InstantSpaceSwipe {
    /// Private CGEventField IDs observed in real Dock-swipe traces. Do not rename/reorder.
    private static let kCGSEventTypeField = CGEventField(rawValue: 55)!
    private static let kCGEventGestureHIDType = CGEventField(rawValue: 110)!
    private static let kCGEventGestureScrollY = CGEventField(rawValue: 119)!
    private static let kCGEventGestureSwipeMotion = CGEventField(rawValue: 123)!
    private static let kCGEventGestureSwipeVelocityX = CGEventField(rawValue: 129)!
    private static let kCGEventGestureSwipeVelocityY = CGEventField(rawValue: 130)!
    private static let kCGEventGesturePhase = CGEventField(rawValue: 132)!
    private static let kCGEventScrollGestureFlagBits = CGEventField(rawValue: 135)!
    private static let kCGEventGestureZoomDeltaX = CGEventField(rawValue: 139)!
    private static let kCGEventGestureSwipeProgress = CGEventField(rawValue: 124)!
    private static let kCGEventGestureSwipePositionX = CGEventField(rawValue: 125)!
    private static let kCGEventGesturePhaseAlias = CGEventField(rawValue: 134)!
    private static let kCGEventGestureZoomDeltaY = CGEventField(rawValue: 138)!
    private static let kCGEventGestureTimestamp = CGEventField(rawValue: 169)!

    private static let kCGSEventGesture: Int64 = 29
    private static let kCGSEventDockControl: Int64 = 30
    private static let kIOHIDEventTypeDockSwipe: Int64 = 23
    private static let kCGGestureMotionHorizontal: Int64 = 1

    static let phaseBegan: Int64 = 1
    static let phaseChanged: Int64 = 2
    static let phaseEnded: Int64 = 4

    private static let instantVelocity: Double = 999_999.0
    private static let serializedVelocity: Double = 9_999.0
    private static let serializedProgress: Double = 0.000016
    private static let serializedPositionX: Double = 0.1
    private static let payloadFieldId: UInt16 = 4205
    private static let settleTimeout: TimeInterval = 1
    private static var lastFire: (target: UInt64, uptime: TimeInterval)?

    static func isSettling(currentSpaceId: UInt64) -> Bool {
        guard let lastFire else { return false }
        return isSettling(target: lastFire.target, current: currentSpaceId,
            elapsed: ProcessInfo.processInfo.systemUptime - lastFire.uptime)
    }

    static func isSettling(target: UInt64, current: UInt64, elapsed: TimeInterval) -> Bool {
        target != current && elapsed < settleTimeout
    }

    static func fire(_ direction: InstantSpaceSwipeDirection, steps: Int, to target: UInt64) {
        lastFire = (target, ProcessInfo.processInfo.systemUptime)
        if #available(macOS 27.0, *) {
            fireSerialized(direction, steps: steps)
        } else {
            fireLegacy(direction, steps: steps)
        }
    }

    static func fireSerialized(_ direction: InstantSpaceSwipeDirection, steps: Int) {
        guard steps > 0 else { return }
        let natural = UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true
        let sign = serializedSign(direction, naturalScrolling: natural)
        for _ in 0..<steps {
            for phase in [phaseBegan, phaseChanged, phaseEnded] {
                guard postSerializedPhase(phase, sign) else { return }
            }
        }
    }

    static func serializedSign(_ direction: InstantSpaceSwipeDirection, naturalScrolling: Bool) -> Double {
        (direction == .right) == naturalScrolling ? -1 : 1
    }

    private static func postSerializedPhase(_ phase: Int64, _ sign: Double) -> Bool {
        guard let dock = CGEvent(source: nil), let gesture = CGEvent(source: nil) else { return false }
        let timestamp = mach_absolute_time()
        let progress = sign * serializedProgress
        let velocityX = phase == phaseEnded ? sign * serializedVelocity : 0
        dock.setIntegerValueField(kCGSEventTypeField, value: kCGSEventDockControl)
        dock.setIntegerValueField(kCGEventGestureHIDType, value: kIOHIDEventTypeDockSwipe)
        dock.setIntegerValueField(kCGEventGesturePhase, value: phase)
        dock.setIntegerValueField(kCGEventGesturePhaseAlias, value: phase)
        dock.setIntegerValueField(kCGEventGestureSwipeMotion, value: kCGGestureMotionHorizontal)
        dock.setDoubleValueField(kCGEventGestureSwipeProgress, value: progress)
        dock.setDoubleValueField(kCGEventGestureSwipePositionX, value: serializedPositionX)
        dock.setDoubleValueField(kCGEventGestureZoomDeltaY, value: 3)
        dock.setDoubleValueField(kCGEventGestureTimestamp, value: Double(timestamp))
        dock.setDoubleValueField(kCGEventGestureSwipeVelocityX, value: velocityX)
        let payload = hidPayload(phase: phase, progress: progress, velocityX: velocityX, timestamp: timestamp)
        guard let data = dock.data as Data?, let extended = appendPayload(payload, to: data),
              let event = CGEvent(withDataAllocator: nil, data: extended as CFData) else { return false }
        gesture.setIntegerValueField(kCGSEventTypeField, value: kCGSEventGesture)
        event.post(tap: .cgSessionEventTap)
        gesture.post(tap: .cgSessionEventTap)
        return true
    }

    static func appendPayload(_ payload: Data, to event: Data) -> Data? {
        guard event.prefix(4).elementsEqual([0, 0, 0, 2]), let length = UInt16(exactly: payload.count) else { return nil }
        var result = event
        for value in [length, payloadFieldId] { result.append(contentsOf: [UInt8(value >> 8), UInt8(value & 0xFF)]) }
        result.append(payload)
        return result
    }

    static func hidPayload(phase: Int64, progress: Double, velocityX: Double, timestamp: UInt64) -> Data {
        let includesVelocity = phase == phaseEnded
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        append(timestamp)
        append(UInt64(0))
        append(UInt32(0))
        append(UInt32(0))
        append(UInt32(includesVelocity ? 2 : 1))
        append(UInt32(40))
        append(UInt32(23))
        append(UInt32(phase & 0xFF) << 24)
        append(UInt32(0))
        append(fixed1616(serializedPositionX))
        append(Int32(0))
        append(Int32(0))
        append(UInt32(0))
        append(UInt16(kCGGestureMotionHorizontal))
        append(UInt16(3))
        append(fixed1616(progress))
        guard includesVelocity else { return data }
        append(UInt32(28))
        append(UInt32(9))
        append(UInt32(0))
        append(UInt32(1))
        append(fixed1616(velocityX))
        append(Int32(0))
        append(Int32(0))
        return data
    }

    static func fixed1616(_ value: Double) -> Int32 {
        let fixed = Int32(value * 65536)
        guard fixed == 0, value != 0 else { return fixed }
        return value > 0 ? 1 : -1
    }

    static func fireLegacy(_ direction: InstantSpaceSwipeDirection, steps: Int) {
        guard steps > 0 else { return }
        let velocity = instantVelocity * Double(steps)
        for _ in 0..<steps {
            postPhase(phaseBegan, direction, velocity)
            postPhase(phaseChanged, direction, velocity)
            postPhase(phaseEnded, direction, velocity)
        }
    }

    private static func postPhase(_ phase: Int64, _ direction: InstantSpaceSwipeDirection, _ velocity: Double) {
        let isRight = direction == .right
        let progress: Float = isRight ? .leastNonzeroMagnitude : -.leastNonzeroMagnitude
        let flagBits = Int64(Int32(bitPattern: progress.bitPattern))
        let velocityX = isRight ? velocity : -velocity
        guard let gesture = CGEvent(source: nil), let dock = CGEvent(source: nil) else { return }
        gesture.setIntegerValueField(kCGSEventTypeField, value: kCGSEventGesture)
        dock.setIntegerValueField(kCGSEventTypeField, value: kCGSEventDockControl)
        dock.setIntegerValueField(kCGEventGestureHIDType, value: kIOHIDEventTypeDockSwipe)
        dock.setIntegerValueField(kCGEventGesturePhase, value: phase)
        dock.setIntegerValueField(kCGEventScrollGestureFlagBits, value: flagBits)
        dock.setIntegerValueField(kCGEventGestureSwipeMotion, value: kCGGestureMotionHorizontal)
        dock.setDoubleValueField(kCGEventGestureScrollY, value: 0)
        dock.setDoubleValueField(kCGEventGestureSwipeVelocityX, value: velocityX)
        dock.setDoubleValueField(kCGEventGestureSwipeVelocityY, value: 0)
        dock.setDoubleValueField(kCGEventGestureZoomDeltaX, value: Double(Float.leastNonzeroMagnitude))
        dock.post(tap: .cgSessionEventTap)
        gesture.post(tap: .cgSessionEventTap)
    }
}
