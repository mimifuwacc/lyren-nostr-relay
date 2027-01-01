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

The initial milestone serves NIP-11 relay information over HTTP. NIP-01 WebSocket
commands, event validation, subscriptions, and persistence are still being implemented.
