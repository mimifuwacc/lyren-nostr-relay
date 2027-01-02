# Lyren Coda build investigation

The eleven declared test suites pass (152 cases), and the project-wide `lyr check`
completes without warnings. With the current pinned Lyren snapshot, the x64
Linux Coda build fails with `unsupported expression` in the WebSocket session
dependency path. The default Apple Silicon package build reports
`unsupported effects`. Diagnostic offsets change between Lyren snapshots, so
this note records failure classes and probe results rather than treating
offsets as stable identifiers.

The Nix development shell pins Lyren commit `09c23076803c4391a82b5491a215be90f02e3a302fa26ec06c8f63873253b0b9`.
The previous moving branch archive changed its contents without changing the
locked hash, which made `nix develop` fail with a hash mismatch. The fixed
archive URL and lock hash restore reproducible toolchain setup.

## Minimal reproduction

Run these commands from the repository root in the Nix development shell:

```sh
lyr check probes/coda_scope_with_subscriptions.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_with_subscriptions.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_without_subscriptions.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_with_local_subscription_type.lyr
lyr build --target x64_linux --dialect full probes/coda_import_without_scope.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_with_event_ingest_graph.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_without_event_ingest_graph.lyr
lyr build --target x64_linux --dialect full probes/coda_event_ingest_graph_without_scope.lyr
lyr build --target x64_linux --dialect full probes/coda_event_ingest_only.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_event_ingest_only.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_with_bus_graph.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_bus_without_protocol.lyr
```

On the current pinned toolchain, these eleven probes produce eight successful
builds and three failures:

| Result | Probe |
| --- | --- |
| Pass | `coda_event_ingest_graph_without_scope.lyr` |
| Pass | `coda_event_ingest_only.lyr` |
| Pass | `coda_import_without_scope.lyr` |
| Pass | `coda_scope_bus_without_protocol.lyr` |
| Fail | `coda_scope_event_ingest_only.lyr` |
| Fail | `coda_scope_with_bus_graph.lyr` |
| Fail | `coda_scope_with_event_ingest_graph.lyr` |
| Pass | `coda_scope_with_local_subscription_type.lyr` |
| Pass | `coda_scope_with_subscriptions.lyr` |
| Pass | `coda_scope_without_event_ingest_graph.lyr` |
| Pass | `coda_scope_without_subscriptions.lyr` |

All three failures report `unsupported expression`; their numeric offsets vary.
After moving event log reads out of the event-ingest module, the scoped
subscriptions probe now builds, as do the plain scoped control, the same record
type defined locally, and the import-only control. This removes one previously
failing dependency combination.

The smallest current failing control is
`probes/coda_scope_event_ingest_only.lyr`: it imports
`event_ingest.handle_event_line`, then its scoped function returns the constant
`7` without calling that import. Coda reports `unsupported expression`. The
matching `probes/coda_event_ingest_only.lyr` imports the same function without
a scope and builds. The scope plus the full event-ingest graph and the scope
plus the broad bus graph also fail. The scope plus subscriptions, the scope
without subscriptions, and the bus graph without protocol build. A scoped
worker calling `tcp.write` and one calling `fs.read_to_string` build on their
own. This is a compact reproduction of an interaction between an imported
effectful graph and scoped async code, but it does not identify the unsupported
source expression. Lyren issue [#9277](https://github.com/lyren-lang/lyren/issues/9277)
was closed as completed on 2027-01-01, and the pinned Lyren snapshot now says
that tasks under a handler around a scope stay on the handler's worker. The
relay still fails against that snapshot, so this related concurrency behavior
does not establish the cause of the unsupported expression. No issue has been
filed from this relay workspace.
Inlining the event-ingest definitions into the same source unit as the scoped
constant also fails with `unsupported expression`. A separate scope-runner
module with a pure callback did build when its caller imported the event-ingest
graph, but that callback only returned `7`; it did not call event ingestion. A
session callback that itself calls `spawn` cannot simply be passed through such
a runner: Lyren rejects it with `next_split: a function spawns for its caller`,
so the `spawn` site must remain lexically under its scope. A second runner that
kept `spawn` in the scoped module but accepted reader/writer callbacks produced
N31 at the reader result and did not make the full relay build. These probes do
not establish a working module-boundary fix. Scoped probes that import protocol,
storage, filters, commands, bus, WebSocket output, subscriptions, deletion, or
the event log individually all build; the failing combination still includes
the event-ingest dependency graph and a scope.

The full relay has the same failure:

```sh
lyr build --target x64_linux --dialect full src/relay/relay.lyr
```

The diagnostic offset can move as source declarations change, so the stable
reproducer is the paired probe result rather than its numeric offset. Further
isolation shows that a copy of `websocket_connection.lyr` with its original
`websocket_session_ready` body fails, while replacing that body's implementation
with `ok ()` builds. Replacing the writer and reader implementations alone does
not make the original session body build. Removing the WebSocket route and its
imports from a copy of `relay.lyr` builds successfully. This places the failure
in the scope/task structure of `websocket_session_ready`, but does not identify
the exact unsupported node or prove a general Coda limitation.

Simple controls for a one-child scope, a TCP write task, and a mutable vector
that remains live across an await build independently. The failure therefore
needs more than any one of those constructs by itself.

The relay's WebSocket opening-handshake validator now checks the `Host` value
with Lyren's standard URL parser. Its focused suite covers malformed whitespace,
path, user information, query, fragment, and port values, as well as valid
hostname ports and bracketed IPv6. These checks build through Coda; they do not
change the separate `websocket_session_ready` failure in the full relay.

## Interpreter limit

The interpreter cannot currently provide an end-to-end fallback for the relay.
This command stops while parsing the relay's imported dependency graph:

```sh
lyr run --interpret src/relay/relay.lyr
```

It reports `N22 The parser reads at most 81,920 tokens`, pointing into the
`env.core` imports in `src/relay/relay.lyr`. This is separate from the Linux
Coda generation failure above. Neither path has yet produced a relay binary
that can be exercised over a real WebSocket connection.

The explicit native execution path also stops in separate compilation before
opening the listener:

```sh
lyr exec --dialect full --native src/relay/relay.lyr
```

It reports `unsupported effects`. A request to `127.0.0.1:8080` after the
command exits cannot connect. This is consistent with the documented native
target limitation for network sockets and does not replace verification with a
Linux relay binary.
