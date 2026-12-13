# Text processing benchmarks

Run from the repository root on an idle Mac. Compare the same inputs on the same
machine, then reverse the order. Each run discards one warm-up batch and reports
the median of seven. Check the output totals and run the unit suites before
accepting a speedup.

```sh
bench=$(mktemp -d)
swiftc -O -package-name AndroMac macos/Sources/AndroMacKit/{TextLimit,SMS,VerificationCode,WebLink}.swift macos/scripts/measure-text.swift -o "$bench/measure"
"$bench/measure"
```

## 2026-12-13

Local results against d153338. The table uses the smaller speedup of two runs
for each workload. Baseline times varied considerably with system load.
The baseline used the original character prefix in place of the new helper.

| Operation | Before | After | Change |
| --- | ---: | ---: | --- |
| Limit and encode a large clipboard JSON message | 179.34 µs | 86.92 µs | Skip the character walk when the bytes fit |
| Decode JSON and parse 200 long SMS messages | 13.98 ms | 0.79 ms | Apply the same bound to each body |
| Find a code in mixed notifications | 5.80 µs | 3.73 µs | Skip pattern matching without ASCII digits |
| Find a web link in mixed notifications | 62.67 µs | 5.60 µs | Reuse the detector |

The over-limit clipboard case still needs the character walk. Its time stayed
within measurement noise. A separate history benchmark with 200 entries and
20 alternating apps took 4.48 µs before and 0.21 µs after stopping at six
distinct names. With five apps the full scan remained necessary.

On the API 37 emulator, a release DEX benchmark alternated the previous
code-point algorithm and Sms.clip, checking equal output. Taking a 160-code-point
snippet from 2,048 repeated İ characters was 7.8–9.3× faster. The 32,000-character
stress case was 139–197× faster. Short emoji-only inputs showed no clear change.

These timings exclude transport, drawing and phone storage. A separate SwiftUI
trace showed a 484 ms stall while the demo opened the panel and main window
together. Recheck normal window opening separately before changing the UI.
