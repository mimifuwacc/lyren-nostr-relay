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
effectful no-op pair below has the same result on that archive. A later
transient override to Lyren `main` at
`da2cf44b78b59cd7a022243267409122ee7015c9464ecc386a008c2e2f08a2a6` also
leaves the minimal provider-graph control pair unchanged: the control builds
through Coda, and the failing probe reports `unsupported expression@1518`.
The full relay still fails, now at `unsupported expression@2397`. The
workspace's `flake.lock` was not changed by this check.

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
lyr check probes/coda_effectful_noop_without_ingest.lyr probes/coda_effectful_noop_with_ingest.lyr probes/coda_effectful_noop_with_protocol.lyr
lyr build --target x64_linux --dialect full probes/coda_effectful_noop_without_ingest.lyr
lyr build --target x64_linux --dialect full probes/coda_effectful_noop_with_ingest.lyr
lyr build --target x64_linux --dialect full probes/coda_effectful_noop_with_protocol.lyr
lyr check probes/coda_nostr_channel_pair_graph.lyr probes/coda_nostr_import_graph_without_pair.lyr
lyr build --target x64_linux --dialect full probes/coda_nostr_import_graph_without_pair.lyr
lyr build --target x64_linux --dialect full probes/coda_nostr_channel_pair_graph.lyr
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

The effectful no-op probes pass `lyr check` (with N45 warnings for the
deliberately unused effect row). The probe without the event-ingest import
builds. Adding `event_ingest.handle_event_line` without calling it fails, so
the failure is present while compiling the imported graph, before any handler
call runs.

The first tighter failing probe imports `protocol.event_id`, the filter
functions, and `storage.event_lines_for_initial`, then runs the same effectful
no-op. It passes `lyr check` and fails Coda with
`unsupported expression@1518`.

A smaller provider-graph pair now reproduces the failure without that no-op
or its effect row. `probes/coda_nostr_channel_pair_graph.lyr` imports the same
three Nostr providers plus `std.channel.pair` and returns `0`. It fails with
`unsupported expression@1518`. The control
`probes/coda_nostr_import_graph_without_pair.lyr` keeps all three Nostr imports
and returns `0`, but omits `std.channel.pair`; it builds through Coda. Controls
with any two of the three Nostr provider imports plus `std.channel.pair` also
build through Coda. This isolates a provider-graph interaction between all
three Nostr imports and the channel-pair import.

To identify the source unit, a scratch copy of the pinned Lyren compiler was
instrumented to include the current unit path in the separate-compilation
error. The failing probe then named Lyren's `std/channel.lyr`. This is a
compiler diagnostic change in `.context/tmp`, not a project source change.
The unit contains `pair`, whose body calls the private `pair_peers` provider.
Replacing that body with `err (named 0)` makes the probe build. Putting a call
to `pair_peers ()` back into the body makes it fail again, both when matching
its result and when binding the result before returning the same error. These
controlled changes tie this reproducer to the `pair_peers ()` call path in
`std/channel.lyr`. They do not prove which internal Coda lowering operation
rejects it: `@1518` and the offsets from modified bodies are compiler-internal
diagnostic identifiers, not reliable source locations. The exact unsupported
expression is still unknown.

A scratch package was used to test source-level candidates. Replacing the
protocol module with a minimal `event_id` stub removes the failure. In a
reduced protocol module, string-length checks and kind-range checks build
separately; combining them with the event-tag validation and the larger event
field helper chain can reproduce a Coda refusal. Those scratch checks use
stub filter and storage providers, and do not yet map the root probe's
`@1518` to the same source expression. Replacing `checked_event` with `none`
in the full protocol file did not remove the root probe's failure. Replacing
seven repeated field-count traversals with a single pass in the scratch
protocol also did not remove it. Adding leading blank lines did not change
`@1518`. The number therefore remains an internal diagnostic, not a proven
source line or byte offset.

In an independent scratch package, replacing the whole `handle_event_line`
body with `ok ()` while keeping its imports still fails. Removing all
package-module imports from that scratch version makes it build. This points
to an interaction in the imported module graph, rather than the relay handler
body, but does not yet identify the exact Coda lowering rule.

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
