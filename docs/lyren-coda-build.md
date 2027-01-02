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

The latest upstream `main` at
`bb6cb4b20360efdd84a8604113cf76403f7c7c678c8580b9935d45b866964aa4` was
checked on 2027-01-02 using a transient `nix develop --override-input`; the
workspace lock remained unchanged. The no-channel control still builds
through Coda and the import-only channel probe still fails at
`unsupported expression@1518`. The full relay file fails at
`unsupported expression@2397`, and the configured native package build fails
at `unsupported effects@2203`. In that upstream source, `lower_line_pair`
still refuses when `has_lines` is false, `clock_find` still runs only in the
`links_asked` branch, and `fr_prescan_module` still refuses nonzero places in
separate objects. With this latest compiler, `lyr check` and all eleven
declared suites (152 cases) pass; the failure is specific to Coda compilation
of the relay package and the minimal provider graph.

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
lyr build --target x64_linux --dialect full probes/coda_channel_pair_unused.lyr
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
lyr check probes/coda_nostr_channel_pair_call_graph.lyr
lyr build --target x64_linux --dialect full probes/coda_nostr_channel_pair_call_graph.lyr
lyr check probes/coda_inline_pair_control.lyr probes/coda_nostr_inline_pair_graph.lyr
lyr build --target x64_linux --dialect full probes/coda_inline_pair_control.lyr
lyr build --target x64_linux --dialect full probes/coda_nostr_inline_pair_graph.lyr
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

A smaller provider-graph pair reproduces the failure without the event-ingest
handler or its effect row. `probes/coda_nostr_channel_pair_graph.lyr` imports
the protocol, filter, and storage providers plus `std.channel.pair`, then
returns `0`. Its control
`probes/coda_nostr_import_graph_without_pair.lyr` keeps the three Nostr imports
but omits the channel provider and builds through Coda. Further controls show
that any two Nostr provider groups plus the pair import build through Coda.

The focused controls distinguish importing `pair` from calling it.
`probes/coda_channel_pair_unused.lyr` imports `std.channel.pair` and returns
`0`; it builds through Coda. `probes/coda_channel_pair_control.lyr` calls
`pair()` without the Nostr imports and also builds. In contrast,
`probes/coda_nostr_channel_pair_call_graph.lyr` imports all three Nostr
provider groups and calls `pair()`; it passes `lyr check` but fails Coda with
`unsupported expression@1518`.

To identify the refusal, a scratch copy of the pinned compiler was instrumented
to report the separate-compilation unit path. It named Lyren's
`std/channel.lyr`. A second temporary instrumentation tagged each Coda
`unsupported expression` call site. That identifies
`lyren/coda/line_ends.lyr` in `lower_line_pair`: the `has_lines f = false`
branch returns `unsupported expression`. The `pair_peers()` lowering is
therefore being reached without the Coda frame's `line_reserved` capability
having been recorded. The original `@1518` happens to point into the `line`
result type in `std/channel.lyr`; it is not the Coda source call site and is
not a meaningful expression identifier.

The import-only probe `coda_nostr_channel_pair_graph.lyr` fails even though
its `main` only returns `0`; the control with the same three Nostr imports but
without `std.channel.pair` builds. Therefore a consumer call to `pair ()` is
not required to trigger the refusal. Importing the channel provider causes
its `pair` body to be compiled, and the exact Lyren source expression at the
tagged Coda refusal is `pair_peers ()` in `std/next/channel.lyr`. A separate
probe that calls `pair ()` fails at the same Coda call site. The full relay
also calls `pair ()` at startup and in `upgrade`, but `@2446` does not
identify either consumer call; it points into the provider compilation's
diagnostic offset. The reason
`line_reserved` is missing is also identified in the pinned compiler source:
`clock_find` records that capability while scanning linked program operations
in `links.lyr`, but `links_asked` is false for a non-root separate object. The
channel provider is compiled as such an object in this failing graph, so its
`pair_peers` operation does not get recorded before lowering. The
`lower_line_pair` refusal is the resulting guard. If that guard is bypassed,
`frame_scan.lyr` then rejects the object's nonzero fixed frame storage
(`unsupported memory@0`). Thus the remaining issue is the compiler's lack of
support for this operation's reserved storage in separate objects, not an
unidentified Lyren expression and not the relay `send` body.

As a diagnostic only, recording `line_reserved` unconditionally during
`link_prepare` in the scratch compiler lets the channel unit get past this
refusal and reach `fr_prescan_module` in `frame_scan.lyr`. That code rejects a
separate object when its pre-scan finds nonzero frame places. `line_reserve`
needs those places for the fixed table behind `pair_peers`, so the memory
refusal is the underlying separate-object limitation; the `has_lines = false`
expression refusal is the earlier guard for the same unsupported layout. The
pair feature needs support for its reserved storage in separate objects, or a
build path that keeps the channel provider in the final program unit. No
project source or pinned compiler input was changed for these experiments.

The generator fallback does not provide that build path for the current
package graph. Pinned Lyren rejects
`lyr build --generator 256 --dialect full src/relay/relay.lyr` with
`--generator requires a single compilation unit`; passing all project source
files in one invocation gets the same refusal. The generator option therefore
cannot currently build this package without first flattening its module
graph.

The full relay's pinned build was repeated with the tagged scratch compiler.
Its ordinary `unsupported expression@2446` is also emitted from this same
`lower_line_pair` refusal. The offset points into the `send` body in
`std/channel.lyr`; it is not evidence that the `send` expression itself is
unsupported. This connects the full relay's first refusal to the same
separate-object channel storage constraint found by the minimal probes.

Moving a minimal `pair_peers` wrapper into the probe's root source is not a
workaround when the three Nostr providers are present. The root-local control
`probes/coda_inline_pair_control.lyr` builds through Coda, while
`probes/coda_nostr_inline_pair_graph.lyr` passes `lyr check` and fails with
`unsupported memory@0`. The tagged scratch compiler places that refusal at the
same `frame_scan.lyr` guard for nonzero frame places in a separate object.
This confirms that the root also becomes a separate object in the multi-module
build, even when the channel wrapper itself is written in the root source.

Earlier protocol-only scratch reductions changed the provider graph and could
remove or move the failure. They do not identify a protocol expression as its
cause; the tagged Coda site and the separate-object frame-place guard are the
direct evidence for this blocker.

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
