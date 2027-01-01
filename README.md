# Lyren Nostr Relay

A Nostr relay implementation in Lyren.

## Source layout

`relay.lyr` owns the listener, HTTP and WebSocket flow. `protocol.lyr` parses
and validates events, `crypto.lyr` handles hashes and dispatches BIP-340 checks,
`filters.lyr` evaluates NIP-01 filters, and `storage.lyr` handles the
append-only event log. The package graph is declared in `.config.lyr`.
The `subscriptions.lyr` module filters stored events and writes WebSocket
subscription frames.

## Build and run

Enter the pinned Nix development environment with `nix develop`, or install
direnv and run `direnv allow` once to activate it when entering the directory.
The shell provides Lyren, OpenSSL, `xxd`, and a small
`nostr-crypto-verify` helper built against libsecp256k1.

Check the relay source:

```sh
lyr check relay.lyr
```

The package build and run commands are:

```sh
lyr build //package:relay
lyr run --bin relay
```

The package builds and runs with these commands.

The server listens on `127.0.0.1:8080` and accepts up to four concurrent
connections. Event ID hashing and WebSocket accept digests use `openssl`;
signature verification uses libsecp256k1 through the Nix-built helper.
Hexadecimal input handling uses `xxd`, and event storage uses `lockf`. These
tools must be on `PATH`.
Accepted events are appended to `.data/relay-events.jsonl` in the working
directory.

## Protocol support

The server serves NIP-11 relay information, responds to CORS preflight
requests, upgrades WebSocket connections, and handles NIP-01 `EVENT`, `REQ`,
and `CLOSE` messages. It checks event IDs against the canonical NIP-01
serialization, verifies BIP-340 signatures, and persists accepted events
before sending `OK`. Duplicate persistent events are acknowledged without
being appended again. Rejected events with a readable event ID receive an
`OK` response with `false` and a rejection reason.

`REQ` accepts one or more filter objects. It supports `ids`, `authors`,
`kinds`, `since`, `until`, every single-letter tag filter (`#a` through `#z`
and uppercase letters), and `limit`. `ids` and `authors` values may be
prefixes. Fields within each filter use AND semantics, array values use OR
semantics, and multiple filter objects use OR
semantics. Results are ordered newest first, with event ID as the tie-breaker.
Replaceable events are reduced to the latest event per replacement key, and
ephemeral events are acknowledged without being persisted. Matching persisted
events are sent before `EOSE`.

WebSocket Ping frames receive Pong replies, and Close frames are echoed before
the connection ends. Live subscription updates after `EOSE`, effective
subscription cancellation, fragmented frames, and non-IPv4 listener
configuration remain incomplete.
