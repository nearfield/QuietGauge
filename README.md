# QuietGauge

A small macOS menu bar monitor for CPU, GPU and memory usage, built with SwiftUI and AppKit.

<p align="center">
  <img src="docs/quietgauge-hero.png" width="436" height="300" alt="QuietGauge menu bar and open panel on macOS Tahoe, split diagonally between light and dark backgrounds">
</p>

The three bars show CPU, GPU and memory usage from left to right. Hover for percentages or click to see memory pressure, open Activity Monitor, or change **Open at Login** under **More**.

## Build and run

Use macOS 26 or later on Apple silicon with Xcode Command Line Tools and a macOS 26 SDK.

```sh
git clone https://github.com/nearfield/QuietGauge.git
cd QuietGauge
./build.sh
open build/QuietGauge.app
```

For regular use, quit the app and move it to Applications before enabling **Open at Login**. The build script signs the app locally with an ad hoc signature.

## How it works

- Samples every three seconds while the display is awake. The glass background is separate from the live readings.
- Computes CPU usage from changes in host CPU ticks. Reads GPU utilization from the I/O Registry when the driver reports it.
- Estimates memory use from internal, wired and compressed memory, excluding purgeable pages. Memory pressure is a separate system reading.
- Missing values appear as a dash or **Unavailable**. GPU and pressure reporting can vary by hardware and macOS version.
- Runs locally without a network connection or third-party packages.

To print a single sample in Terminal, run `build/QuietGauge.app/Contents/MacOS/QuietGauge --check`.
