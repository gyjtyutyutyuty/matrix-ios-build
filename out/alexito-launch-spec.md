# AlexitoLaunchScreen — the real boot animation

Rendered from the decompiled SwiftUI code in `Payload/Spotify.app/Spotify`.
The bundle contains no video, GIF, Lottie or HEIC sequence: the launch screen is
pure SwiftUI, so this is a frame-accurate reconstruction of what the code draws.

## Evidence

| item | address | finding |
|---|---|---|
| `AlexitoLaunchScreen.body` | `0x10000f110` | `ZStack { Color.black.ignoresSafeArea(); padding(.horizontal, 32, VStack(spacing: 30) { Spacer(); Text; progress }) }` |
| background | `0x10000f1d0` | `Color.black` |
| VStack | `0x10000f1e8` | alignment `.center`, spacing `30.0` (`0x403e000000000000`) |
| padding | `0x10000f21c` | `.horizontal, 32.0` (`0x4040000000000000`) |
| logo text | `0x10000f41c` | `Text("\uF8FF")` — U+F8FF is the Apple logo glyph; UTF-8 `EF A3 BF` |
| logo font | `0x10000f494` | `.system(size: 104, weight: .regular)` (`0x405a000000000000` = 104.0) |
| logo color | `0x10000f508` | `.foregroundStyle(Color.white)` |
| logo a11y | `0x10000f520` | `.accessibilityLabel("Apple")` |
| track | `0x10000fa18` | `Capsule().fill(Color.white.opacity(0.2))` |
| fill | `0x10000fa68` | `Capsule().fill(Color.white)` |
| fill width | `0x10000fac8`–`0x10000fad0` | `GeometryProxy.size.width * progress` |
| bar frame | `0x10000f624` | `.frame(width: 144, height: 3, alignment: .center)` |
| bar padding | `0x10000f660` | `.padding(.bottom, 48)` (`0x4048000000000000` = 48.0) |
| animation | `0x10000fcd4`–`0x10000fd20` | `reduceMotion ? nil : Animation.linear(duration: 3.0)` then `withAnimation { progress = 1.0 }` |
| hold | `0x10000fe70` | `Task.sleep(nanoseconds: 0xB2D05E00)` = 3.000 s |

## Timing

```
t = 0.000 s   black screen, progress bar at 0
t = 0.000 s   withAnimation(.linear(duration: 3.0)) { progress = 1.0 }
t = 0..3.0 s  bar fill width grows linearly to 144 pt
t = 3.000 s   Task.sleep returns, launch view swaps to ContentView
```

Reduce Motion is honored exactly as the binary does: the animation becomes
`nil`, so the bar is simply full at the first frame.

## Files

```
out/alexito-launch.mp4          1170x2532, H.264, 30 fps, 3.27 s
out/alexito-launch.gif          390x844, 15 fps, 3.27 s, looping
out/alexito-launch-still.png    1170x2532, frame at t = 1.5 s
```

The last 0.25 s is the view transition (fade to black); the 3.0 s progress fill
is exact.
