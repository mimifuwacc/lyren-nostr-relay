# Lyren Nostr Relay

A Nostr relay implemented in Lyren.

## Run

Install the Lyren toolchain and run:

```sh
lyr run relay.lyr
```

The relay listens on `127.0.0.1:8080` by default.
The cryptographic helpers use `openssl` and `xxd` from `PATH`.

## Protocol support

The executable serves NIP-11 relay information over HTTP. The `crypto.lyr` and
`protocol.lyr` modules implement NIP-01 event ID and BIP-340 signature validation.
WebSocket framing, command routing, subscriptions, and event storage remain to be
integrated, so the executable is not yet a NIP-01 relay.
