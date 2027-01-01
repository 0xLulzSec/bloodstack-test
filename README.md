# bloodstack-test

A testing framework in **pure Blood Lang**: assertions that return
values, suites with groups and filters, fixtures, mocks and spies,
snapshot testing, seeded property-based checks, a deterministic
fuzz + differential harness, an HTTP test client model, and a
real source-instrumented coverage. No FFI, no dependencies:
a library package (no `entry`, `caps: []`) plus a runnable tour in
the `examples/` workspace member.

Every assertion returns a `Check` instead of aborting, so checks
compose with `.and(...)`, `all_of` and `any_of`, and a `Suite` case is
just a closure returning one. Failure messages always carry the label,
the expected value and the actual value.

## Install

No release tag exists yet for this package (local development version 0.1.1), so there is no pinned `blood pkg add github:…@vX.Y.Z` install to copy today. Clone the repository next to your project and vendor it as a path dependency in `package.blood`:

```blood
Dep { name: "bloodstack_test", source: .Path { path: "../bloodstack-test" }, caps: [] }
```

Path dependencies must be workspace members: put a `workspace.blood`
at the common ancestor of your project and the clone, declaring both
(a bare `../bloodstack-test` path dependency without it is refused by the
toolchain):

```blood
Workspace {
    members: ["app", "bloodstack-test"]
    toolchain: "0.0.29"
}
```

That is, `app/` (your project; replace `app` with its directory name)
sits next to `bloodstack-test/` under that ancestor, and the `Dep` above goes in
`app/package.blood`. If your layout differs, adjust the member names
and the `Dep` path together so both still resolve to workspace members.

## Quick start

```blood
namespace app

pub fn main() needs { std.sys.Stdio } fails { std.sys.IoError } {
    let suite = bloodstack_test.Suite.new("cart")
    suite.group("totals")
    suite.case("adds items", || bloodstack_test.expect_eq_i64(2 + 2, 4, "sum"))
    suite.case("names the item", || bloodstack_test.expect_contains("apple pie", "apple", "title"))
    suite.end_group()
    suite.skip("checkout", "waiting on payment data")
    std.sys.Stdio.write_out(suite.report())?
}
```

```text
# cart
ok totals > adds items
ok totals > names the item
skip checkout: waiting on payment data
2 passed, 0 failed, 1 skipped, 0 filtered
```

`suite.only("totals")` runs only cases whose full name contains the
needle (the rest, including skips, count as filtered), `suite.ok()`
and `suite.exit_code()` summarize the run, and native `test` blocks
can assert on `Check.ok` directly when a suite is more than a test
needs. Anti-vacuum: an empty, all-skipped, or all-filtered suite is
**not** ok and exits 1; `all_of([])` fails. A green result always
means at least one case actually passed. Verdict integrity: counters
and the log are `priv` (read them via `passed_count()` /
`failed_count()` / `skipped_count()` / `filtered_count()` /
`log_lines()`), the filter must be declared exactly once, before any
case, with a non-empty needle (a late, repeated, or empty filter is
a recorded failure), a case name may be declared only once (no
retry-masking), an unclosed group is not ok, empty suite/case/
skip/group names fail, report lines are flattened (a name or
message carrying a newline cannot forge an `ok`/summary line for
a grep-based gate), and for CI gates
`ok_strict()` / `exit_code_strict()` require that nothing was
skipped or filtered either. `suite.reset()` clears all verdict
state for reuse; a fresh `Suite` per run is preferred. Instances
(`Suite`, `Mock`, `Spy`, `Snapshots`, `Coverage`, `Client`) are not
safe to share across parallel tests — one instance per test.

## Assertions

| Helper | Checks |
|---|---|
| `expect_true` / `expect_false` | boolean value |
| `expect_eq_i64` / `expect_ne_i64` / `expect_eq_u64` | integers |
| `expect_eq_str` / `expect_ne_str` / `expect_eq_bool` | strings, booleans |
| `expect_near(actual, expected, tolerance, label)` | floats within tolerance |
| `expect_gt_i64` / `expect_gte_i64` / `expect_lt_i64` / `expect_lte_i64` | ordering |
| `expect_in_range_i64(actual, lo, hi, label)` | inclusive range |
| `expect_contains` / `expect_not_contains` / `expect_contains_all` | substrings |
| `expect_starts_with` / `expect_ends_with` / `expect_empty_str` / `expect_len_str` | string shape |
| `expect_vec_eq_str` / `expect_vec_eq_i64` / `expect_vec_contains_str` | lists, item by item |
| `expect_map_has` / `expect_map_eq` | `Map<str, str>` entries |
| `expect_some` / `expect_none` / `expect_ok` / `expect_err` | `Option` and `Result` shape |

