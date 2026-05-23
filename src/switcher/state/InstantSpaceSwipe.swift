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

    private static let kCGSEventGesture: Int64 = 29
    private static let kCGSEventDockControl: Int64 = 30
    private static let kIOHIDEventTypeDockSwipe: Int64 = 23
    private static let kCGGestureMotionHorizontal: Int64 = 1

    private static let phaseBegan: Int64 = 1
    private static let phaseChanged: Int64 = 2
    private static let phaseEnded: Int64 = 4

    private static let instantVelocity: Double = 999_999.0

    static func fire(_ direction: InstantSpaceSwipeDirection, steps: Int) {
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
