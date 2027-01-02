# Lyren Nostr Relay

A Nostr relay implemented in Lyren.

## Source layout

- `src/relay/relay.lyr` owns the listener and HTTP routing.
- `src/relay/event_ingest.lyr` validates, acknowledges, persists, and publishes NIP-01 events, including NIP-09 deletion requests.
- `src/relay/subscriptions.lyr` manages per-connection REQ/CLOSE subscriptions and historical/live delivery.
- `src/relay/websocket_connection.lyr` owns WebSocket session lifecycle, frame assembly, and the serialized writer.
- `src/relay/commands.lyr` reads WebSocket command names from JSON arrays.
- `src/relay/http_headers.lyr` reads HTTP headers without case-sensitive field-name assumptions.
- `src/relay/websocket_handshake.lyr` validates HTTP/1.1 WebSocket opening handshakes.
- `src/relay/info.lyr` defines the NIP-11 relay information document.
- `src/relay/event_log.lyr` reads stored events independently of event verification.
- `src/relay/websocket_payload.lyr` preserves binary WebSocket control payloads across text channels.
- `src/relay/websocket_frames.lyr` reads and validates masked client frames.
- `src/relay/websocket_output.lyr` writes HTTP responses and WebSocket frames.
- `src/nostr/` contains pure event parsing, filtering, storage, and NIP-09 deletion matching logic.
- `src/crypto/` contains pure Lyren SHA-1, SHA-256, and BIP-340 verification.
- `tests/crypto.lyr` checks digest known answers and all official BIP-340
  verification vectors (0–14).
- `tests/commands.lyr` checks NIP-01 command parsing, including legal whitespace.
- `tests/deletion.lyr` checks NIP-09 deletion authorization and addressable-event timestamps.
- `tests/protocol.lyr` checks signed event verification with UTF-8 and escaped content, malformed event rejection, and RFC 6455 client keys.
- `tests/websocket_payload.lyr` checks binary-safe control payload round trips and malformed input.
- `tests/http_headers.lyr` checks bounded HTTP header reads.
- `tests/websocket_handshake.lyr` checks valid and malformed WebSocket opening handshakes.
- `tests/websocket_frames.lyr` checks payload limits, buffered bytes, and exact outgoing length headers.
- `.config.lyr` declares the package graph.

## Build and run

Enter the pinned Nix development environment with `nix develop`, or install
`direnv` and run `direnv allow` once. The shell provides the pinned Lyren
compiler and standard library.

```sh
lyr build //package:relay
lyr run --bin relay
lyr test //package:crypto_vectors
```

The relay listens on `127.0.0.1:8080`. Accepted events are appended to
`.data/relay-events.jsonl` in the working directory. Deletion requests remain
in this log as tombstones; matching events are hidden from initial queries and
cannot be reintroduced later. The log retains the original event bytes, so
deletion requests stop serving events rather than erasing them from disk.

The event log is append-only and uses Lyren's `env.std.fs` API. Malformed JSONL
records are skipped when the log is read.

## Recorded WebSocket checks

These host replays exercise a short masked frame arriving in separate reads, a valid
64-bit length header reaching its payload read, an oversized 64-bit length returning
Close status 1009, an 18-byte masked payload spanning four-byte unmask batches plus a
tail, and a WebSocket frame split between the HTTP Upgrade read and later TCP reads.
The non-minimal 16-bit payload length encoding, unmasked frames, and nonzero RSV
bits are rejected with Close status 1002. Outgoing frame headers are checked at
the 125/126 and 65,535/65,536 byte boundaries.

```sh
lyr exec --dialect full --host tests/replays/websocket_short_frame.run tests/replays/websocket_short_frame.lyr
lyr exec --dialect full --host tests/replays/websocket_64bit_header.run tests/replays/websocket_64bit_header.lyr
lyr exec --dialect full --host tests/replays/websocket_oversized_64bit_header.run tests/replays/websocket_oversized_64bit_header.lyr
lyr exec --dialect full --host tests/replays/websocket_mask_batches.run tests/replays/websocket_mask_batches.lyr
lyr exec --dialect full --host tests/replays/websocket_buffered_upgrade.run tests/replays/websocket_buffered_upgrade.lyr
lyr exec --dialect full --host tests/replays/websocket_nonminimal_length.run tests/replays/websocket_nonminimal_length.lyr
lyr exec --dialect full --host tests/replays/websocket_protocol_errors.run tests/replays/websocket_protocol_errors.lyr
```

## Protocol support

