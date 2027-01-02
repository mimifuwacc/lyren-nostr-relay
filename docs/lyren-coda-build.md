# Lyren Coda build investigation

The relay source passes Lyren's checker and the declared test suites, but its
x64 Linux Coda build currently fails with `unsupported expression`. The
failure is inside the generated relay dependency graph; its exact source
expression has not been identified.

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
lyr build --target x64_linux --dialect full probes/coda_scope_with_bus_graph.lyr
```

The checker succeeds. The first build fails in `next_coda` with
`unsupported expression`; the plain scoped control builds successfully. The
failing probe imports the public `subscription` type from
`src/relay/subscriptions.lyr` but does not use it; the function body only
creates a scope and returns a number. A scoped control that defines the same
record type locally also builds, as does the import-only control. These results
show that the failure needs the imported subscriptions dependency graph and a
scoped async function in one unit. They do not establish whether the rejected
expression is in the relay module, its generated dependency, or Coda itself.
On the current toolchain, the failing build reports offset `634`; offsets can
move as sources change.

The dependency graph control narrows this further. The probe importing the
filters, storage, commands, event ingest, and WebSocket output dependencies
fails when it also has a scope. The same graph builds without a scope, and the
same scoped probe builds when `event_ingest` is omitted. A variant that omits
`event_ingest` but adds `bus.publish` to the filters, storage, commands, and
WebSocket output graph still fails. The unsupported expression therefore does
not require the event ingest implementation itself; it involves a broader
interaction between scope lowering and the combined relay dependencies. The
specific source expression remains unknown. This may be related to the
documented pending support for worker tasks that ask the host
([Lyren issue #9277](https://github.com/lyren-lang/lyren/issues/9277)), but the
probes do not prove that connection. Current control probes show that a scoped
worker calling `tcp.write` and a scoped worker calling `fs.read_to_string` each
build on their own. A worker host request alone is therefore not sufficient to
reproduce the relay failure; the interaction with the broader dependency graph
remains part of the failure condition.

The full relay has the same failure:

```sh
lyr build --target x64_linux --dialect full src/relay/relay.lyr
```

The diagnostic offset can move as source declarations change, so the stable
reproducer is the paired probe result rather than its numeric offset. No
upstream Lyren issue has been filed from this workspace.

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
