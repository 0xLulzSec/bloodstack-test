# Changelog

All notable changes to this package are documented in this file.
The format follows Keep a Changelog, and versions follow semantic versioning.

## [Unreleased]

### Added

- Real coverage instrumentation: `instrument_source(file, source,
  probe_sink)` rewrites Blood source with a probe before every
  executable statement-start line and returns a manifest (source
  digest + executable-line set); `ingest_probe_log(manifest, log)`
  folds a probe log emitted by running the instrumented program
  back into `Coverage`, failing closed as a whole on malformed,
  foreign, or non-executable probes; `gate_instrumented` accepts
  only instrumented coverage (manual hits, denominator games, and
  manual/different-digest merges cannot launder into it).
  `expect_vec_eq_u64` assertion. `ci-smoke.sh` now instruments,
  compiles, runs, ingests, and gates a sample program end to end
  and rejects a forged probe. Transformer refusals (one-line
  bodies, match arms, block comments, unterminated strings,
  sink defined in-source, vacuous sources) and the
  non-cryptographic digest / uninstrumented branches limits are
  documented in README.

### Changed

- Integrated current `main` (Blood 0.0.29 / v0.1.1) into
  `hardening/qc-pass` so the pull request against `main` is
  mergeable, keeping the pinned checkout, checksum-verified Blood
  install, and coverage-instrumentation smoke members. Added
  `.github/CODEOWNERS`; `SHA256SUMS` now covers every tracked file
  except itself, including `.github/workflows/ci.yml`.

## [0.1.1] - 2027-01-01

### Changed

- Workspace toolchain pin moved from Blood 0.0.28 to Blood 0.0.29; package patch version bumped for the 0.0.29 retest. SHA256SUMS regenerated (workflow file excluded; it is landed separately).

## [0.1.0] - 2026-12-31

- Audit fix: `mutate_segments` replaces a whole UTF-8 character
  instead of slicing at `pos + 1` inside a multi-byte character.
  (Full-width i64 shrinker, empty-sequence `Mock.dispatch`, and
  snapshot `=== ` delimiter escaping were already in place and
  are pinned by tests.)

- Differential round 3 (breaking): suite report/log lines are
  flattened (newline/control escapes) so names/messages cannot
  forge `ok`/summary lines, and empty suite/case/skip/group and
  fixture names fail; property/differential runners fail on
  reversed ranges and zero `max_len`/`max_count` (vacuous shapes)
  and shrinking no longer overflows/traps at full i64 width;
  `Mock.verify()` fails when nothing was declared, empty-reply
  sequence stubs (previously an integer-overflow trap) and empty
  prefix/contains patterns never match, and
  `Spy.verify_subsequence([])` fails as vacuous; route params
  require a non-empty segment and a unique non-empty name, body
  template substitution is single-pass (captured `{x}` values are
  not rescanned), request paths split `?query`/`#fragment` with
  percent-decoded query and percent-encoded `url()`, header
  setting replaces case-variants, `verify_requested` compares a
  query string exactly, and `json_field` reads top-level fields
  only with unescaped string values; `branch_at` past the declared
  total and unnamed coverage files count nothing and coverage
  report names are flattened; malformed snapshot stores cannot
  launder through `serialize`/`parse`, `set`/`update`/`reviewed`
  refuse them, identical `set`/`update` still fail while pending,
  and duplicate identical snapshot entries are problems; corpus
  seeds over `max_len` fail in fuzz/lines/differential instead of
  silent truncation or running past the bound, and hex/segment/
  corpus inputs over `MAX_GENERATED` fail.

- Verdict integrity (breaking): `Suite` counters/log, `Spy`/`Mock`
  calls, `Client` history, `Snapshots` entries/recorded, `Coverage`
  internals, `Corpus` seeds, `Rng` state and fixture/factory state
  are now `priv` fields (bare fields were effectively public), read
  via new getters (`passed_count()` etc., `recorded_names()`,
  `resets_count()`); a consumer can no longer rewrite a verdict.
  `Suite.only` must be declared once, before any case, non-empty —
  late/repeated/empty filters are recorded failures; skips respect
  the filter; duplicate case names fail without re-running; an
  unclosed group is not ok; new `ok_strict()`/`exit_code_strict()`
  CI verdict (nothing skipped or filtered) and `Suite.reset()`.