The server reads at most 8 KiB of HTTP request headers and returns `431` when
the header terminator does not arrive within that limit. It serves NIP-11 relay
information with its project homepage, supported NIPs, and the enforced message
and subscription ID limits. It responds to CORS preflight
requests, upgrades WebSocket connections, and handles NIP-01 `EVENT`, `REQ`,
and `CLOSE` messages. WebSocket requests require a nonempty `GET` target and one
`Host`, `Sec-WebSocket-Version`, and `Sec-WebSocket-Key` field. The host
value rejects whitespace, control characters, and path separators. The key must
decode to the required 16-byte nonce per
[RFC 6455](https://www.rfc-editor.org/rfc/rfc6455.html#section-4.2.1). Duplicate
`Host` fields are rejected per
[RFC 9112](https://www.rfc-editor.org/rfc/rfc9112.html#section-3.2.2). It checks
event IDs against the canonical NIP-01 serialization, verifies BIP-340
signatures, rejects duplicate standard event
fields, and reads identifiers and numeric metadata only from top-level JSON
members. JSON escapes in identifier names and values are decoded before ID
validation and `OK` replies; only 64-character lowercase hexadecimal IDs can
enter an `OK` response. It persists accepted events
before sending `OK`. Duplicate persistent events are acknowledged without
being appended again. Rejected events with a readable event ID receive an
`OK` response with `false` and a rejection reason.

Kind 5 deletion requests must contain a valid `e` or `a` reference, and are stored
and published. The relay stops serving referenced events only when the event
author matches the request author. Addressable and replaceable `a` references
apply through the deletion request's timestamp, and stored deletion requests
prevent matching events from being reintroduced later.

`REQ` accepts one or more filter objects. It supports `ids`, `authors`,
`kinds`, `since`, `until`, every single-letter tag filter (`#a` through `#z`
and uppercase letters), and `limit`. `ids`, `authors`, `#e`, and `#p` values
must be exact 64-character lowercase hexadecimal strings. Fields within each
filter use AND semantics, array values use OR semantics, and multiple filter
objects use OR semantics. Each filter's `limit` is applied independently during
the initial query. Results are ordered newest first, with event ID as the
tie-breaker. Replaceable events are reduced to the latest event per replacement
key for historical queries and live delivery, and ephemeral events are
acknowledged without being persisted. Matching persisted events are sent before
`EOSE`. A `REQ` with an empty filter list,
unsupported filter keys, malformed field values, or invalid exact identifier
filters is rejected with `CLOSED`.

WebSocket Ping payloads are preserved as bytes in Pong replies. Close frames
validate status codes and UTF-8 reason text, then are echoed before the connection
ends. A subscription stays active after `EOSE`,
accepts matching new events posted over the same connection or another connected
session, and can be cancelled with `CLOSE`. Each session has one writer that
serializes command replies, control frames, and live events. Fragmented text
messages are assembled before UTF-8 validation, and Ping frames may be handled
between fragments. Non-IPv4 listener configuration remains incomplete.

The HTTP reader splits the request at the first `\r\n\r\n` boundary. Bytes it
read beyond that boundary are retained as the start of the WebSocket frame
stream, so an initial binary frame cannot be mistaken for HTTP text or lost.

All eleven declared suites pass (152 cases), and the project-wide `lyr check`
completes without warnings using the pinned Lyren snapshot. A minimal TCP
listener builds for x64 Linux, but the full relay does not. Instrumented Coda
probes identify the failing path: merely importing `std.channel.pair` beside
the protocol, filters, and storage providers makes Coda lower the standard
channel's `pair_peers ()` operation, even when the root `main` only returns
`0`. The Coda frame lacks the `line_reserved` capability. In the pinned
compiler, `clock_find` records that capability during linked program
scanning; the channel provider is a non-root separate object, where that scan
is skipped. If the missing capability check is bypassed, Coda then rejects
the object's nonzero fixed frame storage. The full relay's `@2446` offset
does not identify either of its two consumer `pair ()` call sites. Moving a
pair wrapper into the root source still fails once the Nostr providers make
that root a separate object.
The native Apple Silicon Coda target reports `unsupported effects`, and the
interpreter stops at the standard library's 81,920-token parser limit. The
generator fallback also refuses the package graph because it requires one
compilation unit. The full runtime behavior has not yet been verified against
a generated relay binary.

## Cryptographic assurance

SHA-1 and SHA-256 have known-answer checks. BIP-340 is checked against the
[complete official verification vector set (0–14)](https://github.com/bitcoin/bips/blob/master/bip-0340/test-vectors.csv), including invalid public keys, malformed signatures, and infinity edge cases.
These checks catch known implementation errors; they are not an independent
cryptographic audit or a proof of constant-time behavior. Signature
verification uses public inputs only. Resource use and the affine big-integer
implementation still need review before exposing the relay to untrusted
traffic at scale.
