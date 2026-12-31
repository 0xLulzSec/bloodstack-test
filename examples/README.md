# Example

`main.blood` here is a runnable tour: a grouped suite over
assertions, a spy, a resetting fixture, a snapshot, a seeded property,
an HTTP handler client, and a coverage summary (a model fed
by hand in the example, not a measurement). The program exits with
the suite exit code: a failing or vacuous suite exits nonzero.

```bash
cd examples && blood run
```

```text
# example
ok assertions > arithmetic
ok assertions > strings
ok mocks and fixtures > spy order
ok mocks and fixtures > fixture resets
ok snapshot and property > snapshot
ok snapshot and property > addition commutes
ok http > health
ok http > echo
8 passed, 0 failed, 0 skipped, 0 filtered
coverage report
app.blood: 90.0% lines (9/10), 50.0% branches
  uncovered: 10
overall: 90.0%
```
