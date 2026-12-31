# Changelog

All notable changes to this package are documented in this file.
The format follows Keep a Changelog, and versions follow semantic versioning.

## [Unreleased]

- Library shape for registry listing (bloodbank): removed `entry` from the
  library manifest, declared `caps: []` (smallest true set; see manifest),
  moved the example program to the `examples/` workspace member, and pinned
  the toolchain in `workspace.blood`.

## [0.1.0] - 2026-12-31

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

Tested with Blood toolchain 0.0.28.
