# Remote connection implementation plan

- Add failing JVM and Swift tests for numeric address filtering, endpoint priority, the encrypted `mac_addresses` payload, and knock source ranges. Use the same sample addresses and port in both suites.
- Publish the listener port and usable interface addresses from macOS after the admitted hello and on address changes. Keep `listenerPort`, Bonjour and the handshake. Allow shared IPv4 space at the existing inbound source check alongside private IPv4 and IPv6 ULA.
- Store authenticated announcements and the optional override per pinned Mac on Android. Keep the last successful endpoint on transient failure. Try the override, eligible last endpoint, then remembered addresses. Retain Bonjour for discovery and use Android's VPN route when applicable. Reuse the existing wake events, rate limits and backoff.
- Add the Android Advanced address dialog and Help section, the copyable endpoint list in macOS Phones, and both translations. Update protocol and energy notes, README and guides. Inspect the landing sources separately since they live on their own branch.
- Run both unit suites, Android debug and release builds, the macOS packaging and localization checks, and both wire verification scripts. Exercise the non-mDNS path only on emulator-5554 with an isolated Mac instance if available, and record screenshots and verification gaps.
