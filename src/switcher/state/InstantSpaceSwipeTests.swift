import XCTest

final class InstantSpaceSwipeTests: XCTestCase {
    func testPayloadLayoutBeforeTheSwipeEnds() {
        let payload = InstantSpaceSwipe.hidPayload(phase: InstantSpaceSwipe.phaseBegan, progress: 0.000016,
            velocityX: 0, timestamp: 0x0102_0304_0506_0708)
        XCTAssertEqual(payload.count, 68)
        XCTAssertEqual(Array(payload.prefix(8)), [8, 7, 6, 5, 4, 3, 2, 1])
        XCTAssertEqual(uint32(payload, 24), 1)
        XCTAssertEqual(uint32(payload, 28), 40)
        XCTAssertEqual(uint32(payload, 32), 23)
        XCTAssertEqual(uint32(payload, 36), 1 << 24)
        XCTAssertEqual(uint32(payload, 44), 6553)
        XCTAssertEqual(uint32(payload, 60), 3 << 16 | 1)
        XCTAssertEqual(uint32(payload, 64), 1)
    }

    func testOnlyTheEndOfTheSwipeCarriesVelocity() {
        let changed = InstantSpaceSwipe.hidPayload(phase: InstantSpaceSwipe.phaseChanged, progress: -0.000016, velocityX: 0, timestamp: 1)
        let ended = InstantSpaceSwipe.hidPayload(phase: InstantSpaceSwipe.phaseEnded, progress: -0.000016, velocityX: -9_999, timestamp: 1)
        XCTAssertEqual(changed.count, 68)
        XCTAssertEqual(ended.count, 96)
        XCTAssertEqual(uint32(ended, 24), 2)
        XCTAssertEqual(uint32(ended, 68), 28)
        XCTAssertEqual(uint32(ended, 72), 9)
        XCTAssertEqual(uint32(ended, 80), 1)
        XCTAssertEqual(Int32(bitPattern: uint32(ended, 84)), -9_999 * 65_536)
    }

    func testPayloadIsAppendedBehindABigEndianLengthAndField() {
        let event = Data([0, 0, 0, 2, 9])
        let result = InstantSpaceSwipe.appendPayload(Data(repeating: 7, count: 68), to: event)
        XCTAssertEqual(result.map { Array($0.prefix(9)) }, [0, 0, 0, 2, 9, 0, 68, 0x10, 0x6D])
        XCTAssertEqual(result?.count, 77)
    }

    func testUnknownEventFormatIsRefused() {
        XCTAssertNil(InstantSpaceSwipe.appendPayload(Data([1]), to: Data([0, 0, 0, 3])))
        XCTAssertNil(InstantSpaceSwipe.appendPayload(Data([1]), to: Data([0, 0])))
    }

    func testTinyValuesKeepTheirDirection() {
        XCTAssertEqual(InstantSpaceSwipe.fixed1616(0), 0)
        XCTAssertEqual(InstantSpaceSwipe.fixed1616(1), 65_536)
        XCTAssertEqual(InstantSpaceSwipe.fixed1616(0.000001), 1)
        XCTAssertEqual(InstantSpaceSwipe.fixed1616(-0.000001), -1)
    }

    func testDirectionFollowsTheNaturalScrollingSetting() {
        XCTAssertEqual(InstantSpaceSwipe.serializedSign(.right, naturalScrolling: true), -1)
        XCTAssertEqual(InstantSpaceSwipe.serializedSign(.left, naturalScrolling: true), 1)
        XCTAssertEqual(InstantSpaceSwipe.serializedSign(.right, naturalScrolling: false), 1)
        XCTAssertEqual(InstantSpaceSwipe.serializedSign(.left, naturalScrolling: false), -1)
    }

    func testAnotherSwipeWaitsUntilTheLastOneRegisters() {
        XCTAssertTrue(InstantSpaceSwipe.isSettling(target: 2, current: 1, elapsed: 0.1))
        XCTAssertFalse(InstantSpaceSwipe.isSettling(target: 2, current: 2, elapsed: 0.1))
        XCTAssertFalse(InstantSpaceSwipe.isSettling(target: 2, current: 1, elapsed: 1))
    }

    private func uint32(_ data: Data, _ offset: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(data[offset + $1]) << (8 * $1) }
    }
}
