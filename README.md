# bloodstack-test

A testing framework in **pure Blood Lang**: assertions that return
values, suites with groups and filters, fixtures, mocks and spies,
snapshot testing, seeded property-based checks, an HTTP test client
model, and a coverage recording and reporting model. No FFI, no
dependencies: one Blood package, one binary.

Every assertion returns a `Check` instead of aborting, so checks
compose with `.and(...)`, `all_of` and `any_of`, and a `Suite` case is
just a closure returning one. Failure messages always carry the label,
the expected value and the actual value.

## Install

```bash
blood pkg add github:0xLulzSec/bloodstack-test@v0.1.0 --name bloodstack_test
```

Or vendor the package and add it as a path dependency in `package.blood`.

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
needle (the rest count as filtered), `suite.ok()` and
`suite.exit_code()` summarize the run, and native `test` blocks can
assert on `Check.ok` directly when a suite is more than a test needs.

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
state. `Fixtures` holds named string payloads (seed data, canned
documents) with `set` / `get` / `expect`. `Factory` mints deterministic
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
calls in strict mode.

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

A name seen for the first time is recorded and reported as a failure,
so unreviewed output is never blessed silently; `accept_new()` opts
into recording quietly, and `update(name, actual)` is the deliberate
refresh path. `serialize()` / `Snapshots.parse(text)` round-trip the
store as one plain-text document (`=== name` headers, names sorted)
that lives comfortably under version control. `scrub_digits(text)`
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

`for_all_i64`, `for_all_pair_i64`, `for_all_str` and `for_all_vec_i64`
run a property over generated cases. An integer counterexample shrinks
toward the range floor by bisection, and every failure message carries
the seed and case index, so the exact run replays from the message
alone.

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
(case-insensitive) and `req.query_param(name)` read them back.
Responses build with `Response.text` / `Response.json` and chain
`.with_header(...)`.

`Client.with_routes()` swaps the handler for a route table:
`client.route("GET", "/users/:id", 200, "user {id}")` captures one path
segment per `:param` and substitutes `{param}` in the body; unmatched
requests get a 404 naming the method and path. Either way the client
records history (`request_count`, `last_request`,
`verify_requested(method, path)`), and `expect_status`,
`expect_success`, `expect_header`, `expect_header_contains`,
`expect_body_eq`, `expect_body_contains` and `expect_json_field`
(flat string, number and boolean fields) assert on responses.

## Coverage

Coverage is a recording and reporting model fed explicitly:
`declare(file, total_lines)` registers a file, `hit(file, line)` and
`hit_range` record executed lines from instrumentation points or a
runner, and `branch(file, taken)` counts branch outcomes. From there:
`percent(file)`, `branch_percent(file)`, `overall_percent()`,
`uncovered(file)`, `merge(other)` to fold runs together,
`gate(minimum_percent)` as a build-gating `Check`, and `report()` /
`report_json()` for output.

```text
coverage report
app.blood: 90.0% lines (9/10), 50.0% branches
  uncovered: 10
overall: 90.0%
```

## Development

```bash
blood check
blood test    # 33 tests of the framework itself
cd examples && blood run     # example exercising every part
```

Requires Blood 0.0.28+. Blood is pre-alpha; APIs may change with the language.

## License

MIT.
