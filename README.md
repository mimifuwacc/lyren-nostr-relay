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
`.data/relay-events.jsonl` in the working directory.

## Protocol support

The server serves NIP-11 relay information, responds to CORS preflight
requests, upgrades WebSocket connections, and handles NIP-01 `EVENT`, `REQ`,
and `CLOSE` messages. Published events are parsed, checked against their
canonical NIP-01 event ID, verified with BIP-340, and persisted before an
`OK` response is sent. `REQ` supports one filter object with `ids`, `authors`, `kinds`, `since`,
`until`, and `limit`, then replays matching persisted events before
sending `EOSE`. Filters combine their fields with AND semantics, and values
within an array match with OR semantics.

The relay is still being expanded. Multiple filter objects in one `REQ`, live
subscription updates and cancellation, concurrent clients, and full WebSocket
control-frame handling remain incomplete.