- Snapshots (breaking): first-recorded and `update()`d names stay
  pending — every `check` fails, retries included — until
  `reviewed(name)` or a serialize/review/parse cycle; `update()`
  and `set()` return `Check` and `set()` refuses silent overwrite
  (same for `Fixtures.set`); `accept_new()` can be undone with
  `require_review()`; names are validated; `serialize()` escapes
  header-like body lines (no forged entries) and `parse()` records
  duplicate/junk/invalid-name problems that fail every `check`
  (`verify()` reports them, first duplicate wins).
- Isolation: `Mock.reset()` also clears expectations, strict mode
  and fallback (breaking); new `Client.reset()` clears history.
- Timeout bounds (breaking): property/fuzz/differential runners
  fail on `cases > MAX_CASES` (1,000,000) and fuzz/differential on
  `max_len > MAX_GENERATED` instead of hanging; `truncate_sweep`
  inputs are bounded likewise. Coverage totals clamp to
  `MAX_COVERAGE_LINES`, `hit_range` is bounded by the declared
  total, `gate()` fails on zero hits and non-percent minimums,
  `gate_full` fails with no branches recorded, and branch records
  for undeclared files count nothing (declare first).
- Vacuous assertions fail: empty needle/prefix/suffix, empty
  `expect_contains_all` list, and non-finite or negative
  `expect_near` values/tolerance.
- `ci-smoke.sh` now runs the package suite itself with
  `BLOOD_NO_VERDICT_CACHE=1 BLOOD_JOBS=1` and asserts it executed,
  plus a negative compile probe that a consumer cannot forge a
  suite verdict.

- Anti-vacuum semantics (breaking): empty/all-skipped/all-filtered
  `Suite` is not ok and exits 1; `all_of([])` fails; property and
  fuzz/differential runners fail on `cases == 0` / empty corpus /
  empty alphabet; coverage of nothing is 0.0% and `gate()` fails on
  an empty model at any minimum.
- Coverage: totals never shrink below hit lines (percent ≤ 100),
  hits for undeclared files count nothing, `branch_at` identity
  makes merge idempotent/commutative, `gate_full` adds branch and
  file-count minimums, full JSON escaping of file names,
  `format_percent` clamps to [0.0, 100.0], `Coverage.duplicate`.
- Property: splitmix64 RNG with rejection sampling (no modulo
  bias), whole-UTF-8-character alphabets, raw-bytes generator,
  shrinking for pairs/strings/vectors/bytes, escaped/hex
  counterexamples with seed + case for exact replay.
- New `fuzz.blood`: corpus-seeded deterministic mutation harness
  (`fuzz_bytes`, `fuzz_str`, `truncate_sweep`, `fuzz_segments`).
- Fuzz corpus growth path: hex-lines serialization
  (`Corpus.to_hex_lines` / `parse_hex_corpus` / `Corpus.add_hex`,
  all-or-nothing, counterexample paste-back), `Corpus.add_unique`,
  two-seed `crossover_bytes` (wired into `fuzz_bytes`), and
  line-oriented `fuzz_lines` / `mutate_lines` for header/config
  parsers.
- New `differential.blood`: oracle-vs-subject corpus, verdict,
  generated-bytes, and integer differential checks.
- Example program exits with the suite exit code; `ci-smoke.sh`
  asserts example output verbatim and a clean consumer package;
  `SECURITY.md` added; README corrected (library shape, coverage
  model honesty).

- Library shape for registry listing (bloodbank): removed `entry` from the
  library manifest, declared `caps: []` (smallest true set; see manifest),
  moved the example program to the `examples/` workspace member, and pinned
  the toolchain in `workspace.blood`.

### Added

- Assertions returning composable `Check` values, and a `Suite` runner
  with groups, name filtering, skips and a plain-text report.
- Fixtures: factory-backed values with reset, named string payloads,
  and a deterministic id/email factory.
- Spies wrapping plain functions with call recording and order
  verification; mocks with exact/prefix/contains/any stubs, sequenced
  replies, strict mode and expectation verification.
- Snapshot testing with normalization, line diffs, first-record
  reporting, digit scrubbing, and a serialize/parse document form.
- Seeded property-based checks over integers, pairs, strings and
  vectors, with bisection shrinking and replayable failure messages.
- HTTP test client model: request/response builders, handler and
  route-table clients with `:param` segments, history, and status,
  header, body and flat-JSON assertions.
- Coverage recording and reporting model: line and branch counts,
  uncovered lines, merging, a percent gate, and text/JSON reports.

### Known limitations

- The HTTP client and coverage support are models: coverage records
  and reports hits the caller feeds in and does not instrument code,
  so a percent is only as honest as those hits.

Tested with Blood toolchain 0.0.28.
