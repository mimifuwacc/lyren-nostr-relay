# Lyren Nostr Relay

A Nostr relay implementation in Lyren.

## Run

Install the Lyren toolchain, then run the `relay` binary target:

```sh
lyr run --bin relay
```

The server listens on `127.0.0.1:8080`. Event ID and BIP-340 verification use
`openssl` and `xxd` from `PATH`.

## Protocol support

The server returns NIP-11 relay information when the request accepts
`application/nostr+json`, responds to CORS preflight requests, and performs the
WebSocket HTTP upgrade handshake. The `crypto.lyr` and `protocol.lyr` modules
parse, canonicalize, and verify NIP-01 events. WebSocket frame handling, NIP-01
command routing, subscriptions, and persistent event storage are still in progress.
