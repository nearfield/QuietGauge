# QuietGauge

QuietGauge puts three live gauges in the macOS menu bar. From left to right, they show CPU, GPU and memory usage.

<p align="center">
  <img src="docs/quietgauge-hero.png" width="436" height="300" alt="QuietGauge 1.0.4 on macOS Tahoe showing the three menu bar gauges, memory pressure and footer controls">
</p>

Hover over the menu bar icon for percentages. Click it to see the readings, used and total memory, and the current memory pressure.

[Download QuietGauge 1.0.5](https://github.com/nearfield/QuietGauge/releases/download/v1.0.5/QuietGauge-1.0.5-arm64.zip) for Apple silicon running macOS 26 or later. [Release notes and checksum](https://github.com/nearfield/QuietGauge/releases/tag/v1.0.5)

The app is ad hoc signed and has not been notarized by Apple. If macOS blocks the download, you can [build from source](#build-and-run).

## Panel controls

- **QuietGauge** switches between the live gauges and app information. **More Info…** opens this repository.
- **Activity Monitor** opens the macOS app so you can check which processes are using resources.
- **More (…)** contains **Open at Login** and **Quit QuietGauge**. Hover over either round button to see its tooltip.

The panel stays open when you use its controls, even when another app takes focus. Click outside the panel, click the menu bar icon again, or press Escape while the panel has focus to dismiss it.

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
- Computes CPU usage from changes in host CPU ticks. Reads GPU utilization from the I/O Registry. If the driver omits the overall figure, uses the higher of renderer and tiler utilization.
- Estimates memory use from internal, wired and compressed memory, excluding purgeable pages. Memory pressure is a separate system reading.
- Missing values appear as a dash or **Unavailable**. GPU and pressure reporting can vary by hardware and macOS version.
- Uses SwiftUI and AppKit for the interface. Monitoring runs locally without a network connection or third-party packages.

To print a single sample in Terminal, run `build/QuietGauge.app/Contents/MacOS/QuietGauge --check`.

Run `./test.sh` to test the calculations behind the readings.

## License

[MIT](LICENSE)
