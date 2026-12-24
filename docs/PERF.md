# Text processing benchmarks

Run from the repository root on an idle Mac. Compare the same inputs on the same
machine, then reverse the order. Each run discards one warm-up batch and reports
the median of seven. Check the output totals and run the unit suites before
accepting a speedup.

```sh
bench=$(mktemp -d)
swiftc -O -package-name AndroMac macos/Sources/AndroMacKit/{TextLimit,ClipboardMessage,SMS,VerificationCode,WebLink}.swift macos/scripts/measure-text.swift -o "$bench/measure"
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

## Notification panel

Compared with ba2ed88 in a temporary release demo bundle. Set
`ANDROMAC_DEMO=1`, `ANDROMAC_DEMO_MANY=1` and `ANDROMAC_DEMO_LONG=1`.
Count calls to NotificationRow.code, NotificationHistory.link and foldedWraps
from launch through 5.7 seconds, then reverse build order. Time only the first
two functions. Link totals include the history window opened by the demo.

| ANDROMAC_DEMO_PANEL | Code lookups | Link lookups | Wrap checks | Combined lookup time |
| --- | --- | --- | --- | --- |
| animate | 64 → 9 | 58 → 26 | 38 → 8 | 4.93–5.18 → 2.87–3.01 ms |
| stack | 122–140 → 17 | 90–99 → 31 | 88–100 → 17 | 5.91–7.20 → 3.62–3.75 ms |

Sharing measurements within each render kept final panel sizes at 330 × 995
and 330 × 1015 points respectively. An independent comparison against the
previous formulas matched 896 inputs covering open and folded cards, pictures,
buttons, links, codes and stack depths. This experiment did not measure total
window launch latency.

## Android to Mac file transfer

Compared with 0e98a3b using an API 37 emulator and a Mac connected via ADB
reverse over loopback. The Android sender used release Kotlin classes compiled
to DEX, the actual Link queue and Session, and the Mac used Session.accept.
A temporary harness read a seeded 12,058,731-byte file (Java Random seed 12),
sent 23 full chunks and a 107-byte tail with eight in flight, wrote the
destination and verified each sequence number and the SHA-256 digest.
Each run discarded a warm-up transfer and timed seven more from first read
through digest confirmation. Pairing and the consent UI were outside the timer.

| Build order | Previous median | New median | Speedup |
| --- | ---: | ---: | ---: |
| Previous, new | 292.65 ms | 107.54 ms | 2.72× |
| New, previous | 290.94 ms | 104.38 ms | 2.79× |

In isolation, Base64 plus JSON framing fell from 4.67 to 0.41 ms per full
chunk. Android's JSON writer escaped slashes. For 512 KiB of 0xFF, the sealed
payload used to reach 1,398,194 bytes, above the 1 MiB frame limit. Encoding
standard Base64 into the frame brought it to 699,144 bytes. FileChunkTest
covers that case, buffer reuse and padding. Physical Wi-Fi and phone storage
can limit throughput independently.

## Mac to Android file transfer

Compared with 9a493e0 on the same API 37 loopback setup. A 12,058,731-byte
file crossed the encrypted Swift and Android sessions in 24 chunks, with
eight in flight. The receiver checked sequence and length, wrote the file and
verified SHA-256. File hashes and encoded message lengths matched across builds.

| Build order | Previous encoding | New encoding | Previous total | New total |
| --- | ---: | ---: | ---: | ---: |
| Previous, new | 18.48 ms | 4.51 ms | 102.63 ms | 95.30 ms |
| New, previous | 17.34 ms | 4.49 ms | 92.42 ms | 93.82 ms |

Each value is the median of seven transfers after warm-up. Encoding improved
in both orders. Total time was within run-to-run variation. Keep the typed
encoder for the reduction in CPU work and removal of Base64 preparation from
the main actor. A hand-assembled JSON body took 167 µs per full chunk compared
with 183 µs for the typed encoder in isolation. The small difference did not
justify maintaining a second JSON serializer.

## Large frames on the Android receiver

Compared with a4c47ee on API 37 using the Mac-to-Android transfer above.
Four paired runs alternated build order, discarding the first of eight
transfers in each process. All 64 transfers passed the sequence and SHA-256
checks. Across 28 timed transfers per build the median fell from 96.71 to
88.60 ms. Median absolute deviations were 2.81 and 3.47 ms. Three pairs
improved and one was within noise.

The fast path applies only to authenticated frames of at least 512 KiB
whose bytes are all ASCII. For 699,052 ASCII bytes, checking the bytes and
using the single-byte decoder took 0.84 ms versus 1.44 ms for UTF-8. A
US-ASCII decoder followed by a replacement-character search took 1.24 ms
and was discarded. A non-ASCII suffix forced the checked path back to
UTF-8 and cost 1.46 ms versus 1.23 ms. Smaller messages always use UTF-8.

## Mac notification history

Compared with acd7539 in a release harness using the production history class,
a temporary storage directory, a synthetic key and 200 entries split across
two peers. Each number is the median of eight runs in alternating build order.
Each run took the median of nine samples after warm-up. The timer excluded
the deferred write. Changes count Combine notifications, not rendered frames.

| Operation | Before | After | Changes |
| --- | ---: | ---: | ---: |
| Clear one card | 21.00 µs | 20.69 µs | 2 → 2 |
| Clear a stack of 10 | 193.25 µs | 21.35 µs | 20 → 2 |
| Clear a stack of 50 | 885.02 µs | 22.46 µs | 100 → 2 |
| Mark 200 active and 200 absent IDs again | 200.17 µs | 73.19 µs | 400 → 0 |
| Add 50 new entries | 1,581.31 µs | 796.50 µs | 250 → 150 |
| Replace 50 existing entries | 1,356.75 µs | 562.87 µs | 200 → 50 |
| Silently refresh 50 entries | 319.08 µs | 334.79 µs | 100 → 50 |

Silent refresh timings overlapped and the median rose slightly. Replacing
the save task with a moving deadline did not help (362 µs per 50 updates),
so the original one-second debounce remains. Separate checks covered legacy
IDs, disconnects, image removal, encrypted reload, flush and clear.

## Mac list search and clipboard previews

Compared with dea9db7. Temporary SwiftUI demo builds counted filter evaluations
with the same nonempty search. Independent optimized loops timed the matching
number of passes over fixed synthetic data, excluding layout and drawing.

| Workload | Filter evaluations per body | Previous filtering | New filtering |
| --- | ---: | ---: | ---: |
| 50 long Turkish clipboard entries | 3 → 1 | 195.06 ms | 65.61 ms |
| 200 notifications with 5,200-character bodies | 3 → 1 | 26.64 ms | 8.83 ms |
| 2,000 application names and packages | 5 → 1 | 8.67 ms | 1.75 ms |

Only the current render shares the result. Changing the query, the selected
phone or the history still recomputes the filter. The menu shortcut looks up
the latest clipboard when pressed.

For previews, a scalar loop regressed on 65,536 identical ASCII characters
(283 → 1,398 µs). A separate ASCII implementation did not help Turkish text.
Precompiled patterns that skip ordinary single spaces retained the original
UTF-8 output across 18,522 whitespace, rule, emoji and combining-mark cases.
The release preview code took 0.91 ms versus 2.42 ms for long Turkish prose,
4.01 versus 5.70 ms for repeated separators, and 300 versus 287 µs for a
single 65,536-character ASCII word. The panel built its clipboard list twice
instead of eight times during the demo and stayed at 330 × 953 points.

## Android SMS sizing and encrypted requests

Compared with 8ad923e on a read-only API 37 emulator. Counting the escaped
UTF-8 bytes avoids making a quoted JSON string and a byte array for each
body before the actual write. Keep the platform encoder for ambiguous escapes
and malformed surrogate pairs. A six-byte upper bound with deferred exact
sizing helped short texts but slowed long ones, so we dropped that version.

Release Kotlin classes compiled with D8, two runs in opposite order. Each
collector median uses seven batches after five warm-ups, 25 collections per
batch. Each collection offers 200 synthetic messages. The second measurement
times a Mac request through both encrypted Sessions over adb reverse and
ends after Swift SMS.messages parses the response. Each median uses 25
requests after five warm-ups. Every response matched all 200 IDs, order
and bodies. The test excludes provider queries, real Wi-Fi and UI rendering.

| Body | Collector speedup | Request ms, old then new | Request ms, reverse run (old → new) |
| --- | ---: | ---: | ---: |
| Short Turkish delivery notice | 3.74–5.74× | 1.404 → 1.302 | 1.401 → 1.396 |
| 160 ASCII letters plus row ID | 5.15–6.70× | 1.593 → 1.410 | 1.500 → 1.344 |
| 2,048 ASCII characters after clipping | 2.42–2.74× | 8.072 → 6.547 | 8.136 → 6.238 |

Android and JVM checks compared every individual UTF-16 unit with the
platform JSON encoder. The frame budget test also covers mixtures of short
texts, emoji, controls and escapes. The 900 KiB limit stays unchanged.

## macOS panel text layout

Compared with fae94a0. Limit AppKit's layout area to twice the visible
height, leaving room for complete lines beyond the cutoff. The full text
still goes to the selectable scroll view. The open clipboard row and its
parent share a measurement. Edge whitespace can change the outer height,
so the inner view keeps the original separate measurement when needed.

In separate optimized demo apps, substitute 1,550 copies of
`Kargom yarın geliyor, bugün beklemeyin. ` for the last clipboard.
Set ANDROMAC_DEMO, ANDROMAC_DEMO_LONG and ANDROMAC_DEMO_MANY to 1 and
ANDROMAC_DEMO_PANEL to open. Four launches per version, ABBA twice.

| Median | Before | After |
| --- | ---: | ---: |
| Hosting controller creation through ordering the window front | 145.69 ms | 124.63 ms |
| Cumulative clipboard height work from setup through 1.3 s after ordering front | 37.43 ms | 6.15 ms |

These timers overlap and end at different points. Neither measures first
paint. All eight open panels measured 330 × 1,209 points. The folded
controls measured 330 × 969 points with zero clipboard height calls.
A separate AppKit comparison of 22 strings at 40 lengths and seven
font/width combinations matched all 6,160 height and wrap decisions,
including Arabic, combining marks, emoji and explicit line breaks.

## Editing a clipboard search

Compared with d4172ad in isolated release demos, in both orders. Each
of 50 entries was a row number followed by 2,900 repeats of
`Örnek  satır =======\n` with a real newline. The list filter ran on
the main actor with s, sa, sat, satı, satır, satırx, satır, sa, ö, zebra.
Each sequence started with an empty search. Medians of five after one
warm-up, excluding list layout, rendering and keyboard events.

| Filter time | Before, two runs | After, two runs |
| --- | ---: | ---: |
| Ten queries together | 606.88 / 610.79 ms | 155.75 / 156.24 ms |
| First query | 50.27 / 50.68 ms | 50.25 / 49.77 ms |
| Fifth query, early match | 50.09 / 50.33 ms | 0.021 / 0.021 ms |
| Final query, no match | 95.77 / 96.31 ms | 45.03 / 44.55 ms |

The tradeoff is one extra lowercase string per entry during a search.
A separate check inspected the cache after 100 inserts, eviction, removal,
an empty search, endSearch and Clear. Encoded entries still contained only
id, text, date and direction. The demo compared ordered results with the
old filter after moving a duplicate and changing the history, including
Turkish casing, Greek sigma, composed accents and emoji.

## Saving encrypted histories on macOS

Compared with d169cc9. Optimized builds used the app history classes with
temporary file URLs and a synthetic identity. Each process alternated
between a full history and one fewer entry. The table gives the median
of four process medians per version (ABBA twice, nine timed iterations
per process after one warm-up). Times in ms, excluding the unchanged
one-second coalescing delay.

| Workload | Main actor during ordinary save | Through completed write | Quit flush |
| --- | ---: | ---: | ---: |
| 50 short clips | 0.962 → 0.011 | 0.962 → 0.973 | 0.948 → 0.936 |
| 50 clips of about 64,400 bytes | 5.176 → 0.021 | 5.176 → 5.220 | 5.396 → 5.646 |
| 200 notifications of 5,060 bytes | 2.453 → 0.017 | 2.453 → 2.530 | 2.572 → 2.610 |

The main actor can return after submitting a snapshot. The queue retains
that snapshot through the write. Total write times were slightly higher.
Quit waits for the last write, and Clear waits before deleting so an
earlier save cannot recreate the file. Each timed save was decrypted and
compared with its input. The harness also reloaded a newer snapshot after
an immediate flush, cleared while a save was pending, and verified 0700
directories. These measurements cover local persistence, not app launch
or device sync.

## Mac notification routing

Compared with ec9fca2, optimized builds in both orders. Each batch called
NotificationMirror.show for 100 IDs with a long single-line Turkish body,
a URL, a verification code and a reply action. Median of seven batches after
one warm-up. The isolated harness used the real history and request-building
code with a synthetic settings source, icon provider and request sink.
Times in ms exclude the network, persistence, system delivery and drawing.

| Route | Before, two runs | After, two runs |
| --- | ---: | ---: |
| History only | 179.73 / 173.56 | 1.96 / 2.22 |
| Both switches off | 174.91 / 171.55 | 0.31 / 0.35 |
| Notification Center only | 178.50 / 172.07 | 170.11 / 169.03 |
| Both switches on | 179.13 / 173.67 | 172.46 / 169.46 |
| Unchanged silent replay | 2.73 / 2.74 | 0.42 / 0.43 |

Quiet delivery still creates a list request when the app's banner switch
is on. The harness checked 32 combinations of switches, silence, quiet
delivery and redaction, plus 8,000 whitespace and Unicode comparisons.
For 12 image-bearing requests the number of extra icon lookups for
attachments fell from 12 to zero. All 36 attachment cases per run retained
one attachment and left no temporary files. The attachment check needed
a run outside the sandbox, including for the baseline.

## First valid code and web link

Compared with 0ec4142 using the measure-text command above, twice in
opposite orders. Both detectors now stop after the first accepted result.
The same context, false-positive, web scheme and truncation checks apply.

| Detector workload | Before, µs | After, µs |
| --- | ---: | ---: |
| Early verification code in a long notification | 1,470–1,488 | 75–76 |
| Single web link at the end | 204–207 | 199–203 |
| First web link in a synthetic clipboard of 2,900 links | 19,837–20,027 | 8.30–8.59 |

Mixed short inputs stayed around 3.6 µs for codes and 5.3–5.5 µs for
links. An independent comparison matched both results on 17,841 inputs,
including dates, phone numbers, mixed scripts and cut links.

The notification routing harness above took 169.79–170.93 ms before and
30.70 ms after for 100 notifications with both switches on. With only
Notification Center enabled it took 164.60–166.26 ms before and
29.10–29.25 ms after. These messages have an early valid code. This
measures request preparation, excluding OS delivery and rendering.

## Notification action parsing

Compared with 1f1023a using optimized Swift builds in ABBA order twice.
The benchmark decoded the actions array with JSONSerialization and parsed
the buttons. Median of four process medians, seven samples after warm-up.
The first three titles were Yanıtla, Arşivle and Okundu, followed by
92-character titles. Times include array decoding, excluding the rest
of the notification, transport and presentation.

| Input actions | Before | After |
| --- | ---: | ---: |
| 3 | 3.74 µs | 3.05 µs |
| 6 | 7.76 µs | 4.85 µs |
| 2,000 (synthetic stress) | 2.46 ms | 1.13 ms |

The entire array must still cast to dictionaries. Only title processing
stops at the third usable action. A differential check matched 30,000
native, JSON-decoded and malformed arrays including original Android
indexes, UTF-8 title bytes and reply flags.

## Android media updates

Compared with 0c92ccf on the API 37 emulator using release Kotlin classes
compiled with D8. The harness used the previous Protocol.media builder
and reproduced the bridge's track and JSON comparison, then used
Media.updateAfter on the same inputs. Each batch supplied 100 states,
two synthetic button icons and a 36,000-character synthetic Base64 cover
with frequent slashes. Median of three process medians per version,
seven timed batches after two warm-ups per process.

| Input | Prepare and compare, ms | Including final UTF-8 JSON, ms | Messages |
| --- | ---: | ---: | ---: |
| Identical state | 3.12 → 0.054 | 3.56 → 0.60 | 2 → 1 |
| Playback and button changes | 2.70 → 0.115 | 5.80 → 3.69 | 100 → 100 |
| Distinct tracks | 38.48 → 0.072 | 87.90 → 45.93 | 100 → 100 |

The old comparison counted removal of the once-per-track cover as a
change. The new one compares the underlying state before adding the cover.
The 12-step mixed sequence produced the same frame hashes and skipped
the same unchanged updates. No player callbacks, image compression,
encryption, network or Mac rendering are included in these times.

## Mac media button icons

Compared with e8922e1 using 100 JSON updates per batch, two 48 × 48 PNG
icons each. The harness checked that the 200 generated PNGs were distinct
and compared every result with independent sanitization. Each batch
started with empty slots. Median of four process medians in ABBA order
twice, seven batches after one warm-up per process.

| Changes per update | Before | After |
| --- | ---: | ---: |
| Same icons, playback toggles | 27.38 ms | 1.13 ms |
| One icon changes | 27.44 ms | 14.58 ms |
| Both icons change | 29.42 ms | 29.83 ms |

These times cover JSON decoding, icon processing and the output comparison.
They exclude network, cover art and UI work. Fingerprinting adds work when
both icons change. A session holds at most two sanitized results of up to
96 KiB each and their SHA-256 fingerprints. Inactive playback resets both
slots. The cache lives in the connection's read loop and cannot cross a
reconnect or supply an icon to another phone.

## Mac receiver responsiveness

Compared with 422c764. The optimized receiver harness extracted the app's
incoming chunk method and state, used a temporary file and substituted
a yielding acknowledgement sink. It scheduled one main queue callback
immediately before each chunk and measured the wait for it to start.
Each file contained 23 full chunks and a 107-byte tail. Medians across
four processes per version in ABBA order twice, each with seven timed
files after a warm-up.

| Local receiver metric | Before | After |
| --- | ---: | ---: |
| Median main queue callback delay | 326.38 µs | 5.48 µs |
| Decode, hash, write and mock acknowledgements per file | 8.28 ms | 8.48 ms |

The extra actor hop cost about 0.2 ms per file. The callback timing measures
how soon unrelated main queue work can start, excluding subsequent disk
I/O. Neither metric includes network or real UI drawing. File bytes, SHA-256
and all 24 acknowledgement indexes matched. Replacing a transfer with a
same-ID transfer during valid or malformed decoding produced no stale
write, cancellation or acknowledgement.

## Link counters in Mac settings

Compared with 8931420 using 8,192 file chunks of 699,144 wire bytes
and 8,192 acknowledgements of 86 bytes. Optimized builds in ABBA order
twice, four process medians per version with seven samples after warm-up.
With a Combine subscriber, counter updates took 15.61 → 6.21 ms and
emitted 40,960 → 16,384 change notifications. SwiftUI can merge events,
so these are publisher counts, not drawing passes. Without a subscriber
the same updates took 15.62 → 6.40 ms.

A separate 1,000-pair batch including main-actor hops took 14.24 → 13.58 ms.
Neither workload transfers a file. An isolated SwiftUI metrics section
observed correct message, byte, type and reconnect counters after a receive,
send, 500 pairs, session changes and reset.

## Paired device lookup on macOS

Compared with 0d8a275. The device array was already in memory. Looking up
a device still formatted a SHA-256 digest for every key visited. The ID
is now derived once per initialization or decode. The full public key
remains the trust anchor and the ID is excluded from the saved fields.

An optimized harness exercised Store's locked lookup with synthetic keys,
cycling through 1,000 IDs in the same list. Four process medians per
version in ABBA order twice, seven samples per process after warm-up.

| Paired phones | Before | After |
| --- | ---: | ---: |
| 1 | 15.57 ms | 0.033 ms |
| 2 | 22.65 ms | 0.047 ms |
| 8 | 67.99 ms | 0.116 ms |

These figures exclude the one-time hash on load, disk access, network
and UI. Sorted-key JSON output matched byte for byte. A separate test
interleaved a last-seen update with Forget All. The old code restored
one phone after clearing. Sharing the mutation lock left the list empty,
including after a later update for that ID.

## Focused device updates and demo launch

Compared with 2df600b. Passing three published properties as inout
caused writeback even for equal values. The isolated release demo
alternated old and new refocus logic in ABBA order, with the long and
many notification fixtures. Twenty identical battery snapshots spaced
45 ms apart produced 20 → 0 MenuPanel body evaluations in both pairs.
One actual clipboard change then produced exactly one evaluation in each
run. These counts measure SwiftUI body execution, excluding compositor work.

With a Combine observer, 1,000 equal updates took 2.84 → 1.90 ms and
produced 3,000 → 0 change notifications. Alternating clipboard changes on
the other phone took 3.24 → 2.55 ms and produced 4,000 → 1,000 events.
Switching focus after removal preserved the surviving phone's data.
Removing the last phone cleared its data and retained the listener state.

Separately, the cumulative d153338 vs 2df600b launch comparison opened
both demo windows in fresh homes with the same assets. Six timed launches
per version followed a warm-up. Panel ordering took 76.4 → 74.7 ms.
Both versions produced two panel heights at the first display check
(969 and 1,001 points), with different proportions per version. The
combined window timing is inconclusive. This harness does not establish
normal launch speed, first visible pixels or an overall app speedup.

## Android home screen state

Compared with 73d73d0 in an isolated debug package on a read-only API 37
emulator. The activity exercised both render functions with synthetic
pairings, actual system permission queries and network interface reads.
All ten combinations of the five link states and paired/unpaired status
produced equal MainUiState values and the same dialog type. No actual
pairing or network service ran.

| State preparation per call | Before | After |
| --- | ---: | ---: |
| Paired, offline | 0.294 ms | 0.115 ms |
| Unpaired, searching | 0.641 ms | 0.320 ms |
| Paired, connected | 0.314 ms | 0.105 ms |

After six warm-up activity launches, each scenario ran in four launches
with ABBA order inside each. Each phase took the median of seven batches
of ten calls after one warm-up batch. Results are medians across phases.
This measures main-thread model preparation, excluding Compose drawing,
startup and physical device performance. Home checks only required
permissions. The permissions screen still checks the full list.

## Android saved Mac screen

Compared with 4b6e3f8. The link listener synchronously supplies the initial
state. The connection screen now uses that event for its first model and
reads one saved list for both the active row and the remaining rows.
There is no cache across refreshes.

On API 37 a separate debug package logged 36 uniquely tagged activity
launches in new, old, old, new order. Each process started with two
synthetic Macs and then ran 0, 1, 3, 8, 8, 3, 1, 0. Initial model builds
fell from three to one, list reads from six to one with a pairing and
three to one without. Switching to the first Mac and forgetting it kept
the other rows. A separate three-Mac Compose comparison matched all 16
text or clickable nodes, their bounds and clickability.

Timing varied under emulator load. Median single model refreshes for
1, 3 and 8 Macs respectively took 0.294 → 0.133 ms, 0.471 → 0.430 ms
and 1.047 → 1.201 ms. The initial three-Mac preparation also varied
(1.835 → 2.850 ms). These samples establish fewer calls, not a reliable
overall launch speedup. An earlier run with reused log records was excluded.

### Android connection model and IPv4 validation

On the API 37 debug emulator, a temporary app ran all three paths in
one process, in A/B/C/C/B/A order. A used the previous two reads per
refresh, B the single read from f9b732f, C also parsed decimal IPv4
octets directly. Each saved Mac had two IPv4 addresses. After a two-Mac
warmup, each size ran four times. Median of eight phase medians per
variant, each phase using seven batches of ten after a warmup batch:

| Macs | A (ms) | B (ms) | C (ms) | A/C |
| --- | ---: | ---: | ---: | ---: |
| 1 | 0.358 | 0.189 | 0.149 | 2.41× |
| 3 | 1.058 | 0.641 | 0.417 | 2.54× |
| 8 | 2.914 | 1.642 | 1.444 | 2.02× |

Visible row data matched after every batch. Switching and forgetting
still passed. Absolute times varied widely with emulator load. These
are model refreshes only, excluding Compose layout and app launch.
A separate A/B/B/A parser comparison (32 addresses per batch) measured
3.10–3.54 µs → 0.38–0.48 µs per reachableAddress call across the three
sizes. A temporary JVM comparison of reachableAddress and parseEndpoint
matched the previous code on 104,068 inputs including seeded random
strings, IPv4 addresses and per-octet boundary cases.

## macOS notification history search

Compared with 05e1c7e using the filter bodies in a temporary Swift -O
harness with @Published entries. The 200 synthetic notifications cycled
through ten apps, with Mail every tenth row. Each body repeated
`Örnek  satır =======\n` (actual newline) two or 260 times, followed by
an emoji and row number. Queries in order were empty, s, sa, sat, satı,
satır, satırx, satır, sa, ö, zebra, mail, TITLE, 👩‍💻 and a space.
Medians of nine sequences in alternating order after one warm-up:

| Body | App | Old | New |
| --- | --- | ---: | ---: |
| Short | All | 5.96 ms | 3.63 ms |
| Short | Mail | 5.92 ms | 0.52 ms |
| Long | All | 372.17 ms | 157.00 ms |
| Long | Mail | 382.26 ms | 14.11 ms |

These totals exclude keyboard input, grouping, layout and drawing.
Ordered matches were equal for all, Mail and an unavailable selection.
Checks covered reordering, same-ID replacement, clearing, explicit search
end and dotted/dotless I. The tradeoff is up to 200 lowercase bodies
in memory during a search. Only bodies reached by the filter are cached.
History changes, an empty query or leaving the view discard the copies.

## ASCII history searches on macOS

Compared with 23f3254. Temporary Swift -O harness with the published
history fields and production filter bodies, alternating order, seven
sequences after warm-up. Each sequence cleared the query, then used s,
sa, sat, sati, satir, satirx, satir, sa, o, zebra. Each entry started
with its index followed by 2,900 (clipboard) or 260 (notification)
repeats of `Normal  satir =======\n` with an actual newline. Turkish
used `Örnek  satır =======\n` and replaced i/o in queries with ı/ö.
Medians include the initial lowercase cache fill, excluding rendering.

| History | Whole sequence (ms) | Last miss (ms) |
| --- | ---: | ---: |
| 50 ASCII clips | 98.34 → 12.15 | 42.41 → 4.55 |
| 200 ASCII notifications | 35.93 → 5.21 | 15.65 → 1.94 |
| 50 Turkish clips | 156.60 → 157.62 | 45.97 → 46.34 |
| 200 Turkish notifications | 57.11 → 56.85 | 16.56 → 16.67 |

The unrestricted NSString search differed from Swift on 1,163 of
103,823 cases. Literal search is confined to ASCII with no CR or LF
in the query. A full UTF-8 scan on each query made early ASCII hits
slower (0.010 → 2.15 ms for 50 clips). Comparing encoded lengths alone
added about 3 ms to the first Turkish query. The prefix check avoids
that count when a non-ASCII byte appears early. Later non-ASCII bytes
still trigger the original search via the length check. The final
comparison matched Swift on 241,664 cases including every ASCII pair
and combining marks beyond the prefix.

## Android clipboard preview and history state

Compared with 23e1e1f in a temporary debug package on a read-only API 37
emulator. A single process ran six warm-up activities, then four per
case with ABBA order inside each. The connected home state used 19
synthetic entries and one test string. The two long cases used 65,536
copies of Ö, or 60,000 copies of a followed by CRLF and a second line.
Ordered history entries matched and all ten combinations of link state
and pairing produced equal home models and dialog types.

Medians across eight phase medians in µs. Each phase counted seven
batches of ten after warm-up (50 for rebuilding the same 20 rows).
The first-read column includes re-adding the latest clip and reads it
once, with 19 timed repeats after warm-up. Both variants used the same
new add method. The row test used the two load bodies with Compose
mutable state. No layout, startup or physical device timing is included.

| Latest clip | First read | Repeated preview | Home refresh | History rows |
| --- | ---: | ---: | ---: | ---: |
| Short | 7.92 → 7.79 | 1.37 → 0.56 | 109.59 → 105.41 | 3.50 → 0.87 |
| Long single line | 258.31 → 258.33 | 253.72 → 0.55 | 394.26 → 102.05 | 3.73 → 0.90 |
| Long first line | 259.85 → 253.83 | 254.92 → 0.56 | 861.38 → 557.66 | 3.42 → 0.87 |

Only the latest preview is cached in memory. It costs one lazy value
per add and can retain one extra first-line substring until replacement
or clear. A trial splitting on CR then LF nearly doubled long first-read
times, so the original lineSequence scan remains. An initial harness
compared an uninitialized list with a populated one and was discarded.

## Mac to Android encrypted transfers, large ASCII scan

Compared with 338bafb on the API 37 emulator using the same 12,058,731
byte file, 24 chunks, eight in flight and ADB loopback setup described
above. Only the scan after authenticated decryption changed. Testing
eight signed bytes together keeps the sign bit of any non-ASCII byte.
The tail is checked individually. Smaller frames still take UTF-8.

The isolated scan of 699,052 ASCII bytes took 210 → 85 µs in a Java
probe on ART. Separate Kotlin builds alternated order across four pairs
of eight transfers. Dropping the first transfer per process gave medians
of 86.14 → 84.00 ms. One candidate run reached a 130.20 ms median, so
these independent runs alone were inconclusive.

The follow-up switched between both Kotlin scans on the same connection.
Each order discarded eight warm-ups then timed 16 groups of four files.
A is the old scan and B the new one. The table reports median elapsed
time from reading the file through digest confirmation across 32 files
per variant in each order. A group win compares the two pair means.

| Order | A | B | B faster |
| --- | ---: | ---: | ---: |
| ABBA | 88.00 ms | 83.25 ms | 16/16 groups |
| BAAB | 82.90 ms | 78.24 ms | 13/16 groups |

All 208 transfers passed sequence, chunk size and SHA-256 checks, with
16,080,178 plaintext chunk-message bytes each. This excludes pairing,
consent UI, physical Wi-Fi and phone storage. A Swift ciphertext slice
saved only about 11 µs per full frame in isolation and would change Data
indices. Alternative Base64 decoders saved at most 71 µs in the probe
and would need separate compatibility checks. Neither change shipped.

## Grouping macOS history rows by day

Compared with b0ddb66. A separate Swift -O program linked the release
AndroMacKit module and grouped synthetic rows with date, ID and text.
Rows started at Unix time 1797163200 and stepped backwards. Each column
shows two runs, each the median of nine 100-call batches after warm-up
in alternating order. Times are µs per grouping, excluding SwiftUI layout.

| Rows | Spacing | Original | Shared grouping |
| ---: | --- | ---: | ---: |
| 50 | minute | 37.89 / 31.89 | 3.52 / 2.95 |
| 50 | hour | 25.41 / 24.59 | 4.41 / 4.58 |
| 50 | day | 44.28 / 44.37 | 45.93 / 45.99 |
| 200 | minute | 95.09 / 95.87 | 8.87 / 8.88 |
| 200 | hour | 97.86 / 99.25 | 15.74 / 16.39 |
| 200 | day | 186.16 / 186.22 | 191.24 / 191.02 |

Daily spacing costs an extra 1.6–5.1 µs because no interval is reused.
The last interval lives only for one grouping. Reuse without checking
duration misgrouped times near the Goose Bay midnight rollback. Duration
alone missed the Montreal transition in 1919. Checking duration and GMT
offset matched startOfDay for 1,369,020 timestamps sampled in both
directions around transitions in known time zones from 1900 to 2100,
plus 713,760 checks across 16 calendars in eight zones.

## macOS conversation row preparation

Compared with 3d2b8ee. A Swift -O harness used the published Messages
fields and model methods, with network requests stubbed. A 50-thread
list had the last thread selected and 200 one-minute-spaced messages.
Each pass built the bubble array and evaluated the sender, row ID and
timestamp grouping for the specified suffix. The composer probe checked
reply eligibility and the send button's color and disabled state.
Medians of nine alternating batches after warm-up, in µs per pass:

| Work | Previous | Current |
| --- | ---: | ---: |
| Last 15 rows | 147.07 | 20.34 |
| All 200 rows | 1783.46 | 114.15 |
| Composer, first thread | 3.44 | 2.16 |
| Composer, last thread | 27.05 | 4.64 |

The previous lookup read the published selection for every candidate
in every row. The new lookup snapshots selection and shares the sender
within one view evaluation. No message data is cached after closing.
Checks covered matching local and remote bubbles, a failed retry,
absent selections, new recipients, draft limits and closing. The
isolated demo showed both date groups and five bubbles for Deniz.
Timings exclude SwiftUI layout, drawing and phone communication.

## Repeated macOS SMS responses

Compared with 9752c89. In separate instrumented release demos, 20 pairs
of unchanged thread and conversation responses, spaced 60 ms apart,
triggered 20 → 0 ConversationView body evaluations. Adding a sixth
message triggered one evaluation in both builds. These are synthetic
responses, not a phone event rate or a count of rendered frames.

A Swift -O harness fed 50 threads and 200 messages into the same model
methods with a Combine observer. Across 200 response pairs, unchanged
data produced 1,000 → 0 publications. Alternating message timestamps
produced 1,000 → 200. One 15-row preparation ran per pair that emitted
any changes, excluding SwiftUI and the network. Each time below is the
median of nine 200-pair batches in alternating order after warm-up.

| Response pair | Old | New |
| --- | ---: | ---: |
| Identical messages | 25.59 µs | 21.02 µs |
| Changed timestamps | 25.15 µs | 23.91 µs |

Swift equality alone retained an old composed é when a decomposed
spelling arrived. Literal NSString equality preserved the selected
text and status. With 200 identical 2,048-character bodies, literal
comparison plus handling took 25.10 µs versus 26.58 µs before
(11 batches of 100). Iterating UTF-8 views instead took 1.42 ms.
Separate checks covered changes in permission, empty replies, replies
from another phone, selection after composing, pending and failed
bubbles, removal of sent messages and closing with a late response.

## Android app label sorting

Compared with a84df65 on JDK 25. A temporary Kotlin harness ran both
paths in alternating order with synthetic preference sets. Timings cover
the Store split and map logic, sorting and, in the sync column, building
the Protocol JSON object. They exclude preference I/O, sending bytes,
icons and Compose. Medians of nine batches after ten warm-ups, in µs.
Batches used 300, 60 and 10 calls at 20, 200 and 1,000 rows respectively.

| Labels | Rows | Screen list | Sync object |
| --- | ---: | ---: | ---: |
| Mixed Unicode | 20 | 9.89 → 3.90 | 12.17 → 4.10 |
| Mixed Unicode | 200 | 131.64 → 31.92 | 146.46 → 40.52 |
| Mixed Unicode | 1,000 | 921.97 → 230.24 | 945.99 → 281.51 |
| Shuffled ASCII | 1,000 | 395.39 → 135.02 | 473.94 → 180.00 |
| Lowercase ASCII | 1,000 | 241.59 → 122.25 | 278.10 → 172.71 |
| Sorted ASCII | 1,000 | 90.75 → 62.51 | 94.97 → 97.55 |

Each row retains a sort key for the list lifetime. In sorted input the
old comparison already did little work and the extra row allocation
can cost more during sync. Ordered package/label pairs and serialized
JSON matched, including all three modes, ties, duplicate packages,
legacy separators and malformed entries. The API 37 AVD was in use,
so these are host JVM measurements only.

## macOS app mode updates and search

Compared with 5cfbfb1. A temporary Swift -O harness ran the old and new
AppModes methods with a Combine observer. Synthetic lists arrived sorted
by lowercased label, with mixed scripts and repeated names. Medians of
11 alternating samples after two warm-ups, in µs. The new main-actor
column times replacement after the concurrent parser returns. Total
includes parsing, sorting, executor hops and replacement. Neither timing
includes the network, Server session checks, paired-device lookup or UI.

| Apps | Main actor before → after | Total before → after |
| ---: | ---: | ---: |
| 50 | 139.00 → 2.88 | 141.13 → 153.58 |
| 500 | 294.46 → 5.08 | 309.42 → 317.25 |
| 2,000 | 1176.17 → 33.42 | 1250.08 → 1075.88 |

Small lists sometimes took longer overall. The priority was keeping
localized sorting off both the main and server actors. The initial list,
seven repeats and five changes emitted 13 → 6 publications. The original
and updated outputs matched for malformed rows, duplicate packages,
Unicode limits, the 2,000-entry cutoff, two focused phones, a correction
from the phone and clear. A separate 12-query sequence on 2,000 rows
took 18.31 → 15.30 ms using the same bounded ASCII fast path as history
search (median of nine after warm-up). Ordered results matched.

## macOS app icon delivery

Compared with 194ae45 using separate instrumented release demos with the
panel and notification history open, the many-notification fixture and
an isolated icon directory. Twelve alternating PNG updates arrived
65 ms apart. Counts are SwiftUI body evaluations, not rendered frames.

| Target | Panel | History list | Target icons | Other icons |
| --- | ---: | ---: | ---: | ---: |
| Absent package | 12 → 0 | 12 → 0 | 0 → 0 | 300 → 0 |
| Visible package | 12 → 0 | 12 → 0 | 120 → 120 | 180 → 0 |

AppIcon already observed the cache. Each package now has its own
observable image slot, including placeholders. This costs one small
object per looked-up package. Clear invalidated all 25 visible icons,
then another phone's replacement refreshed only the ten matching icons.
An unsolicited response and a response after disconnect were ignored.

A Swift -O harness with 100 synthetic files compared 1,000 cached banner
icon lookups per batch. Median of nine alternating batches after warm-up:
6.56 → 3.39 ms. The existing URL is reused for the attachment within
one notification. File checks halved, with no cross-notification URL
cache. This excludes temporary copying and notification delivery.
Three misses issued one request. Source checks, disk writes and reset
ran against temporary files with server sends stubbed.

## Android notification app icons

Compared with c8244c2 in one debug APK on an isolated API 37 emulator.
Synthetic packages used the same real application icon, loaded through
PackageManager and rasterized to 40 dp off the main thread. Timers began
after loading rows, before Compose content setup. A SideEffect recorded
when the first five icons were composed, then the list jumped to row 15
and back. Medians of four launches per variant and size in ABBA order
twice, including the first launch. Times in ms, measured to composition,
excluding actual display scanout and real installed package variation.

| Apps | First five | Jump to row 15 | Open, jump and return | Bitmaps drawn |
| ---: | ---: | ---: | ---: | ---: |
| 40 | 82.37 → 36.50 | 37.32 → 57.18 | 174.44 → 153.61 | 40 → 32 |
| 200 | 81.70 → 28.01 | 28.05 → 38.96 | 152.09 → 108.08 | 200 → 32 |
| 500 | 118.37 → 29.67 | 23.47 → 32.52 | 172.73 → 95.05 | 500 → 32 |

The immediate first jump took longer despite earlier first icons and
lower combined time. Purely on-demand loading also increased the full
40-row sequence (137 → 179 ms in a separate trial). Warming 32 icons
overlaps startup. The 48-entry cache can reload evicted items on return.
In a separate run, jumps to rows 15, 70, 140, 220, 290 and back to zero
rasterized 100 icons total, reached 48 cached and left zero in the new
cache after Forget. Destroying the activity during the first draw
cancelled the warm-up after one bitmap. No existing phone or running
emulator was used for these tests.

## Android app icon scrolling

Compared with 9f74c76 on the API 37 read-only emulator. The previous
immediate jump included some startup work. After six frame callbacks
the first jump to row 15 took 12.09 ms with the original eager loader
and 13.34 ms with 9f74c76. Jumping past the 32 warm icons was slower:
12.60 → 51.22 ms for row 70. This prompted a separate incremental test.

In a 200-package debug list using the same application icon per row,
scrollToItem advanced one row at a time for 56 steps. The timer started
after three frame callbacks and ended in the SideEffect for the newly
composed icon 12 rows below the target. A is 9f74c76 and B prepares
the next eight icons at block boundaries. Each order has two runs per
variant. The figures are time to composition, excluding frame waits,
not FPS or actual touch-to-display latency.

| Steps | ABBA median A → B | BAAB median A → B |
| --- | ---: | ---: |
| 1–19 (already warm) | 5.31 → 3.85 ms | 3.86 → 6.00 ms |
| 20–56 | 17.08 → 3.34 ms | 17.26 → 3.96 ms |

All four runs per version completed all 56 steps. The new path drew
80 instead of 69 bitmaps, keeping at most 48 cached. A separate jump
test found little benefit far beyond the prepared rows: 53.18 → 51.92
ms to row 70 and 51.84 → 51.98 ms to row 140. Returning from row 140
took 7.36 → 9.50 ms (five launches per version after warm-up).

## Android notification image fingerprints

Compared with aaf9ea3 in an API 37 debug process. A temporary activity
used Android bitmaps and the relay code after image extraction. Old and
new digest formatting ran in ABBA order for each size. After one warm-up
run, medians across four runs (eight phase medians per variant) in µs.
Each phase used seven batches after three warm-ups, with 40 calls per
batch for avatars and eight for pictures.

| Square edge | Hex only (32 bytes) | Fingerprint | Repeated picture check |
| ---: | ---: | ---: | ---: |
| 32 | 46.61 → 0.70 | 51.96 → 4.20 | 56.97 → 7.01 |
| 128 | 51.71 → 0.73 | 76.02 → 28.14 | 108.32 → 61.53 |
| 512 | 47.14 → 0.71 | 412.42 → 404.81 | 803.44 → 724.25 |

The repeated check includes copying pixels, SHA-256 and per-key duplicate
detection. It excludes source extraction, the coalescing delay, network
and Mac delivery. The encoded PNG matched, repeats were suppressed and
changing one pixel produced a new image. The 512-pixel fingerprint
improvement was small relative to run-to-run variation.

The same lowercase conversion replaced per-byte formatting for file IDs
and checksums. A separate emulator check compared the previous output
for all byte values and tested 30 synthetic files in en-US, tr-TR and
ar-EG, including an empty file and lengths around the 64 KiB read buffer.
Appending one byte changed every updater digest. No APK was installed by
the updater and no actual phone notifications were read.

### macOS notification text and history rows

Compared with 32b12fd, history rows reuse the cleaned text and stop counting
at the fourth line break or 281st character. The cleaner looks for standalone
LF bytes, preserves CRLF and skips rebuilding text with no blank lines.
An optimized Swift harness compared UTF-8 output and expansion decisions
for 41,976 inputs with zero differences. Median microseconds for cleanup
and expansion together over seven warmed rounds (50 calls per long case,
1,000 per short case), excluding SwiftUI layout:

| Input repeated up to 2,048 characters unless marked short | Before | After |
| --- | ---: | ---: |
| Five short one-letter lines | 1.65 | 0.51 |
| Nine ASCII letters and LF | 65.17 | 11.94 |
| Turkish paragraphs with blank padding | 110.46 | 33.22 |
| CRLF around Hello and a flag | 66.89 | 5.70 |
| Developer emoji and LF | 326.80 | 135.87 |

For 100 distinct messages each containing 50 Turkish lines, a URL, a code
and a reply action, the release harness timed NotificationMirror.show in
two run orders (seven warmed batches per median). History plus banner
preparation took 33.82 → 31.65 ms and 33.98 → 31.86 ms. History alone
took 5.68 → 3.48 ms and 4.59 → 2.32 ms. The harness checked 32 routing
combinations and attachment behavior. It used a delivery sink and test
settings and icons. Network, system delivery, disk flush and frame timing
are outside these measurements.

### macOS hexadecimal identifiers and checksums

Compared with d2c3a0c, encode two lowercase digits per byte directly
instead of invoking Foundation formatting per byte. Hash inputs, digest
lengths, random byte generation and comparisons are unchanged.

* Seven warmed optimized Swift rounds on 1,000 distinct synthetic UTF-8
  inputs, including SHA-256. Median time for PairedDevice.id from the
  previous and current modules was 14.153 → 0.360 ms. The category and
  preview path expression (first eight digest bytes) took 3.805 → 0.656 ms.
  All 1,000 full and truncated outputs matched. Device IDs are already
  stored after creation, so this does not measure a list refresh.
* The preceding 100-message history plus banner harness took 31.72 →
  31.24 ms and 31.82 → 31.45 ms in reverse order. Category IDs and
  attachment outcomes matched. This small difference excludes delivery.
* The updater hashing function matched the prior formatting of one-shot
  SHA-256 for 11 temporary file sizes from 0 through 2 MiB, including
  both sides of 1 MiB. Changing one byte changed each result. The transfer
  generator produced 1,000 distinct 32-digit lowercase hex IDs. No live
  update or physical-device transfer was performed.

### macOS verification context lookup

Compared with 1051df0, check the first context match before collecting
the remaining words. If a candidate needs another word, evaluate the
original full expression once and reuse the remaining ranges. No change
to the candidate pattern, date and phone exclusions or distance rules.

Optimized Swift, seven warmed rounds of 40 calls in alternating order.
The early code followed by 50 Turkish lines took 77.6 → 34.2 µs. A short
English verification message took 18.8 → 17.9 µs. A distant first word
followed by a late OTP took 319.9 → 320.8 µs. A long text without a
context word took 44.9 → 45.1 µs. An independent comparison matched
31,250 synthetic inputs including the 600-character boundary.

In the same 100-message routing workload as above, running old/new then
new/old, history plus banner preparation took 33.20 → 28.95 ms and
31.68 → 27.39 ms. Banner alone took 31.96 → 26.66 and 29.75 → 26.37 ms.
The 32 routing combinations and attachment checks passed in each run.
This workload always has an early code and excludes OS delivery and UI.

### Android notification app list reuse

Compared with dfdf90f. Store instances share one preference snapshot.
Counting decodes labels on demand and sorting waits for the first list
reader. A new or renamed app, Forget and Reset invalidate the snapshot.
Mode changes still read the current tiers on every sync. The trade-off
is retaining the decoded map and sorted rows until invalidation or exit.

An isolated debug app on a read-only API 37 emulator used SharedPreferences
with mixed labels and changed a mode before each batch. Both versions ran
in alternating order. Each cell is the median of nine batches after five
warm-ups, in µs per operation, with two launches shown separately. The
JSON column includes building Protocol.appModes and converting it to text.

| Apps | Warm list, first launch | Warm list, second | JSON, first | JSON, second |
| ---: | ---: | ---: | ---: | ---: |
| 20 | 222.37 → 0.45 | 25.54 → 0.31 | 891.62 → 857.57 | 51.52 → 38.80 |
| 200 | 738.75 → 0.89 | 207.97 → 0.46 | 903.40 → 664.90 | 2799.75 → 1044.66 |
| 1000 | 1923.35 → 2.79 | 1322.61 → 2.14 | 5117.43 → 2707.49 | 2872.88 → 1717.39 |

Runtime warm-up varied substantially. The warm list column measures only
access to existing rows. No network, encryption, icon loading or Compose
frames were timed. On JDK 25 with synthetic preference sets, rebuilding
after invalidation cost 2.09 → 2.74 µs at 20 rows, 20.95 → 20.64 at 200
and 122.80 → 126.78 at 1000. Both emulator runs matched counts and JSON
after mode changes, renames, additions and Forget across two Store instances.
The JVM harness also checked four concurrent writers, malformed entries,
duplicate packages, legacy separators and ties.

### Android app mode messages through encrypted framing

Compared with 5ecfe2c on a read-only API 37 emulator. Capture the
immutable sorted list and tier map at enqueue time. The existing sender
checks the session before encoding. Each label retains its quoted JSON
prefix after first use until the list is replaced. The mode is appended
from the captured map every time. This trades memory for fewer repeated
allocations and keeps object building off the UI thread.

An isolated debug APK compared the previous builder and Session.send
against Protocol.appModes and Session.sendJson. Each timed operation
includes JSON construction, UTF-8 encoding, encryption and framing into
memory. Medians in µs over 21 alternating rounds after 14 warm-ups, in
two launches. Fresh rows have no cached prefixes. Row creation, sorting,
queue delay, networking, decryption and Mac processing are outside timing.

| Apps | Reused, launch 1 | Reused, launch 2 | Fresh, launch 1 | Fresh, launch 2 |
| ---: | ---: | ---: | ---: | ---: |
| 20 | 732 → 188 | 41 → 18 | 781 → 334 | 42 → 40 |
| 200 | 2292 → 508 | 384 → 120 | 2008 → 2227 | 385 → 342 |
| 1000 | 2235 → 320 | 1805 → 304 | 2863 → 2675 | 2008 → 1496 |

Warm-up varied. Fresh 200-row sends regressed in the first launch.
Each run decrypted 449 frames including the initial hello. All 448
app mode payloads matched previous Android JSON bytes, including 28
sent through AppModeSync and Link with six consecutive tier changes
then Forget at each size (0, 20, 200 and 1000). The permanent JVM
test checks escaping, order, defaults, changing tiers and clearing.

### macOS literal search across Apps and histories

Compared with 0040708. Use bounded UTF-8 buffers for nonempty ASCII
queries without CR or LF on ASCII text. The previous Unicode path is
unchanged. Optimized and AddressSanitizer runs each matched the previous
implementation on 319,530 cases, including embedded zeros, empty inputs,
all ASCII byte pairs, combining marks, mixed scripts and long repeats.

The ASCII history search workload above took 12.22 → 3.79 ms for 50
clips and 5.43 → 1.95 ms for 200 notifications (seven warmed medians).
Turkish sequences took 150.95 → 152.24 and 55.48 → 55.66 ms respectively.
The 12 app queries alone on 2,000 mixed rows took 15.36 → 13.64 ms.

A separate Swift -O harness opened an encrypted synthetic app_modes
payload, decoded JSON, ran the concurrent AppModes parser and main-actor
replacement, then filtered by the 12 queries and collected package IDs.
Ordered results and tiers matched in all rounds. Medians of 11 alternating
samples after two warm-ups in ms, excluding sockets, session checks and UI:

| Apps | Run 1 | Run 2 |
| ---: | ---: | ---: |
| 50 | 0.765 → 0.667 | 0.571 → 0.518 |
| 500 | 4.583 → 4.173 | 4.617 → 4.138 |
| 2000 | 18.575 → 17.041 | 18.564 → 17.057 |

Receive through replacement alone stayed around 2.69 ms at 2,000 rows.

### Turkish text in macOS history search

Compared with 62501ca. Cache eligibility for byte search with each
lowercased history string, for the current search only. Both query and
text must stay within U+0000…U+017F, and CR or LF in a query still uses
Swift matching. Combining marks, emoji and other scripts also use Swift.
An initial full byte scan slowed first ASCII searches. Retaining the
short prefix and encoded-length check avoided that extra pass.

Same history workload as above, separate optimized Swift modules,
seven warmed medians in ms. Includes lowercase preparation and all
queries, excludes rendering.

| Workload | Sequence | First typed query | Final miss |
| --- | ---: | ---: | ---: |
| 50 Turkish clips | 161.97 → 54.75 | 52.04 → 51.12 | 46.43 → 1.57 |
| 200 Turkish notifications | 63.68 → 26.74 | 20.64 → 23.86 | 18.50 → 0.67 |
| 50 ASCII clips | 3.87 → 3.86 | 0.49 → 0.49 | 1.48 → 1.49 |
| 200 ASCII notifications | 1.98 → 1.90 | 0.25 → 0.25 | 0.58 → 0.58 |

The first Turkish notification query regressed. A second ASCII notification
fixture with one fewer space varied from 1.92 → 1.90 ms in a single
optimized module to 2.45 → 3.19 ms in separate modules. The 12 app queries
on 2,000 mixed labels took 14.49 → 12.15 ms in separate modules.
Both optimized and AddressSanitizer comparisons matched the previous
results on 1,105,962 inputs, including every pair in the allowed range.

### First Turkish history query on macOS

Compared with 8d97922. Use Foundation lowercasing with a nil locale only
for non-ASCII inputs of at least 128 UTF-8 bytes in U+0001…U+017F.
Unrestricted substitution differed on embedded NULs and contextual Greek
sigma. Those cases keep Swift lowercasing. The cached text still checks
the output independently because dotted capital I can introduce a combining
mark. On this Mac 147,840 comparisons of UTF-8 output and search eligibility
matched for each of tr_TR, en_US and lt_LT launch settings. Tests included
every scalar pair in U+0000…U+017F after a long Latin prefix.

Same history sequence as above, separate optimized modules, seven warmed
medians in ms. The first typed query includes preparing the cache. These
measurements exclude SwiftUI layout.

| Workload | First typed query | Whole sequence |
| --- | ---: | ---: |
| 50 Turkish clips | 59.80 → 9.61 | 63.94 → 13.76 |
| 200 Turkish notifications | 21.80 → 3.41 | 23.75 → 5.38 |
| 50 ASCII clips | 0.62 → 0.60 | 4.35 → 4.43 |
| 200 ASCII notifications | 0.34 → 0.35 | 2.16 → 2.16 |
| 50 clips repeating İstanbul and satır | 64.46 → 10.93 | 611.21 → 543.68 |
| 200 notifications repeating İstanbul and satır | 24.61 → 4.46 | 231.02 → 206.86 |
| 50 Turkish clips with emoji | 43.26 → 43.22 | 159.46 → 158.60 |
| 200 Turkish notifications with emoji | 14.59 → 14.89 | 55.71 → 55.71 |

The İstanbul fixture used the ASCII queries. Searches after the first
still pay for Unicode matching on that input and on emoji.

### Repeated misses in mixed Unicode history

Compared with 2e965b0. On texts of at least 256 UTF-8 bytes outside the
literal path, a missing Latin byte sequence can reject a match when the
source is already NFC. Cache that check only after the first byte miss.
A byte hit still goes through Swift character matching, as does any
non-NFC source. The original text stays untouched. Eager normalization
raised the first İstanbul clipboard query from 10 to 46 ms in a trial.

Same two optimized modules and history workload, seven warmed medians in
ms per run. Machine load varied, so both runs are shown. These timings
include cache preparation and exclude layout.

| Sequence | Run 1 | Run 2 |
| --- | ---: | ---: |
| 50 İstanbul clips | 990.09 → 103.20 | 518.14 → 58.42 |
| 200 İstanbul notifications | 195.64 → 22.84 | 206.16 → 24.24 |
| 50 Turkish clips with emoji | 157.86 → 74.59 | 150.59 → 73.77 |
| 200 Turkish notifications with emoji | 52.79 → 26.17 | 57.50 → 28.50 |
| 200 ASCII notifications | 2.24 → 2.31 | 2.19 → 2.15 |

First İstanbul clipboard query: 19.82 → 17.51 and 10.15 → 10.38 ms.
The first byte miss now pays for the check. Text with decomposed accents
can still require both searches. AddressSanitizer comparison against
the previous matcher agreed on 168,636 inputs around the size threshold,
including canonical equivalents, flags, joining marks and CRLF.

### Clipboard search in a live macOS demo window

Compared with 211455a in temporary optimized demo bundles. Seed 50 clips
with a row number and 2,400 repeats of the Turkish line above. Open
Clipboard at 900 × 640 and change MainWindow's query state through s, sa,
sat, satı, satır, satırx, satır, row1, row19 and empty. For each change,
wait for the list's SwiftUI onChange callback, request AppKit layout and
display if needed, then stop timing. Excludes the 80 ms interval between
changes, keyboard event processing, initial load and physical display
refresh. Four sequences per launch, old/new/new/old.

| Median | Before | After |
| --- | ---: | ---: |
| Sum of ten window updates, eight sequences per build | 1,554 ms | 313 ms |
| First five changes retaining all 50 rows, first launch | 193 ms/change | 11 ms/change |
| Same changes, second launch | 214 ms/change | 14 ms/change |
| Clear query, first launch | 273 ms | 72 ms |
| Clear query, second launch | 279 ms | 101 ms |

The old build recomputed 312–361 previews during each timed sequence.
The new build reuses the initial previews with no further computations
during those changes. Up to 50 derived strings can stay in memory until
a history edit or list disappearance. The cache is separate from Codable
entries. All 160 window updates matched the expected toolbar counts or
empty subtitle. Both new launches checked preview bytes against oneLine,
entry encoding round trips, direct cache reset, insertion at capacity,
removal and Clear. The harness called the reset method directly, without
timing a tab switch. This heavy separator workload does not represent
the cost of typical short clips.

### Notification search in the macOS window

Compared with e62635c. HistoryRow now takes the entry and a Boolean
for active phone actions, so a new search does not pass a new closure
capturing the parent view into every unchanged row. The three Clear
controls use the same removal method. No new cache of codes or links.

The preceding window harness used 50 Mail rows, each with a row number
and 80 repeats of the Turkish line. Every third title contained a code,
another third of the rows had a link and every fifth had a reply action.
The sequence and measurement boundaries were the same as Clipboard.
Four sequences per launch, old/new/new/old. All 160 resulting counts
or empty subtitles matched. Medians:

| Measurement | Before | After |
| --- | ---: | ---: |
| Ten window updates | 415 ms | 333 ms |
| Changes keeping all 50 rows, first launch | 25.2 ms | 12.4 ms |
| Changes keeping all 50 rows, second launch | 25.1 ms | 12.5 ms |
| Code and link calls per sequence | 577.5 | 60 |
| Time in those calls | 71.1 ms | 7.3 ms |

A separate build checked rendered row action visibility after inactive,
reactivation and disconnect, then called the shared removal method and
verified 49 entries remained. No action went to a phone. Both versions
logged an NSTableView delegate reentrancy warning once per sequence.
It also occurred without forced layout and display. Its cause remains
unverified. An earlier temporary fixture with duplicate IDs stopped at
the 50-row precondition and was excluded.

### Isolating the macOS list reentrancy warning

On macOS 27.3 with Swift 6.4.2 targeting macOS 14, the warning above
also reproduces without AndroMac code. In a standalone SwiftUI WindowGroup
use a 500 × 450 List of Text rows keyed by integer value. Start with
0 through 49. Replace the array with a single item, then restore the
original array, spacing changes by 180 ms. Repeat twice for each index.
Restoring from 1, 6, 19 or 41 produced the NSTableView warning on all
eight transitions. Restoring from 0 or 49 produced none in four trials.
No networking, search field, manual layout or application model was involved.

In the app demo, expanding row19 to all 50 via a nonempty query also
triggered the warning. Removing text selection, phone actions, links,
day groups or the subtitle did not eliminate it. A temporary list identity
change on entering/leaving search increased median query-clear time from
66 to 142 ms over ten clears, still warned on the nonempty transition,
and could discard row state. No such workaround was shipped. The warning
remains on this system. The reproduction does not predict other OS builds.

### Keeping unchanged clipboard rows stable during search

Compared with 52e6860 in the same 50-clip window workload. A row compares
its immutable entry UUID and copy feedback. Its tap closure captures the
entry and the list's feedback binding. Replacing a clip creates a new UUID.
A first trial that moved feedback into the row failed to show confirmation
after clearing a query in the demo. Extracting just the label preserved
feedback but left median sequence time at 297 ms. Neither trial shipped.

Two sets of four demo launches in old/new/new/old order, four sequences
per launch. All 320 toolbar counts or empty subtitles matched. With only
the timing and body counters, median row evaluations per ten changes
fell from 312 to 46. Median time per change keeping all 50 rows fell
from 13.17 to 10.85 ms and from 17.47 to 13.51 ms in the reverse pair.
The ten-change median was 420 → 399 ms. Load varied substantially and
clearing the query took 91 → 93 ms in the first pair, 135 → 108 in the
other. The existing AppKit warning still appeared.

The other set instrumented the button labels and replaced the pasteboard
write with an in-memory sink. Before and after each search sequence group,
two row actions 300 ms apart restored the expected full texts. Only the
latest confirmation stayed active when the first timer fired and it then
cleared. Median sequence time with these extra observers was 296 → 263 ms.

### Clipboard tab opening and initial preview cost

Compared with ad84461. Collapse ASCII whitespace and shorten repeated
rule characters in one UTF-8 pass. Preserve all other bytes. On leading
bytes that can introduce Unicode whitespace, use the original Foundation
implementation for the entire input. Checked the regex and trimming sets
on all Unicode scalars on this Mac. The previous and current outputs
matched byte for byte on 163,081 combinations including controls,
mixed runs, whitespace, combining marks and emoji.

Optimized Swift medians in µs per preview over seven warmed rounds of
eight calls, input repeated to just under or at 65,536 UTF-8 bytes:

| Input | Before | After |
| --- | ---: | ---: |
| Turkish lines with repeated spaces and equals signs | 5421 | 125 |
| Ordinary ASCII words with spaces | 1014 | 85 |
| One ASCII word | 393 | 97 |
| Turkish lines with a light bulb emoji and rules | 7907 | 104 |
| Turkish lines with a joined developer emoji | 2234 | 2484 |
| Words separated by nonbreaking spaces | 7349 | 6976 |

The joined emoji triggered the original path after an attempted scan.
In an isolated optimized SwiftUI app, switch from Notifications to
Clipboard 14 times with the same 50 long Turkish clips as the search
test. Alternate implementations in ABBA order within one process.
Every opening produced 50 previews. After one warm-up per version,
median preview time was 290.15 → 7.63 ms. From tab selection through
onAppear, layout and displayIfNeeded, the median was 735.51 → 394.51 ms.
These heavy separator inputs still take substantial time to lay out.
This excludes process launch, physical screen refresh and real clipboard
access. Text restored or sent to the phone still uses the original entry.

### Clipboard previews with joined emoji

Compared with 9c9c224. A zero-width joiner shares a UTF-8 lead byte
with several kinds of whitespace. Recognize its complete encoding and
keep scanning. Other ambiguous prefixes still take the Foundation path.
The optimized developer emoji case above took 2,382 → 169 µs per preview.
An ordinary ASCII word sequence took 93 → 102 µs, a single long word
94 → 109 µs and Turkish lines with separators 132 → 127 µs. These are
medians of seven warmed rounds. AddressSanitizer comparison matched
175,433 outputs byte for byte, including every scalar with the lead
bytes checked by this path and whitespace between repeated rules.

Repeated the preceding isolated Clipboard tab experiment twice with 50
rows, each containing its number and 1,600 repetitions of Örnek, a space,
the joined developer emoji and a newline. All 28 openings produced 50
previews. Median times after one warm-up per version in each launch:

| Measurement | Launch 1 | Launch 2 |
| --- | ---: | ---: |
| Preview generation | 57.30 → 4.21 ms | 53.13 → 3.79 ms |
| Selection through layout and display call | 460.01 → 452.13 ms | 430.20 → 382.28 ms |

Window timing varied much more than preview generation. This test
does not measure physical display refresh or process startup.

### Mac sender responsiveness during file transfer

Compared with c8501fb. Read and hash each outgoing chunk off the main
actor. A cancelled read closes its own handle before returning, and
only the original live transfer may consume the result. Offer metadata,
opening the file and incoming writes still run on the main actor.

An optimized harness used the app's outgoing state, accept, acknowledgement
and pump methods with a yielding send sink. It enqueued a main queue callback
before filling the first window and each of the 16 refills. With 23 full
chunks and a 107-byte tail, the median callback delay fell from 237.58
to 6.73 µs. Local work per file rose from 6.19 to 6.45 ms. Medians across
four process medians per build, nine warmed files each. Empty and short
files, all sequence numbers, window occupancy, transmitted bytes and digest
were checked. In 128 replacements during valid or short reads, the old
handle closed without sending data, completion or cancellation to the
same-ID replacement.

A separate harness connected the outgoing pump to Swift Session.accept
and Android release Session classes on a read-only API 37 emulator over
ADB reverse. Each process sent eight 12,058,731-byte files from acceptance
through Android's positive digest result, including encrypted chunks,
disk writes and acknowledgements. All 64 files passed. Discarding one
warm-up per process, run medians in ms were:

| Order | Previous | New |
| --- | ---: | ---: |
| Previous then new | 183.21 | 180.31 |
| New then previous | 143.63 | 179.55 |
| New then previous | 145.16 | 120.86 |
| Previous then new | 140.20 | 138.46 |

Pooled medians of 148.33 and 146.97 ms do not establish a throughput
improvement. The benefit is main queue availability. These runs exclude
consent, pairing, live server bookkeeping, physical Wi-Fi and UI drawing.

### Mac receiver disk writes and main queue latency

Compared with 14a001d. After decoding and checking transfer identity,
write the accepted chunk off the main actor. On cancellation the temporary
file is unlinked and the pending writer closes its own descriptor. Recheck
identity before advancing progress, acknowledging or reporting failure.
The final digest check, quarantine and placement remain unchanged.

In the receiver harness above, enqueue a second main queue callback just
before writing each decoded chunk. Across four process medians per version
(ABBA twice, seven warmed files each), median wait at the write fell from
38.27 to 3.58 µs. The callback before decoding took 4.67 → 4.75 µs.
Local time per 12,058,731-byte file was 10.84 → 10.93 ms. During 128
same-ID replacements at write time, alternating writable and read-only
handles, the replacement bytes stayed intact, the old handle closed and
no stale acknowledgement or cancellation was sent. A live read-only
handle produced write_error and removed its partial file.

Four API 37 loopback sessions sent 36 synthetic files each through Android
Link and Session to Swift Session.accept and the app's chunk handler.
The receiver checked sequence, size, sender SHA-256 and the bytes read
back from disk. All 144 passed. Discard the first four files per connection,
alternating old/new/new/old and the opposite order between connections.
The Android timer includes hashing a seeded buffer, sending 24 chunks and
receiving digest confirmation. The Mac timer runs from waiting for the
first chunk through sending confirmation. The harness excludes picking a
file, consent, quarantine, final rename, production UI and physical Wi-Fi.

| Median, 64 timed transfers per version | Previous | New |
| --- | ---: | ---: |
| Android sender | 173.87 ms | 183.73 ms |
| Mac receiver | 171.79 ms | 181.00 ms |

This is a responsiveness trade-off. The new sender-side elapsed time
was lower in 14 of 32 adjacent four-file groups. The median ratio of
new to old group means was 1.017 at the sender and 1.007 at the receiver.
The pooled medians regressed about 5–6%. No throughput gain was observed.

### Single-worker receiver experiment (discarded)

Combining decoding, hashing and writing into one cancellable task reduced
the local 24-chunk median from 11.65 to 9.22 ms. In the encrypted API 37
test above, rotate all six orders of three implementations across three
connections, each with 6 warmups and 30 timed files. All 108 files passed.
Pooled sender medians were 176.03 ms for main-actor writes, 168.07 ms for
0898d1d and 176.00 ms for the candidate. Within adjacent triples, median
candidate / 0898d1d ratios were 1.042 at the sender and 1.044 at the
receiver. Connection medians varied substantially. There was no consistent
transfer gain to justify adding a task per chunk.

### macOS menu clipboard rows

Compare the old and new row builders extracted from MenuPanel in an
optimized standalone Swift harness. Use 3,000 builds per batch, alternating
ABBA, discard the first batch per version and take the median of seven.
Two runs with 50 short distinct entries and the newest on the phone gave
the following ranges. The header still counts up to 20 rows.

| Visible rows | Before | After |
| --- | ---: | ---: |
| 3 | 2.90–2.98 µs | 0.31–0.34 µs |
| 20 | 2.74–2.95 µs | 1.52–1.82 µs |

Compare every visible tuple and header count across 510 combinations of
history length (0–50), last text and expansion state, including missing,
duplicate, empty and canonically equivalent strings. All matched. Timing
excludes published property access, SwiftUI layout and panel presentation.

### macOS notification groups in the menu

Group only the newest 50 entries on demand. Keep the result until the next
history edit. The cache holds up to 50 entry values referencing the existing
history strings. It never stores decoded pictures. Each history mutation
drops the groups, including in-place silent updates and removals.

An optimized Swift harness used the production entry type, published list,
invalidation and group builders. Across four package distributions and
lengths 0–200, compare all IDs and ordered entries on initial read, repeated
read, same-ID content and image replacement, first removal and clear. All
4,016 comparisons matched, including empty packages and two source phones.

For a 200-entry history, alternate ABBA batches of 1,500 calls. Report
medians of seven after a warmup per version, across two runs. Read the
group count and first and last group metadata on every call.

| Grouping operation | Previous | Cached |
| --- | ---: | ---: |
| Unchanged, five package names plus app-name fallback | 7.67–7.68 µs | 0.032–0.034 µs |
| Unchanged, 50 distinct apps | 11.66–13.15 µs | 0.032–0.035 µs |
| Replace list before each read, five package names | 7.40–7.76 µs | 7.59–7.74 µs |
| Replace list before each read, 50 distinct apps | 12.32–13.16 µs | 11.48–12.55 µs |

In a separate instrumented release demo with temporary homes, enable
ANDROMAC_DEMO, ANDROMAC_DEMO_MANY and ANDROMAC_DEMO_LONG and set
ANDROMAC_DEMO_PANEL=stack. Over 5.7 seconds from panel creation, each
of four launches (previous, cached, cached, previous) requested the groups
four times. Builds fell from four to one. Total time inside the grouping
getter was 116, 48, 46 and 93 µs respectively. All four panels finished
at 330 × 1,015 points. The large repeated-read ratio applies only to
warm lookups. No launch or full interaction speedup was measured.
All launches reported notification authorization unavailable for the
temporary bundle. The demo used seeded history and did not test banners.

### Encrypted notification thumbnails on macOS

The menu and history use different thumbnail sizes. Keep the separate
cache keys and move file reading, key derivation and authenticated opening
into the existing thumbnail worker. The notification banner path is unchanged.

Compare 6500cc1 and the new loader in an optimized harness with temporary
files and a synthetic P-256 key. Use sanitized 128 px PNGs (745 bytes) and
512 px JPEGs (16,163 bytes), each separately sealed. Empty the thumbnail
caches, enqueue 24 main-actor loads (three at 64 px and 21 at 80 px),
then enqueue a main queue callback. Time from submission through the
callback and through the last load. Use ABBA order, discard three batches
per version and report medians of 21, twice. OS file caches stayed warm.

| 24 loads | Callback before | Callback after | All before | All after |
| --- | ---: | ---: | ---: | ---: |
| PNG | 879–922 µs | 41 µs | 2.58–2.69 ms | 2.48–2.74 ms |
| JPEG | 991–1,041 µs | 45–48 µs | 3.69–3.98 ms | 3.77–3.84 ms |

The callback ran sooner. Overall completion times overlapped. Neither
measurement includes SwiftUI rendering or network delivery. Dimensions
and pixel data matched for 144 comparisons including 480 px requests.
Missing, invalid, truncated and disallowed inputs returned no image.

A separate SwiftUI host replaced the image under one notification ID
with three encrypted images. Observed widths stayed at 48 px previously
and changed from 48 to 96 to 120 px with the filename as task identity.
Delaying the middle result by 800 ms across the final update yielded
48 then 120 px. The cancelled result never replaced the latest picture.

### Recording an Android notification source

Compare Store.recordApp against 9eb008a in one isolated debug APK with
SharedPreferences on a read-only API 37 emulator. On a new or renamed
package, filter directly into the new set. Check only the package prefix
and the same separator boundary used for decoding. An exact existing
record still returns before filtering.

Start each batch from the same set of mixed labels and alternate four
renames with four additions. ABBA order, six warmup batches per version,
then the upper middle of 16 batch times per version divided by eight.
Times in µs per update include the lock and apply call. Wait for writes
outside the timer. No notification delivery, UI or network is timed.

| Starting apps | First launch | Second launch |
| ---: | ---: | ---: |
| 20 | 223 → 154 | 61 → 33 |
| 200 | 1,657 → 578 | 227 → 130 |
| 1,000 | 1,498 → 395 | 2,868 → 1,054 |

Absolute timings varied with emulator load. Both launches matched an
independent expected set after each batch. Separate checks covered
legacy separators, labels with pipes, duplicate package records, malformed
records, overlapping package prefixes, Forget and 200 distinct inserts
from four concurrent writers through two Store instances.

Two earlier attempts failed equality checks. The second log showed
a different worker running setup on the same preferences mid-benchmark.
The temporary activity now starts only one worker per explicit run ID.
Forcing activity recreation confirmed two onCreate calls per run and
one completed worker each. Both further launches passed. During that
stress check the 20-app case took 185 → 262 and 41 → 20 µs, the 200-app
case 975 → 525 and 333 → 123 µs, and the 1,000-app case 2,112 → 776
and 2,895 → 771 µs. Small lists did not improve consistently.

### Comparing repeated Android notifications

Compare 0a7884d and the field-based signature in one isolated debug
APK on a read-only API 37 emulator. Extract the relay code from signature
construction through Protocol.notification. Capture the JSON object
instead of enqueueing it. Use an equal but separately allocated string
on each repeat. Changed messages alternate the last character. Short
posts contain 32 characters and no buttons, long posts 2,048 characters
and two buttons. Both use Turkish text. Run ABBA batches of 512 repeats
or 128 changes and take the median of 21 after 11 warmups per version.

| Post | First launch (µs) | Second launch (µs) | JDK 25 allocated bytes per post |
| --- | ---: | ---: | ---: |
| Short repeat | 8.03 → 1.24 | 0.95 → 0.40 | 176 → 32 |
| Short change | 3.58 → 2.79 | 1.90 → 1.01 | 728 → 584 |
| Long repeat | 79.84 → 47.01 | 38.31 → 27.13 | 4,592 → 32 |
| Long change | 118.46 → 64.65 | 31.35 → 22.05 | 5,640 → 1,080 |

Allocation counts come from a separate JVM thread allocation counter.
They exclude building the inputs and do not measure Android heap usage.
The last post now retains its original strings and mapped action list
per key instead of one string copy. The benchmark excludes Android
extras extraction, picture encoding, link queueing and Mac delivery.

Both platforms compared 5,000 seeded events against the previous code,
excluding timestamps. Checks covered removal, action order, silent replay,
late pictures and redaction. A separate embedded NUL case previously
merged distinct title and text pairs. Comparing fields now forwards the
second change while still applying the same redaction rules.

### Android to Mac encrypted notification batches

Compare 0a7884d (joined signature), 74a7fdc (field comparison) and direct
Base64 encoding. The relay now hands off its newly encoded picture bytes
to the sender. After the session check, the sender quotes metadata with
JSONObject and encodes the raw image into the final UTF-8 frame. This
moves work off the relay thread. It also avoids escaping Base64 slashes.
The 96 KiB limit, redaction, image kind checks and Mac sanitizer remain.

Use a release DEX on a read-only API 37 emulator and an optimized Swift
receiver over adb reverse. Exercise the extracted signature and send
logic with eight forced silent posts per batch, each with one reply
action and 2,041 characters of Turkish text. For picture batches, supply
the same seeded 72,010-byte JPEG to each builder. The harness starts
after Android picture selection and compression. It deliberately bypasses
image deduplication to exercise eight picture payloads. Link and Session
send over an authenticated connection. The Mac checks the decoded fields,
compares image payloads, sanitizes each image and acknowledges each batch.
This excludes the Android listener delay, physical Wi-Fi, Mac history
storage and system banner delivery.

Two connections, 90 batches per workload each. Rotate all six orders,
discard the first 18 batches per workload and take the median of 24 per
version. All 2,880 messages passed. Times in ms per eight posts.

| Measurement | 0a7884d | 74a7fdc | Direct |
| --- | ---: | ---: | ---: |
| Text through acknowledgement, run 1 | 11.00 | 8.92 | 8.86 |
| Text through acknowledgement, run 2 | 6.87 | 7.81 | 7.33 |
| Pictures through acknowledgement, run 1 | 131.18 | 114.26 | 85.74 |
| Pictures through acknowledgement, run 2 | 71.88 | 73.79 | 58.72 |
| Pictures through enqueue only, run 1 | 10.95 | 9.82 | 0.14 |
| Pictures through enqueue only, run 2 | 5.13 | 5.50 | 0.14 |

The signature change alone gave no consistent round-trip improvement.
Direct encoding reduced picture batch plaintext from 810,784 to 802,504
bytes. Elapsed time through acknowledgement fell 20–25% from 74a7fdc.
Enqueue time excludes the sender's encoding, encryption and socket work.

### Repeated notification pictures on a Mac connection

Compare cc6f1e3 with a single notification image slot local to each
connection. A hit requires the same SHA-256 digest of the Base64 bytes
and the same kind. Misses still go through the full sanitizer. No source
bytes or metadata are cached. Re-encoding the 72,010-byte test JPEG
produced 167,469 bytes, so allow one sanitized result up to 192 KiB.
Larger valid results are returned without caching. The incoming 96 KiB
cap stays unchanged. Redaction, disabled sync on receipt, missing or
invalid pictures, a different message type or session end drop the slot.
Media buttons keep their separate two 96 KiB slots.

Use the encrypted harness above with the direct Android encoder only.
Eight distinct notification keys carry either one repeated JPEG or eight
different seeded 400 × 400 JPEGs. Clear the receiver slot at each batch
start, so even repeated batches include a full first decode. Compare each
cleaned result with the reference for that image. Two connections use
ABBA and BAAB order. Discard eight of 40 batches per workload per
connection. Medians in ms per eight messages, 16 batches per version.
All 1,280 results matched.

| Payloads | Mac image work, run 1 | Run 2 | Through acknowledgement, run 1 | Run 2 |
| --- | ---: | ---: | ---: | ---: |
| Repeated | 19.03 → 2.67 | 18.16 → 2.60 | 27.53 → 11.24 | 27.29 → 13.00 |
| Distinct | 19.70 → 19.60 | 18.84 → 18.52 | 28.65 → 28.41 | 28.63 → 29.72 |

With distinct pictures every hash adds work and one round-trip median
rose 3.8%. This test supplies images directly to the sender, bypassing
Android's per-key deduplication. It does not estimate how often different
keys share a picture in everyday use, or time disk storage or banners.

### Requested Android app icons through Mac acknowledgement

Compare cb07854 and direct PNG encoding on one read-only API 37 emulator.
IconProvider hands its fresh byte array to Link. The sender checks the
session before encoding the frame, quoting the package with JSONObject.
The Mac still requests each missing package separately and checks its source.

Use two connections over adb reverse. Send eight synthetic 128 × 128
transparent Android PNGs per batch, using gradients or seeded noise.
The Swift receiver verifies package order, type, size and PNG signature,
then returns the SHA-256 of the eight decoded files. All 2,880 messages
passed. Alternate ABBA and BAAB across connections, discard the first
eight of 60 batches per style and report the median of 26 per variant.
Times in ms from ready PNGs through acknowledgement. File sizes show
the first icon in each set.

| PNG bytes | Run 1 | Run 2 | Plaintext bytes per batch |
| ---: | ---: | ---: | ---: |
| 1,446 | 2.16 → 1.67 | 3.18 → 3.24 | 16,369 → 16,080 |
| 10,802 | 6.12 → 2.81 | 5.41 → 2.92 | 118,396 → 116,464 |
| 44,470 | 16.42 → 6.52 | 15.14 → 6.23 | 483,259 → 475,232 |

The smallest set had inconsistent results. For the middle set the caller
queued eight sends in 295 → 9 and 275 → 11 µs, excluding sender work.
No PackageManager lookup, rendering, compression, Mac disk cache or
display time is included. Already cached icons skip this path.

### Mac icon writes and main queue latency

Compare 7b5adf0 with one serial queue for atomic icon writes. Start the
write after the source and PNG checks. Build the NSImage on the main actor
while the write runs. The phone's next frame waits for both. Forget All
and Reset drain pending writes before deletion, so those actions can still
wait for disk I/O. The temporary directory harness stalled writes during
48 resets per run and checked same-package requests from two peers,
invalid inputs and byte-for-byte disk contents.

Use 24 files per local batch in ABBA order. Enqueue a main queue callback
immediately before each store and yield to the main queue after each call.
Upper medians of 14 batches per version after two warmups, twice. Batch
time excludes file readback. The callback is a scheduling probe, not FPS.

| PNG bytes | Callback delay (µs) | 24 stores (ms) |
| ---: | ---: | ---: |
| 68 | 152–155 → 46–47 | 4.02–4.15 → 3.51–3.66 |
| 54,058 | 212–216 → 94–95 | 5.45–5.59 → 4.17–4.23 |

Extend the encrypted app icon harness above with direct Android encoding
in both arms. Alternate the Mac receiver in ABBA then BAAB order. Store
each icon in an isolated directory and hash the file read back before
acknowledging each group of eight. All 2,880 files passed per experiment.
The utility queue experiment increased all six medians by 6–23% and was
discarded. The user-initiated queue gave the following medians in ms.

| First PNG bytes | Run 1 | Run 2 |
| ---: | ---: | ---: |
| 1,446 | 5.24 → 4.80 | 4.53 → 4.51 |
| 10,802 | 6.56 → 5.96 | 6.90 → 6.14 |
| 44,470 | 10.04 → 9.04 | 10.30 → 9.30 |

The smallest set was effectively tied in run 2. The harness rewrites
eight package paths to isolate receipt and storage. It excludes package
lookup, phone rendering, icon requests and final screen presentation.

### Mac clipboard preparation through Android receipt

Compare 1cf6a79 and ClipboardMessage. Keep the same 65,536 Character
prefix on the Mac. Count scalar starts in contiguous UTF-8 when that can
prove the string fits. For ASCII, count CRLF pairs when needed. Ambiguous
inputs use the original prefix. JSONEncoder was faster for ordinary
text, but slower for dense escapes (348 vs 86 µs for 12,000 copies of
"test" plus LF). For messages of at least 1,024 bytes, use the existing
JSONSerialization path above one escape per 32 bytes. Both encoders
perform all string quoting. The text benchmark at the top now runs
the production message builder.

Two authenticated Swift to Android API 37 connections over adb reverse
used ABBA and BAAB orders. Per case and connection discard eight of
40 messages, then take the median of 16 per version. Start with a fresh
Swift string, time clipping and encoding, send through Session and wait
for a test reply with SHA-256 of the Android UTF-8 text. The receiver
also checked message type and timestamp. All 480 final messages matched.
The harness excludes pasteboard polling, Android's separate UTF-16
limit, OS clipboard writes and physical Wi-Fi.

| Input | Preparation µs, run 1 | Run 2 | Through reply ms, run 1 | Run 2 |
| --- | ---: | ---: | ---: | ---: |
| 65,536 ASCII | 90 → 58 | 91 → 48 | 2.25 → 2.40 | 3.13 → 3.03 |
| 7,200 copies of İstanbul plus space | 478 → 74 | 493 → 79 | 3.28 → 3.46 | 4.18 → 3.15 |
| 32,768 emoji | 1,271 → 145 | 1,134 → 143 | 6.53 → 5.87 | 4.48 → 3.86 |
| 8,192 joined emoji | 1,142 → 135 | 1,054 → 121 | 6.08 → 5.99 | 4.35 → 3.10 |
| 85,000 dotted capital I | 915 → 616 | 951 → 623 | 5.30 → 5.48 | 3.83 → 3.38 |
| 30,000 copies of a plus CRLF | 396 → 204 | 393 → 195 | 6.08 → 5.15 | 5.12 → 5.67 |

Preparation improved in both runs. Round-trip changes varied, including
a 0.55 ms increase for CRLF in run 2. The first candidate without CRLF
pair counting regressed on that input in both preparation runs.

### Android incoming clipboard notification

Compare 523be39 and taking 120 UTF-16 units before looking for the first
line. The clipboard history still keeps its full first line. An explicit
character loop on the full line was slower (280 → 580 and 317 → 667 µs
for 65,536 dotted capital I characters) and was discarded.

An isolated API 37 debug activity ran both notification builders with
synthetic inputs, stopping before notify. No real clipboard access.
Measure the text expression alone (20 calls per batch) and construction
including PendingIntent and the private and public notifications (three
calls per batch). ABBA order, median of 21 batches per version after
seven warmups. Two launches in µs. The builder includes system calls
whose times varied widely.

| Input | Preview 1 | Preview 2 | Builder 1 | Builder 2 |
| --- | ---: | ---: | ---: | ---: |
| Short | 3.16 → 3.15 | 0.77 → 0.75 | 237 → 624 | 481 → 147 |
| Short first line then 64,000 characters | 2.70 → 2.68 | 0.82 → 1.07 | 433 → 569 | 1,850 → 1,260 |
| 65,536 dotted capital I characters | 331 → 1.33 | 313 → 1.36 | 4,041 → 2,564 | 482 → 196 |
| 60,000 ASCII characters then CRLF | 454 → 1.37 | 348 → 1.25 | 1,342 → 953 | 1,405 → 520 |

The short cases showed no consistent benefit. Both variants retained
the original 400-unit expanded text, private visibility, paste action
and public version without the clipboard text. These checks inspect
notification fields and exclude actual lock screen rendering.
A separate JVM comparison matched all 3,192 cases across prefix lengths
0–130, 400 and 65,530, two scripts and 12 suffixes including CRLF,
Unicode line separators, combining marks and joined emoji.

### Android clipboard through Mac pong

Compare ec627b9 and the typed clipboard on an API 37 emulator using
release DEX. Clip to the same UTF-16 limit and capture the timestamp
once. Use the platform JSON encoder for control characters, quotes and
backslashes. Keep the copy and its ping in one queue task on the selected
session. They still use separate encrypted frames. On reconnect the same
key and age checks apply.

Alternate ABBA and BAAB over two connections using adb reverse.
Per input and connection take the upper median of 40 standalone builder
and UTF-8 encoding samples per version after eight warmups. Then time
40 sends per version after eight warmups through the encrypted pong.
The Swift receiver checked message type, timestamp presence, sensitive
marker and ping order and returned the SHA-256 of the clipped text with
its pong. All 1,344 final copies matched. No OS pasteboard, notification
or history storage is timed.

| Input | Encode µs, run 1 | Run 2 | Through pong ms, run 1 | Run 2 |
| --- | ---: | ---: | ---: | ---: |
| Merhaba | 0.79 → 0.42 | 0.96 → 0.50 | 1.23 → 1.11 | 1.42 → 1.48 |
| 65,536 ASCII | 334 → 85 | 407 → 178 | 2.72 → 2.17 | 3.15 → 2.40 |
| 7,200 copies of İstanbul plus space | 589 → 167 | 761 → 176 | 7.27 → 6.51 | 8.51 → 7.22 |
| 32,768 emoji | 631 → 190 | 723 → 173 | 8.18 → 7.01 | 8.02 → 7.92 |
| 21,845 copies of A plus CRLF | 748 → 654 | 923 → 757 | 3.51 → 2.99 | 4.31 → 5.00 |
| 32,768 copies of a plus slash | 561 → 76 | 550 → 81 | 2.77 → 1.86 | 3.25 → 2.80 |
| 20,000 quote, backslash and LF triples | 903 → 1,306 | 753 → 652 | 3.12 → 2.81 | 3.49 → 2.96 |

Short and CRLF round trips varied. Dense escapes did not consistently
improve encoding. A trial copying JSONObject.quote output into a second
builder slowed both dense escape cases and was dropped.

Separate in-memory sessions on API 37 verified a pending copy retried
with its timestamp only on the same key. A changed key or prior pong
suppressed replay. An isolated APK called ClipboardBridge.sendText
with synthetic ClipDescriptions. With protection enabled no sensitive
copy left the bridge. With protection off it kept the marker and stayed
out of history. Disabling sync suppressed sends. Blocking the sender
during a peer switch yielded only a hello on each output. The activity
ran twice and checked decrypted frames without reading the system clipboard.

### Android system state changes

Compare 9bc5cbf with comparing the ringer, levels, maxima, permission
and debugging flag before building JSON. Keep the last state only after
a successful enqueue and reset it on connection. The existing settings
and ringer observers still control when Android reads the values.

A temporary debug APK on a read-only API 37 emulator captured the outgoing
JSON instead of sending it. A 1,000-event trace matched send counts and
serialized output, including failed enqueues and resets. Both versions
retried a failed update and sent the initial state again on reconnect.
Times in µs per report, ABBA order, median of 21 batches per variant
after 11 warmups. Each row shows two activity launches.

| Workload | Calls per batch | First | Second |
| --- | ---: | ---: | ---: |
| Duplicate synthetic state | 100 | 37.21 → 6.47 | 67.72 → 1.67 |
| Changing synthetic state including serialization | 30 | 57.34 → 18.08 | 16.80 → 10.81 |
| Unchanged with actual Android service reads | 5 | 1,139 → 439 | 74 → 55 |

The last row includes system service latency and varied substantially
with emulator warmup. No settings were changed on the device.

A separate release DEX exercised both comparisons with Link and Session
over adb reverse. Use 24 synthetic changes per batch, either once each
or with four duplicates after each change. The Swift receiver checked
every field, including the production stream parser, in order before
acknowledging each batch. All 5,760 messages passed. Each batch had
3,980 plaintext bytes on both paths. Alternate ABBA then BAAB across
connections, discard eight of 60 batches and take medians of 26 per arm.
Times in ms exclude reading Android settings and updating the Mac UI.

| Reports | Enqueue 1 | Enqueue 2 | Through reply 1 | Through reply 2 |
| ---: | ---: | ---: | ---: | ---: |
| 24 | 0.142 → 0.059 | 0.123 → 0.049 | 3.26 → 3.03 | 2.55 → 2.62 |
| 120 | 0.589 → 0.075 | 0.438 → 0.067 | 2.79 → 2.46 | 3.33 → 2.90 |

Round-trip gains were consistent only with repeated values. A batch
of distinct changes took 0.07 ms longer on the second connection.

### Volume changes in the running Mac UI

Compare 9633b02 with a separate observable controls object per connected
device. SwiftUI tracks reads on the device card. Copies of DeviceState
for the same session share the controls reference. A newly created entry
starts with no sound state. Device list subscribers such as Messages
still see connections, capabilities and names.

Use isolated release demos with two phones, the long and many notification
fixtures, and a temporary home per launch. Alternate ABBA with notification
history open and AB with the phone page open. Start after 1.6 seconds.
Drive levels 1 through 15 then 0 at 65 ms intervals on the selected phone,
then on the other device. Repeat 0 on the selected phone 16 times.
Count SwiftUI body evaluations per phase. All six launches agreed.

| 16 changes | MenuPanel | DeviceList | PhoneControls, panel only | PhoneControls, panel and phone page |
| --- | ---: | ---: | ---: | ---: |
| Selected phone | 16 → 0 | 16 → 0 | 16 → 16 | 32 → 32 |
| Other device | 16 → 0 | 16 → 0 | 0 → 0 | 0 → 0 |
| Identical values | 0 → 0 | 0 → 0 | 0 → 0 | 0 → 0 |

The history list had zero evaluations during all three phases in both
versions. All visible controls read every expected level in order.
Switching to the tablet showed 11, removing it restored 0 and re-adding
its ID did not restore stale sound data. Each panel finished at 330 × 969
points. These counts exclude rendering, radio latency and system banners.
The temporary bundles reported notification authorization unavailable.

### Playback changes in the running Mac UI

Compare 01aa406 with playback on the same per-session observable object
as volume. Repeat the volume experiment with 16 alternate pause/play
reports per device and 16 identical reports. Count SwiftUI body evaluations
in six release demos. These probes used the default SwiftPM linker (SDK
stamp 14.0), so use the native build from build.sh for visual acceptance.

| 16 changes | MenuPanel | DeviceList | NowPlaying, panel only | NowPlaying, panel and phone page |
| --- | ---: | ---: | ---: | ---: |
| Selected phone | 16 → 0 | 16 → 0 | 16 → 16 | 32 → 32 |
| Other device | 16 → 0 | 16 → 0 | 0 → 0 | 0 → 0 |
| Identical values | 0 → 0 | 0 → 0 | 0 → 0 | 0 → 0 |

An initial run changed focus early. Isolate demo windows from mouse
input, assert focus per phase and use an in-memory media preference
because the demo ignores writes. All six runs agreed on the sequence of
playback states, action counts, track replacement, late art, stop/resume,
disabling and enabling with a changed track, device switch and removal.
Reconnection started without stale media. History evaluations stayed at
zero and panels ended at 330 × 969 pt. These are update counts only.
Notification authorization was unavailable in the temporary bundles.

### Keeping playback and sound in the device card

On b753310, tested moving the reads of Controls into a smaller SwiftUI
view. Native release builds (SDK 27.2), temporary homes, one dark demo
panel. An initial launch gained a second panel mid-run. Removed the
menu extra's content in both test hosts to keep a single measured copy.
Alternate play/pause 48 times, then send volume 0 through 15 three times,
75 ms apart. Six launches in ABBAAB order reproduced every value and
the same panel heights with both controls, either one or neither. Verified
cover changes, hiding media, re-enabling with a new track, switching
devices and updating the hidden phone. The preference was in memory.

Header and action grid evaluations each fell from 48 to zero per phase.
The player still requested two template icons per toggle. Process CPU
medians in ms rose from 781.4 to 876.4 for playback and 265.2 to 276.7
for volume, with substantial variation between launches.

A second probe switched implementations inside one process, on the menu
then PhonePage. Each round used 16 playback and 16 volume changes at
60 ms intervals. Discard the first round per variant per surface, then
take four medians per implementation across the two surfaces and phases.
All values arrived in order. Switching to the candidate produced one
extra header and grid evaluation on the first playback update.

| Process CPU ms per 16 reports | Existing | Candidate |
| --- | ---: | ---: |
| Menu playback | 167.37 | 166.44 |
| Menu volume | 106.44 | 105.60 |
| Phone page playback | 167.44 | 165.76 |
| Phone page volume | 98.77 | 100.89 |

Discarded the split. Fewer view evaluations gave no consistent CPU
improvement. Neither probe measures latency from a physical phone.

### Android playback position callbacks

Compare fa3622a with MediaBridge retaining a snapshot of state, action
mask and ordered button IDs/icons only on change. The previous filter
formatted every button as a string and created a list and Triple before
rejecting a position tick. The snapshot holds no PlaybackState or extras.

API 37 read-only emulator, D8 release, one process per run. Extract the
two Kotlin callback filters unchanged apart from returning the scheduling
decision. Cycle over 128 prebuilt Android PlaybackState objects for 4,096
callbacks per batch. Use 48 batches in ABBA order, discard 16, take the
upper median per arm, then the median across three processes. The queue
probe includes removing the previous Runnable and posting its replacement
on an Android HandlerThread with the same 300 ms delay. The burst runs
on that thread, so scheduled work cannot run during the timed section.
Allocation estimates use ART's process-wide bytes-allocated counter,
integer bytes per callback in the standalone filter probe.

| Workload | Filter ms | Bytes/call | Including queue ms | Schedule decisions |
| --- | ---: | ---: | ---: | ---: |
| No buttons | 0.137 → 0.041 | 96 → 0 | 0.187 → 0.046 | 1 |
| Two stable buttons | 0.849 → 0.046 | 312 → 0 | 0.770 → 0.037 | 1 |
| Eight stable buttons | 2.637 → 0.087 | 872 → 0 | 2.256 → 0.087 | 1 |
| Change every 16 callbacks | 0.743 → 0.047 | 304 → 8 | 0.775 → 0.072 | 256 |
| Last icon changes every time | 0.679 → 0.175 | 304 → 136 | 1.119 → 0.691 | 4,096 |
| Play/pause every time | 0.768 → 0.170 | 304 → 136 | 1.073 → 0.705 | 4,096 |

The two probes are timed independently. A zero byte result includes
rounding and amortizes the initial snapshot. All decisions matched for
20,000 seeded inputs per run. Additional checks covered ID and order,
third-button changes, label-only updates, high mask bits, null states,
reset and mutation of the source list. The queue delivered one final
callback after coalescing. These times exclude Binder, state construction,
the delay itself, reporting, transport and Mac rendering.

### Android custom playback icons on a cache miss

Compare 9331361 with scanning each row up to its first visible pixel
and then from the right only as far as the current right bound. Keep
the original alpha > 8 rule. If the crop already spans the full drawing,
skip the second 144 × 144 ARGB bitmap (81 KiB of pixel storage). A raw
buffer variant improved some crops but regressed empty icon preparation,
so the retained implementation uses getPixels.

On a read-only API 37 emulator run the old and new Kotlin methods with
D8 release. Supply preloaded BitmapDrawables in place of package lookup.
For each input and stage run 48 batches in ABBA order, discard 16 and
take the upper median of 16 batches per implementation. Report the median
of three process medians in µs per icon. Bounds batches use 64 calls on
a prebuilt bitmap. Preparation batches use 16 calls, including Canvas
drawing, bounds, centering, scaling to 48 × 48, PNG and Base64 where
there is a glyph. Each stage improved in all three processes.

| 144 × 144 input | Bounds µs | Preparation µs |
| --- | ---: | ---: |
| Full square | 49.62 → 27.04 | 187.37 → 138.49 |
| Antialiased heart | 47.53 → 34.45 | 239.29 → 231.10 |
| Centered 48 px circle | 48.82 → 37.46 | 220.15 → 211.64 |
| Three dots | 47.25 → 39.01 | 173.65 → 164.16 |
| Opposite corners at alpha 8 and 9 | 46.19 → 38.17 | 151.41 → 142.59 |
| Transparent | 46.81 → 37.74 | 86.53 → 76.79 |

Compare rectangles on 2,048 seeded random bitmaps with dimensions 1–144
and varied transparency. Compare the exact Base64 result or null on
every eighth bitmap, the six fixtures and 128 additional colored images
with visible opposite corners. All matched. Results exclude cache hits,
resource lookup, network transfer and presentation on the Mac.

### Android track artwork

Compare 6db2bfb with a single filtered draw for opaque sRGB ARGB_8888
covers at the target density. Keep the two draws for other inputs.
Drawing directly for every format changed 8 of 160 test outputs, all
RGB_565. Reuse the JPEG buffer when quality 70 exceeds 32 KiB and
encode its written prefix directly. An initial 8 KiB buffer increased
allocation for small covers and was dropped.

API 37 read-only emulator, D8 release, extracted artwork methods and the
production fit function. Time metadata lookup through Base64 on prebuilt
MediaMetadata, six calls per batch. ABBA order for 48 batches, discard
16 and use the upper median of 16 per version. Take medians across seven
processes, including four added to investigate the alpha result. Times
are µs per cover. ART bytes allocated per call are approximate process
counters and exclude native pixel storage.

| Cover | Time µs | Allocated bytes | Faster runs |
| --- | ---: | ---: | ---: |
| 128 × 127 opaque | 123.5 → 103.6 | 29,354 → 27,989 | 7/7 |
| 1024 × 1024 opaque | 448.3 → 351.9 | 70,997 → 61,440 | 6/7 |
| 768 × 512 random alpha | 482.8 → 492.2 | 206,848 → 187,050 | 4/7 |
| 637 × 891 opaque | 335.2 → 288.0 | 57,344 → 57,344 | 7/7 |
| 256 × 256 noise, retry | 1,261.4 → 1,178.7 | 434,176 → 290,133 | 7/7 |
| 432 × 432 transparent | 409.3 → 409.8 | 16,384 → 16,384 | 3/7 |

No consistent time gain on transparency. Exact Base64 or null matched
on 400 seeded inputs varying dimensions, density, alpha, RGB_565 and
all three metadata keys, plus hardware, Display P3, RGBA_F16, recycled
and missing sources. Verified white output for fully transparent art,
the 256 px edge limit and exact quality-40 output for the oversize
first pass. These times exclude player callbacks, transport and Mac UI.

### Android artwork through encrypted Mac acknowledgement

Compare 31786cf with handing the sender an owned JPEG byte array.
This trades the previous buffer-prefix encoding for one bounded copy.
After the session check the sender encodes Base64 directly into the
final UTF-8 frame. All metadata and custom actions still pass through
JSONObject. The 32 KiB JPEG cap, retry and track comparison are unchanged.

Read-only API 37 emulator, D8 release, adb reverse to an optimized
loopback-only Swift receiver with pinned test keys. Use the extracted
artwork functions and real Media, Link and Session implementations.
Change the title on every frame. The receiver checks title sequence,
artist, playback status and identical JPEG payloads per fixture, then
runs NotificationImage.sanitize before sending an encrypted acknowledgement.
Three connections, 100 updates per workload per connection in ABBA order.
Discard 20 per workload and take the upper median of 40 per version,
then the median across connections. All 900 frames passed. Preparation
ends before enqueue. Round trip includes preparation. Times in ms.

| Cover | Android preparation | Through Mac acknowledgement | Time reduction by connection |
| --- | ---: | ---: | ---: |
| 1024 × 1024 opaque | 0.726 → 0.688 | 3.311 → 3.132 | 3.6%, 8.7%, 5.4% |
| 768 × 512 random alpha | 0.865 → 0.814 | 4.291 → 3.675 | 11.8%, 14.4%, 13.5% |
| 256 × 256 noise, retry | 1.768 → 1.641 | 6.712 → 5.923 | 11.7%, 11.8%, 11.9% |

A separate 300-frame pilot compared 6db2bfb with 31786cf using the old
JSON path. Round trips were 10.47 → 8.53, 12.56 → 12.66 and 9.75 → 9.76
ms respectively. Compare within a connection only. Measurements exclude
the player callback, 300 ms coalescing delay, physical Wi-Fi and SwiftUI.

## 2026-12-24

### Pages of the Mac window

An optimized build with the demo's data, before and after flattening the lists. Main thread time in ms
from the click to the drawn page, the lowest and highest of the runs. Other pages moved within the noise.

| Page or action | Before | After |
| --- | ---: | ---: |
| Contacts | 57-72 | 24 |
| Recent calls | 76-86 | 42 |
| Calls, first opening | 123-127 | 90-103 |
| Scrolling the calls | 430-484 | 331-345 |

Opening the Sound section took about 7% fewer busy samples on the main thread (1866 → 1740).

### Continuous corners on Android

The same scroll through Settings on the API 37 emulator, debug build compiled with `speed`, quarter circles
against the continuous corner, two runs each in turn. The median frame took 17-20 ms with either, and the
share of late frames varied more between two runs of one build (2-17%) than between the two shapes.
