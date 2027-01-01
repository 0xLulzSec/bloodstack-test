# Security Policy

bloodstack-test is a testing framework for Blood Lang.
It is pre-alpha software; do not treat a green result from it as a
security audit of your own code. A green result is only as strong
as the gate you run: prefer `exit_code_strict()` in CI (nothing
skipped or filtered), run `blood test` with
`BLOOD_NO_VERDICT_CACHE=1` so verdicts execute instead of replaying
from cache, and give fuzz/property targets their own process with
a CI timeout — a hanging target cannot be preempted from inside
the library. Framework instances are not safe to share across
parallel tests; use one instance per test.

## Reporting a vulnerability

Please report vulnerabilities privately through the repository's
GitHub private vulnerability reporting / security advisory flow
rather than a public issue, so a fix can ship before details are
public. You can also reach the maintainer at anonymous@rebirth666.com.
Include the affected version, the Blood toolchain version,
and a minimal reproduction.

Maintainer capacity is a single person: acknowledgement may take up
to 7 days, confirmation up to 14 days, and a fix up to 90 days for
non-critical issues. Critical, actively exploitable issues are
prioritized ahead of that schedule.

## Supported versions

Only the latest tagged release is supported. Until the first tag is
published, only the current `main` is supported and no version is
labeled shipped.