## Fixtures

`Fixture.new(factory)` builds a value from a plain function;
`fixture.reset()` rebuilds it, so each case starts from identical
state (`resets_count()` reads the reset tally). `Fixtures` holds
named string payloads (seed data, canned documents) with `set` /
`get` / `expect`; `set` returns a `Check` and refuses to silently
overwrite a name holding a different value. `Factory` mints deterministic
unique values without randomness: `next_id("user")` gives `user-1`,
`user-2`, ... and `next_email("example.test")` builds on the same
counter.

## Mocks and spies

A `Spy` wraps a plain function and records every argument and reply:

```blood
let spy = bloodstack_test.Spy.new("greet", greet)
let _ = spy.call("ana")
let verdict = spy.verify_order(expected_args)   // exact order
let again = spy.verify_subsequence(expected)    // in-order subset
```

`verify_times`, `verify_called_with`, `verify_never_called_with` and
`verify_never_called` cover the rest; `Spy.echo(name)` records without
transforming.

A `Mock` answers from stubs — `when_exact`, `when_prefix`,
`when_contains`, `when_any`, plus `when_exact_sequence` /
`when_any_sequence` for replies that change per call (the last reply
repeats). `fallback(reply)` answers unmatched calls, `strict()` records
them instead, `expect_times(arg, n)` declares a call-count expectation,
and `verify()` fails on unmet expectations, unused stubs, or unmatched
calls in strict mode — and on a mock with no expectations, stubs, or
strict mode at all (vacuous). An empty-reply sequence stub and an
empty prefix/contains pattern never match (use `when_any` for a
deliberate catch-all), so they surface as unused/unmatched instead
of silently answering everything; `verify_subsequence([])` is
vacuous and fails. Recorded calls are `priv` — they can only be
produced by `call()`, never forged to satisfy a verification.
`mock.reset()` is a full per-test reset (calls, expectations, stub
usage, strict mode and fallback; stub definitions are kept), and
`client.reset()` clears recorded HTTP history.

## Snapshots

`Snapshots` maps names to expected text. `check(name, actual)` compares
after normalization (line endings unified, trailing spaces dropped, one
final newline) and reports a line diff on mismatch:

```text
snapshot "greeting" differs:
  hello
- ana
+ budi
```

A name seen for the first time is recorded as **pending** and every
`check` of it fails — including a retry in the same run — until
`reviewed(name)` is called or the serialized document is reviewed
and parsed back in a later run, so unreviewed output is never
blessed silently. `accept_new()` opts into recording quietly
(`require_review()` turns it back off), `update(name, actual)` is
the deliberate refresh path and returns a failure carrying the diff
when anything changed, and `set(name, value)` seeds a reviewed value
but refuses to overwrite a different one. `serialize()` /
`Snapshots.parse(text)` round-trip the store as one plain-text
document (`=== name` headers, names sorted) that lives comfortably
under version control; body lines that look like headers are
escaped so snapshot text cannot forge entries, names are validated,
and a document with duplicate names (even identical ones) or junk
outside entries fails every `check` (`verify()` reports the
problems), `set`/`update`/`reviewed` refuse a malformed store, a
malformed store serializes as a malformed document (no laundering
through `parse(serialize(x))`), and `set`/`update` with the
identical text still fail while a name is pending review. `scrub_digits(text)`
replaces digit runs with `#` for output embedding ids or timestamps,
and `diff_lines(expected, actual)` is available on its own.

## Property-based checks

`Rng` is a small deterministic generator: the same seed always produces
the same sequence, on every machine. It offers `i64_in(lo, hi)`,
`u64_below`, `bool`, `f64_unit`, `pick_str`, `string(alphabet, max_len)`,
`vec_i64` and `shuffled_str`.

```blood
let verdict = bloodstack_test.for_all_pair_i64(42, 200, -1000, 1000,
    |a, b| bloodstack_test.expect_eq_i64(a + b, b + a, "a + b"))
```

