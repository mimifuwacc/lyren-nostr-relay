# Lyren Coda build investigation

The eleven declared test suites pass (152 cases), and the project-wide `lyr check`
completes without warnings. With the current pinned Lyren snapshot, the x64
Linux Coda build fails with `unsupported expression` for programs that call
`event_ingest.handle_event_line`, including the WebSocket session path. The
default Apple Silicon package build reports `unsupported effects`. Diagnostic
offsets change between Lyren snapshots, so this note records failure classes
and probe results rather than treating offsets as stable identifiers.

The Nix development shell pins Lyren commit `09c23076803c4391a82b5491a215be90f02e3a302fa26ec06c8f63873253b0b9`.
The previous moving branch archive changed its contents without changing the
locked hash, which made `nix develop` fail with a hash mismatch. The fixed
archive URL and lock hash restore reproducible toolchain setup.

On 2027-01-02, the exact archive for Lyren `main` at
`b48f42535409570f0ea31bd65bb6693eb640331b62f610a932bcad909ebbd78a` was also
tested without changing the project lock. Both call probes pass `lyr check`,
and the direct-call probe still fails with `unsupported expression@2446`. The
effectful no-op pair below has the same result on that archive.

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
lyr build --target x64_linux --dialect full probes/coda_channel_pair_control.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_event_ingest_only.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_with_bus_graph.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_bus_without_protocol.lyr
lyr check probes/coda_call_event_ingest.lyr probes/coda_scope_calls_event_ingest.lyr
lyr build --target x64_linux --dialect full probes/coda_call_event_ingest.lyr
lyr build --target x64_linux --dialect full probes/coda_scope_calls_event_ingest.lyr
lyr check probes/coda_effectful_noop_without_ingest.lyr probes/coda_effectful_noop_with_ingest.lyr
lyr build --target x64_linux --dialect full probes/coda_effectful_noop_without_ingest.lyr
lyr build --target x64_linux --dialect full probes/coda_effectful_noop_with_ingest.lyr
```

On the pinned Lyren commit, all twelve dependency-only controls above build,
including three that failed on an earlier snapshot. Importing the same modules
without calling event ingestion also builds. The two call probes pass
`lyr check` but fail Coda compilation with the same diagnostic:

```text
lyr: Separate compilation failed in next_coda: unsupported expression@2446
```

The only difference between the two call probes is whether the call runs under
`with scope 1`. Both fail identically, so the current reproduction does not
depend on a scoped worker. Import-only controls, including one that imports
`handle_event_line`, build successfully; a channel-pair control also builds.
This isolates the failure to a program containing the handler call, but does
not establish that the handler body itself contains the unsupported construct.
The diagnostic offset is an internal compiler location and should not be
treated as a stable source line.

The two effectful no-op probes differ by one import: the failing probe also
imports `event_ingest.handle_event_line`, without calling it. Both pass
`lyr check` (with N45 warnings for the deliberately unused effect row). The
probe without that import builds; the one with it fails with the same Coda
diagnostic. This shows that the handler call body is not required to reproduce
the failure when the event-ingest module is part of the imported graph.

The offset does not safely map to a source byte or a particular expression.
In an independent scratch package, the event-ingest module was reduced to its
imports and the public `handle_event_line` signature, with a body of `ok ()`.
The effectful signature still makes the no-op probe fail. Changing only that
export to the pure type `ref line -> line -> str -> ()` makes it build. The
failure is therefore tied to the effectful export type or its interaction with
the imported dependency graph, rather than the handler implementation body.
The reduced module is 1,119 bytes, yet the diagnostic remains
`unsupported expression@2446`; that number is not a byte offset into this
source file. Replacing the tuple match with nested matches also does not
change the failure. The exact unsupported Coda form remains unidentified.

Lyren issue [#9277](https://github.com/lyren-lang/lyren/issues/9277) was closed
as completed on 2027-01-01, and the pinned Lyren snapshot now says that tasks
under a handler around a scope stay on the handler's worker. That concurrency
change does not resolve this call-path failure. A separate scope-runner module
with a pure callback built when its caller imported event ingestion, but the
callback only returned `7`. Moving the real session callback into that runner
was rejected with `next_split: a function spawns for its caller`, so it is not
a valid workaround. No issue has been filed from this relay workspace.

The full relay has the same failure:

```sh
lyr build --target x64_linux --dialect full src/relay/relay.lyr
```

Replacing `websocket_session_ready` with `ok ()` in a copy of the current
connection source still fails, so the previous body-level isolation does not
hold with the pinned toolchain. The paired event call probes are the current
smallest reproducer.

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
