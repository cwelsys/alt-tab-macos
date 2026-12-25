# Instant Space switching

Focusing a window on another Space first posts a synthetic Dock swipe, so macOS lands on that Space without its slide animation. The "Instant Space Switching" preference turns this off.

macOS 27 ignores the swipe format earlier versions accept. There, each Dock event carries a serialized HID payload and is followed by a companion gesture event. The format is ported from [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher) (MIT License, Copyright (c) 2026 jurplel). Earlier versions keep the previous format.

Swiping past the last Space can leave the Dock showing a black screen on macOS 27. A swipe is therefore skipped, leaving the normal animation, while the previous one has not registered yet, for at most one second.

- **testPayloadLayoutBeforeTheSwipeEnds** — header, phase, position, motion and progress sit at the expected offsets.
- **testOnlyTheEndOfTheSwipeCarriesVelocity** — the ended phase adds a second, velocity event.
- **testPayloadIsAppendedBehindABigEndianLengthAndField** — the payload follows the event's own bytes, tagged with its length and field.
- **testUnknownEventFormatIsRefused** — another serialization version posts nothing.
- **testTinyValuesKeepTheirDirection** — a value too small for the fixed-point format still keeps its sign.
- **testDirectionFollowsTheNaturalScrollingSetting** — the sign flips with natural scrolling.
- **testAnotherSwipeWaitsUntilTheLastOneRegisters** — a pending swipe blocks the next until it lands or times out.