`for_all_i64`, `for_all_pair_i64`, `for_all_str`, `for_all_vec_i64`
and `for_all_bytes` run a property over generated cases.
Counterexamples shrink (bisection for integers/pairs, chunk deletion
for strings/vectors/bytes; the shrunk value always still fails, even
for non-monotonic properties) and every failure message carries the
seed, case index, and the counterexample escaped/hex-encoded, so the
exact run replays from the message alone. `cases == 0`, an empty alphabet, a reversed range (`lo > hi`), and
`max_len`/`max_count` of 0 fail as vacuous instead of passing
(shrinking is overflow-safe at full i64 width), and `cases` above
`MAX_CASES` (1,000,000) fails immediately instead of hanging the
suite until a CI timeout — split larger campaigns across seeds.
The same bound applies to the fuzz and differential runners; a
`max_len`/`max_count` above `MAX_GENERATED` (1,000,000) fails closed
in every property/fuzz/differential runner instead of silently
capping. Recorded spy/mock/client history is capped at
`MAX_RECORDED_CALLS` (100,000): dispatch continues past the cap, but
verification then fails closed as truncated rather than proving
absence from a partial history (`history_truncated()`). `Rng` is splitmix64
with rejection sampling (no modulo bias), whole-UTF-8-character
string generation, and a raw-bytes generator for binary parsers.

## Fuzz and differential harness

`Corpus` + `fuzz_bytes` / `fuzz_str` run corpus seeds verbatim
(historical crash inputs become regressions) and then seeded
mutations — bit flips, interesting bytes, truncation, chunk
delete/duplicate/splice, 4-byte length-field corruption, byte runs —
bounded by `max_len`, deterministic per seed, with shrunk hex
counterexamples. `truncate_sweep` exercises every prefix of a valid
record (WAL/torn-write shape). `fuzz_segments` mutates dot-segmented
tokens (JWT shape: drop/duplicate/swap/empty segment, padding,
alg-confusion strings). `fuzz_lines` mutates line-oriented text at
line granularity (dropped/duplicated/swapped lines, separator
corruption and space-before-colon, CRLF/LF mixing, missing final
newline, one absurdly long line, whole-document duplication,
leading-whitespace continuation confusion) for header/config/mail
parsers, and every fourth `fuzz_bytes` case first recombines two
corpus seeds (`crossover_bytes`: prefix of one, suffix of another).
Corpora check in as hex lines: `corpus.to_hex_lines()` writes one
`hex:...` line per seed (the spelling failure messages print, so a
counterexample pastes straight back via `add_hex`), and
`parse_hex_corpus(text)` reads them back all-or-nothing — a typo
fails with its line number instead of silently dropping a
regression input, and a seeds-free text fails as vacuous.
`Corpus.add_unique` dedups byte-for-byte. Empty corpus,
`cases == 0`, or `max_len == 0` fail as vacuous, and a corpus seed
longer than `max_len` fails instead of being silently truncated
(fuzz/lines) or run verbatim past the bound (differential); hex
seeds and segment/corpus inputs over `MAX_GENERATED` fail too. A target returns a `Check`: pass when
the input is handled cleanly, fail when an invariant breaks (e.g. an
invalid signature accepted, a lying length field trusted). Panics
and hangs still kill the process, so run fuzz targets in their own
test/process with a CI timeout. Parser-specific corpora belong to
the owning package.

`differential_str_corpus`, `differential_verdict_corpus`
(accept/reject agreement), `differential_bytes_corpus`,
`differential_bytes` (generated mutations, shrunk divergences) and
`differential_i64` compare a subject against an **independent**
oracle — a reference parser, the toolchain, a naive model. Comparing
a function against a helper that shares its core algorithm proves
nothing and is not what this is for.

## HTTP test client

A pure model with no sockets: application code takes a `Request` and
returns a `Response`, so the same handler can later sit behind a real
server adapter unchanged.

```blood
fn app(move req: bloodstack_test.Request) -> bloodstack_test.Response {
    if req.path == "/health" {
        return bloodstack_test.Response.json(200, "{\"status\":\"ok\"}")
    }
    bloodstack_test.Response.text(404, "not found")
}

let client = bloodstack_test.Client.with_handler(app)
let health = client.get("/health")
let verdict = bloodstack_test.expect_status(health, 200, "GET /health")
    .and(bloodstack_test.expect_json_field(health.body, "status", "ok", "health"))
```

Requests build with `get_request` / `post_request` / `put_request` /
`patch_request` / `delete_request` and chain `.with_header(...)`,
`.with_query(...)`, `.with_body(...)`; `req.url()`, `req.header(name)`
(case-insensitive; setting a header replaces any case-variant) and
`req.query_param(name)` read them back. A path may carry a query
string — `client.get("/search?q=a+b")` is path `/search` plus query
`q=a b` (percent-decoded, fragment dropped, path kept verbatim so
`/users/a%2Fb` stays one segment) — and `url()` percent-encodes
query keys/values so a value cannot smuggle extra pairs.
Responses build with `Response.text` / `Response.json` and chain
`.with_header(...)`.

