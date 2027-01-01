# Lyren Nostr Relay

A Nostr relay implementation in Lyren.

## Run

Install the Lyren toolchain and build the relay package:

```sh
lyr build //package:relay
lyr run --bin relay
```

The server listens on `127.0.0.1:8080`. Event ID and BIP-340 verification use
`openssl` and `xxd` from `PATH`. Accepted events are appended to
`.work/relay-events.jsonl` in the working directory.

## Protocol support

The server serves NIP-11 relay information, responds to CORS preflight
requests, upgrades WebSocket connections, and handles NIP-01 `EVENT`, `REQ`,
and `CLOSE` messages. Published events are parsed, checked against their
canonical NIP-01 event ID, verified with BIP-340, and persisted before an
`OK` response is sent. `REQ` currently accepts only an empty filter object and
replays persisted events before sending `EOSE`.

The relay is still being expanded. NIP-01 filter matching, subscription
cancellation, concurrent clients, and broader WebSocket control-frame support
remain incomplete.
