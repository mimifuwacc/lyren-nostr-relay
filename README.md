# Lyren Nostr Relay

A Nostr relay implementation in Lyren.

## Build and run

Install the Lyren toolchain and build the relay package:

```sh
lyr build //package:relay
lyr run --bin relay
```

The server listens on `127.0.0.1:8080` and accepts up to four concurrent
connections. Event ID hashing and WebSocket accept digests use `openssl`;
hexadecimal input handling also uses `xxd`, and `lockf`. These tools must be on `PATH`.
Accepted events are appended to `.data/relay-events.jsonl` in the working
directory.

## Protocol support

The server serves NIP-11 relay information, responds to CORS preflight
requests, upgrades WebSocket connections, and handles NIP-01 `EVENT`, `REQ`,
and `CLOSE` messages. It checks event IDs against the canonical NIP-01
serialization, verifies BIP-340 signatures, and persists accepted events
before sending `OK`. Rejected events with a readable event ID receive an `OK`
response with `false` and a rejection reason.

`REQ` accepts one or more filter objects. It supports `ids`, `authors`,
`kinds`, `since`, `until`, `#e`, `#p`, and `limit`. Fields within each filter
use AND semantics, array values use OR semantics, and multiple filter objects
use OR semantics. Matching persisted events are sent before `EOSE`.

WebSocket Ping frames receive Pong replies, and Close frames are echoed before
the connection ends. Live subscription updates after `EOSE`, subscription
cancellation state, frame fragmentation, and non-IPv4 listener configuration
remain incomplete.
