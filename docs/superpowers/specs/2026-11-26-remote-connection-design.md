# Connecting over Tailscale and similar VPNs

Date: 2026-11-26. Status: approved by the owner ("tailscale otomatik olsun, IP'yi AndroMac anlasın").

## Intent

AndroMac stops being "same Wi-Fi only". When the phone and the Mac are on different networks but
both run Tailscale (or any VPN that gives each device a reachable IP: ZeroTier, WireGuard, Nebula),
they still connect, with no typing. Next release ships it.

## How it works today (what blocks it)

- The Mac's `NWListener` already listens on every interface; a Tailscale address can reach it.
- The phone finds the Mac only through Bonjour/mDNS, which does not cross a VPN.
- The Mac's port is a saved "preferred" port, random on first run.
- The phone accepts the Mac's UDP knock only from `isSiteLocalAddress` (Tailscale's `100.64.0.0/10`
  is not site-local).
- One failed dial to `last_endpoint` clears it.
- Copy everywhere says "local network only".

## Design (option A: automatic, manual override)

1. **Mac announces its addresses.** After the handshake, and again when its interfaces change, the
   Mac sends a new encrypted message listing its reachable addresses and its listener port:
   all non-loopback, non-link-local IPv4/IPv6 of up interfaces, VPN/overlay ones included
   (Tailscale `100.64.0.0/10` and `fd7a:115c:a1e0::/48`, any `utun*`). Document it in
   `docs/PROTOCOL.md`; old phones ignore unknown message types (check this holds).
2. **Phone remembers them per Mac** (new pref key next to the saved Mac, no rename of existing
   keys). When mDNS does not find the paired Mac (service start, network change, user taps
   Connect), it dials `last_endpoint`, then the remembered addresses, last-success first.
   Remembered addresses are not deleted on one failure; they are replaced by the next announcement.
3. **Port stays fixed** once chosen (already persisted); the Mac shows it.
4. **Knock** accepted from site-local, CGNAT `100.64.0.0/10` and IPv6 ULA `fc00::/7`; rate limit
   unchanged.
5. **Manual override**: phone Settings › Advanced › "Mac address" (IP or MagicDNS/hostname, optional
   `:port`); Mac Settings › Phones shows "Reach this Mac at" with its addresses and port (copyable).
6. **Energy**: no new periodic timer on the phone. Dials happen only on the existing triggers
   (service start, connectivity change, explicit connect, knock) with the existing backoff.
7. **Security unchanged**: the pinned-key handshake protects any network; no port forwarding or
   public exposure is suggested anywhere.
8. **Copy**: README EN/TR, `PRODUCT.md`, onboarding/help strings, landing (EN/TR, FAQ + JSON-LD):
   "No cloud and no account. Works on your Wi-Fi, or anywhere through your own VPN such as
   Tailscale." Help screen gets a short "Away from home" section.

## Non-goals

Relays, NAT traversal of our own, public internet exposure, a Tailscale SDK or calling the
`tailscale` CLI.

## Verification

Unit tests for the address filter/ordering and the new message (both platforms, plus the shared
vectors if the message is part of them); `verify-crypto.sh`, `verify-handshake.sh`; emulator test
of the non-mDNS path: phone dials the Mac's announced LAN address with mDNS unavailable (the
emulator cannot see mDNS, which is exactly this case). A real Tailscale run is reported as not done
unless both devices have Tailscale.