`Client.with_routes()` swaps the handler for a route table:
`client.route("GET", "/users/:id", 200, "user {id}")` captures one
non-empty path segment per `:param` (empty segment, empty or
duplicated param name never matches) and substitutes `{param}` in
the body in a single pass, so a captured value that looks like a
placeholder is inserted verbatim; unmatched requests get a 404
naming the method and path. Either way the client records history
(`request_count`, `last_request`, `verify_requested(method, path)` —
a query string in `path` must match the recorded query exactly), and
`expect_status`, `expect_success`, `expect_header`,
`expect_header_contains`, `expect_body_eq`, `expect_body_contains`
and `expect_json_field` assert on responses. `expect_json_field`
reads a **top-level** field only (a nested same-name field cannot
shadow it), returns string values unescaped, number/boolean/null
as their token, and an object/array value as its raw JSON slice.

## Coverage

Coverage is **measured by instrumentation**, not declared.
`instrument_source(file, source, probe_sink)` rewrites Blood source,
inserting `<probe_sink>("cov:<file>:<line>")` immediately before
every executable statement-start line inside a function/test body,
and returns the instrumented source plus a manifest binding the
file to a digest of the exact original source and its
executable-line set. The sink is caller-supplied (a plain identifier
or dotted path, defined outside the instrumented source) so its
effects match the instrumented code; it must not raise an unhandled
failure at the probe site. Running the instrumented program emits a
probe log; `ingest_probe_log(manifest, log)` folds it back into
`Coverage` and fails closed as a whole on any malformed, foreign, or
non-executable probe line, so a forged or stale log cannot inflate
the percent. `gate_instrumented(minimum_percent, minimum_files)`
accepts only instrumented coverage: manually declared hits never
satisfy it, manual hits on non-executable lines count nothing,
re-declaring cannot shrink the executable denominator, and merging
manual or different-digest coverage into an instrumented file is
skipped rather than laundered. Percent and `uncovered(file)` are
over executable lines. `ci-smoke.sh` proves the whole path end to
end: instrument a sample program, compile and run it, ingest its
real probe log (85.7% lines, 6/7), and reject a forged extra probe.

The transformer refuses rather than guesses: one-line function
bodies, match arms (`=>`), block comments, unterminated strings,
unbalanced braces, a missing leading `namespace`, an already
instrumented source, a sink defined in the instrumented source, and
sources with no executable lines all fail with a `Check` and empty
output. Continuation lines of a multi-line statement are covered by
the statement-start probe, not counted separately. Branch outcomes
are not instrumented: `branch_at(file, line, taken)` remains a
declared model, and `gate_instrumented` gates lines only. The
manifest digest is a non-cryptographic FNV pair — it binds a log to
a source revision against accidents and stale logs, it is not an
attestation that a log was produced by running the program.

The declared model remains for branch outcomes and test doubles:
`declare(file, total_lines)`, `hit(file, line)`, `hit_range`, and
`branch(file, taken)`. It guarantees non-vacuity: no declared lines
is 0.0% (never 100%), `gate()` fails on an empty model at any
minimum or when no line was hit, totals never shrink below lines
already hit, hits/branches for undeclared files and phantom
`branch_at` lines count nothing, an unnamed file cannot be
declared, report names are flattened against line forgery, and
declared totals clamp to `MAX_COVERAGE_LINES`. `gate_full` also
requires recorded branches and a minimum number of declared files.
From either form: `percent(file)`, `branch_percent(file)`,
`overall_percent()`, `uncovered(file)`, `merge(other)`,
`gate(minimum_percent)`, and `report()` / `report_json()`.

```text
coverage report
app.blood: 90.0% lines (9/10), 50.0% branches
  uncovered: 10
overall: 90.0%
```

## Development

```bash
blood check
BLOOD_NO_VERDICT_CACHE=1 blood test   # execute, don't trust cached verdicts
cd examples && blood run     # example exercising every part
bash ci-smoke.sh             # suite (no verdict cache) + example verbatim
                             # + clean consumer + instrument/run/ingest/gate
                             # + verdict-forge probe
# The clean consumer in ci-smoke.sh is the sibling-adoption proof: a
# separate package depending on bloodstack_test by path, exercising
# Suite/fuzz/differential/snapshot/coverage/HTTP through the public
# API. CI (.github/workflows/ci.yml, pinned actions, ubuntu-24.04,
# Blood 0.0.29 + SHA256) runs check + test + this smoke on every push.
```

Requires Blood 0.0.29 (pinned in `workspace.blood`). Blood is
pre-alpha; APIs may change with the language.

## License

MIT.
