# Third-party notes

Burnrate is MIT. No third-party code is copied into it; the parts below were written from scratch
after studying how these MIT-licensed projects read the same macOS data, and are credited here.

| Project | What Burnrate learned from it | Where |
|---|---|---|
| [macmon](https://github.com/vladkens/macmon) (MIT) | Reading CPU, GPU, ANE and DRAM power from IOReport's "Energy Model" counters without root | `app/Packages/MacMonitor/Sources/MacMonitor/PowerReader.swift` |
| [Stats](https://github.com/exelban/stats) (MIT) | Reading NVMe SMART health through Apple's `NVMeSMARTLib` plug-in | `app/Packages/MacMonitor/Sources/MacMonitor/SmartReader.swift` |

The Mac monitor's logic was first written in Rust for QuotaDeck (by the same author) and rewritten in
Swift for Burnrate 0.6.0; QuotaDeck's tests were rewritten alongside it.
