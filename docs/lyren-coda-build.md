# Lyren Coda build investigation

The declared test suites pass, but the integrated relay source check reaches
the standard library's `std/num/shortest.lyr` and stops with N20 before checking
the full dependency graph. The x64 Linux Coda build currently fails with
`unsupported expression@108490`. The failure is in the WebSocket session path.
The generated expression has not yet been mapped back to a particular source
expression. The default package build reports `unsupported effects@20216`.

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

The checker succeeds. After moving event log reads out of the event-ingest
module, the scoped subscriptions probe now builds, as do the plain scoped
control, the same record type defined locally, and the import-only control.
This removes one previously failing dependency combination.

The current failing controls are broader. The scope plus event-ingest graph
fails at `unsupported expression@10016`, while the scope plus filters, storage,
protocol, commands, bus, and WebSocket output graph fails at
`unsupported expression@6765`. Removing `protocol` from the latter graph makes
it build. The broad event-ingest graph builds without a scope. In contrast, a
minimal probe that imports only `event_ingest.handle_event_line` fails before
Coda lowering with `N20` in Lyren's `std/num/shortest.lyr`, both with and
without a scope. This is a separate failure mode and suggests that the import
set matters, but it does not identify a source expression. Scoped imports of
protocol or bus alone build. A scoped worker calling `tcp.write` and one
calling `fs.read_to_string` build on their own. Lyren issue #9277 covers task
behavior around handlers and providers in a scope and is closed with a
specification change and cases. These probes do not establish a connection to
that issue.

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
needs more than any one of those constructs by itself. No upstream Lyren issue
has been filed from this workspace.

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

It reports `unsupported effects@20216`. A request to `127.0.0.1:8080` after the
command exits cannot connect. This is consistent with the documented native
target limitation for network sockets and does not replace verification with a
Linux relay binary.
