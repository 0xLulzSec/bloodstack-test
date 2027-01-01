#!/usr/bin/env bash
# CI smoke for bloodstack-test: the package's own test suite run for
# real (verdict cache bypassed, one worker, so a green result means
# the tests executed in this run), example output verbatim with a
# real exit code, a clean consumer package exercising the suite,
# fuzz, and differential harnesses through a path dependency, a
# real instrumentation run (instrument -> run -> ingest -> gate),
# and a negative compile probe proving verdict state is not forgeable
# from a consumer namespace.
set -u
export PATH="$HOME/.blood/bin:$PATH"
BLOOD_BIN="${BLOOD_BIN:-blood}"
cd "$(dirname "$0")" || exit 1
TMP="$(mktemp -d /tmp/bloodstack-test-smoke.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
fails=0

BLOOD_NO_VERDICT_CACHE=1 BLOOD_JOBS=1 timeout 600 "$BLOOD_BIN" test > "$TMP/suite.txt" 2>&1
rc=$?
[ "$rc" -eq 0 ] || { echo "SMOKE FAIL: blood test exit $rc"; cat "$TMP/suite.txt"; fails=$((fails+1)); }
grep -Eq "executed=[1-9][0-9]* passed=[1-9][0-9]* failed=0 skipped=0 refused=0" "$TMP/suite.txt" \
  || { echo "SMOKE FAIL: blood test did not execute cleanly"; cat "$TMP/suite.txt"; fails=$((fails+1)); }
grep -q "cached=" "$TMP/suite.txt" \
  && { echo "SMOKE FAIL: verdict cache was used despite BLOOD_NO_VERDICT_CACHE=1"; cat "$TMP/suite.txt"; fails=$((fails+1)); }

(cd examples && timeout 300 "$BLOOD_BIN" run) > "$TMP/example.txt" 2>&1
rc=$?
[ "$rc" -eq 0 ] || { echo "SMOKE FAIL: example exit $rc"; cat "$TMP/example.txt"; fails=$((fails+1)); }
cat > "$TMP/expected-example.txt" <<'EOF'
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
EOF
diff -u "$TMP/expected-example.txt" "$TMP/example.txt" \
  || { echo "SMOKE FAIL: example output drifted from README"; fails=$((fails+1)); }

mkdir -p "$TMP/ws/consumer" "$TMP/ws/instrument" "$TMP/ws/instrumented" "$TMP/ws/ingest"
cp -r "$PWD" "$TMP/ws/bloodstack-test"
cat > "$TMP/ws/workspace.blood" <<'EOF'
Workspace {
    members: ["consumer", "instrument", "instrumented", "ingest", "bloodstack-test"]
    toolchain: "0.0.29"
}
EOF
# Stub members so the workspace loads before the instrumentation
# section below fills them in; namespaces are unique per member.
for pkg in instrument ingest; do
  cat > "$TMP/ws/$pkg/package.blood" <<EOF
Package {
    name: "${pkg}_app"
    version: "0.1.0"
    entry: "${pkg}.main"
    caps: [.Stdio]
    deps: [
        Dep { name: "bloodstack_test", source: .Path { path: "../bloodstack-test" }, caps: [] }
    ]
}
EOF
  printf 'namespace %s\n\npub fn main() -> u8 {\n    0\n}\n' "$pkg" > "$TMP/ws/$pkg/main.blood"
done
cat > "$TMP/ws/instrumented/package.blood" <<'EOF'
Package {
    name: "instrumented_app"
    version: "0.1.0"
    entry: "app.main"
    caps: [.Stdio]
    deps: []
}
EOF
printf 'namespace app\n\npub fn main() -> u8 {\n    0\n}\n' > "$TMP/ws/instrumented/main.blood"
cat > "$TMP/ws/consumer/package.blood" <<'EOF'
Package {
    name: "test_consumer"
    version: "0.1.0"
    entry: "consumer.main"
    caps: [.Stdio]
    deps: [
        Dep { name: "bloodstack_test", source: .Path { path: "../bloodstack-test" }, caps: [] }
    ]
}
EOF
cat > "$TMP/ws/consumer/main.blood" <<'EOF'
namespace consumer

fn frame_ok(data: Vec<u8>) -> bloodstack_test.Check {
    if data.len() > 64 {
        return bloodstack_test.check_fail("oversized")
    }
    bloodstack_test.check_pass()
}

fn instrumented_ok() -> bloodstack_test.Check {
    let inst = bloodstack_test.instrument_source("app.blood", "namespace app\nfn f() -> u64 {\n    let x = 1\n    x\n}\n", "probe")
    if !inst.check.ok {
        return inst.check
    }
    let ing = bloodstack_test.ingest_probe_log(inst.manifest, "cov:app.blood:3\ncov:app.blood:4\n")
    let forged = bloodstack_test.ingest_probe_log(inst.manifest, "cov:app.blood:1\n")
    bloodstack_test.expect_true(ing.check.ok && ing.coverage.gate_instrumented(100.0, 1).ok && !forged.check.ok, "instrumented coverage")
}

fn headers() -> Vec<str> {
    let corpus = Vec.new<str>()
    corpus.push("Host: example.test\nContent-Length: 5\n")
    corpus.push("Accept: text/plain\n")
    corpus
}

pub fn main() -> u8 needs { std.sys.Stdio } fails { std.sys.IoError } {
    let suite = bloodstack_test.Suite.new("consumer")
    suite.case("arithmetic", || bloodstack_test.expect_eq_i64(2 + 2, 4, "sum"))
    let corpus = bloodstack_test.Corpus.new()
    corpus.add_str("seed-frame")
    suite.case("fuzz bounded", || bloodstack_test.fuzz_bytes(7, 100, 64, corpus, frame_ok))
    suite.case("differential", || bloodstack_test.differential_i64(7, 100, -50, 50, | n | n * 2, | n | n + n))
    suite.case("vacuous gate fails", || bloodstack_test.expect_false(bloodstack_test.Coverage.new().gate(0.0).ok, "empty coverage"))
    let parsed = bloodstack_test.parse_hex_corpus("# checked-in corpus\nhex:73656564\nhex:\n")
    suite.case("hex corpus parses", || bloodstack_test.expect_true(parsed.check.ok && parsed.corpus.len() == 2, "hex corpus"))
    suite.case("fuzz lines bounded", || bloodstack_test.fuzz_lines(7, 100, 128, headers(), | text | if text.len() > 128 { bloodstack_test.check_fail("oversized") } else { bloodstack_test.check_pass() }))
    let snaps = bloodstack_test.Snapshots.new()
    let first = snaps.check("greeting", "hello\n")
    let retry = snaps.check("greeting", "hello\n")
    suite.case("snapshot pending until reviewed", || bloodstack_test.expect_true(!first.ok && !retry.ok && snaps.reviewed("greeting").ok && snaps.check("greeting", "hello\n").ok, "pending"))
    let strict_ok = suite.ok_strict() && suite.failed_count() == 0 && suite.filtered_count() == 0
    suite.case("strict verdict and counters", || bloodstack_test.expect_true(strict_ok, "strict"))
    let routes = bloodstack_test.Client.with_routes()
    routes.route("GET", "/search", 200, "found")
    let found = routes.get("/search?q=a+b")
    suite.case("r3 query route and json top level", || bloodstack_test.expect_true(found.status == 200 && routes.verify_requested("GET", "/search?q=a%20b").ok && bloodstack_test.expect_json_field("{\"a\":{\"name\":\"evil\"},\"name\":\"good\"}", "name", "good", "json").ok && !bloodstack_test.Mock.new("m").verify().ok, "r3"))
    suite.case("instrumented coverage", || instrumented_ok())
    std.sys.Stdio.write_out(suite.report())?
    suite.exit_code_strict().to_u8()
}
EOF
(cd "$TMP/ws/consumer" && timeout 300 "$BLOOD_BIN" run) > "$TMP/consumer.txt" 2>&1
rc=$?
[ "$rc" -eq 0 ] || { echo "SMOKE FAIL: consumer exit $rc"; cat "$TMP/consumer.txt"; fails=$((fails+1)); }
grep -q "10 passed, 0 failed, 0 skipped, 0 filtered" "$TMP/consumer.txt" \
  || { echo "SMOKE FAIL: consumer report"; cat "$TMP/consumer.txt"; fails=$((fails+1)); }

# Real instrumentation end to end: instrument a sample program with
# the public API, compile and run the instrumented source (probe
# sink in a separate, uninstrumented file), then ingest the emitted
# probe log against the manifest and gate it. A forged extra probe
# must fail the ingest.
cat > "$TMP/ws/instrument/main.blood" <<'EOF'
namespace instrument

pub fn main() -> u8 needs { std.sys.Stdio } fails { std.sys.IoError } {
    let src = "namespace app\nfn classify(n: i64) -> str needs { std.sys.Stdio } fails { std.sys.IoError } {\n    if n > 0 {\n        return \"pos\"\n    }\n    \"neg\"\n}\npub fn main() -> u8 needs { std.sys.Stdio } fails { std.sys.IoError } {\n    let label = classify(1)?\n    std.sys.Stdio.write_out(label)?\n    std.sys.Stdio.write_out(\"\\n\")?\n    0\n}\n"
    let inst = bloodstack_test.instrument_source("app.blood", src, "probe")
    if !inst.check.ok {
        std.sys.Stdio.write_out(inst.check.message)?
        return 1
    }
    std.sys.Stdio.write_out(inst.manifest)?
    std.sys.Stdio.write_out("===SOURCE===\n")?
    std.sys.Stdio.write_out(inst.source)?
    0
}
EOF
(cd "$TMP/ws/instrument" && timeout 300 "$BLOOD_BIN" run) > "$TMP/instrument.txt" 2>&1
rc=$?
[ "$rc" -eq 0 ] || { echo "SMOKE FAIL: instrument exit $rc"; cat "$TMP/instrument.txt"; fails=$((fails+1)); }
awk '/^===SOURCE===$/{f=1;next} !f' "$TMP/instrument.txt" > "$TMP/manifest.txt"
awk '/^===SOURCE===$/{f=1;next} f' "$TMP/instrument.txt" > "$TMP/ws/instrumented/main.blood"
grep -q 'probe("cov:app.blood:' "$TMP/ws/instrumented/main.blood" \
  || { echo "SMOKE FAIL: instrumented source has no probes"; cat "$TMP/instrument.txt"; fails=$((fails+1)); }
cat > "$TMP/ws/instrumented/probe.blood" <<'EOF'
namespace app

fn probe(line: str) needs { std.sys.Stdio } {
    try { std.sys.Stdio.write_out("\n${line}\n")? } catch { std.sys.IoError { .. } => () }
}
EOF
(cd "$TMP/ws/instrumented" && timeout 300 "$BLOOD_BIN" run) > "$TMP/instrumented.txt" 2>&1
rc=$?
[ "$rc" -eq 0 ] || { echo "SMOKE FAIL: instrumented run exit $rc"; cat "$TMP/instrumented.txt"; fails=$((fails+1)); }
grep -qx "pos" "$TMP/instrumented.txt" \
  || { echo "SMOKE FAIL: instrumented program output"; cat "$TMP/instrumented.txt"; fails=$((fails+1)); }
grep '^cov:' "$TMP/instrumented.txt" > "$TMP/cov.log" || true
[ -s "$TMP/cov.log" ] || { echo "SMOKE FAIL: no probe log emitted"; cat "$TMP/instrumented.txt"; fails=$((fails+1)); }
manifest_esc="$(awk '{printf "%s\\n", $0}' "$TMP/manifest.txt")"
log_esc="$(awk '{printf "%s\\n", $0}' "$TMP/cov.log")"
cat > "$TMP/ws/ingest/main.blood" <<EOF
namespace ingest

pub fn main() -> u8 needs { std.sys.Stdio } fails { std.sys.IoError } {
    let ing = bloodstack_test.ingest_probe_log("$manifest_esc", "$log_esc")
    let forged = bloodstack_test.ingest_probe_log("$manifest_esc", "${log_esc}cov:app.blood:999\\n")
    std.sys.Stdio.write_out(ing.coverage.report())?
    if ing.check.ok && ing.coverage.gate_instrumented(80.0, 1).ok && !forged.check.ok {
        return 0
    }
    1
}
EOF
(cd "$TMP/ws/ingest" && timeout 300 "$BLOOD_BIN" run) > "$TMP/ingest.txt" 2>&1
rc=$?
[ "$rc" -eq 0 ] || { echo "SMOKE FAIL: probe ingest/gate exit $rc"; cat "$TMP/ingest.txt"; cat "$TMP/cov.log"; fails=$((fails+1)); }
grep -q "app.blood: 85.7% lines (6/7)" "$TMP/ingest.txt" \
  || { echo "SMOKE FAIL: instrumented coverage percent"; cat "$TMP/ingest.txt"; fails=$((fails+1)); }

# Negative probe: rewriting a suite verdict from a consumer
# namespace must not compile.
cat > "$TMP/ws/consumer/main.blood" <<'EOF'
namespace consumer

pub fn main() -> u8 needs { std.sys.Stdio } fails { std.sys.IoError } {
    let suite = bloodstack_test.Suite.new("forge")
    suite.case("bad", || bloodstack_test.check_fail("boom"))
    suite.failed = 0
    suite.passed = 99
    suite.exit_code().to_u8()
}
EOF
(cd "$TMP/ws/consumer" && timeout 300 "$BLOOD_BIN" run) > "$TMP/forge.txt" 2>&1
rc=$?
[ "$rc" -ne 0 ] || { echo "SMOKE FAIL: consumer could forge suite verdict"; cat "$TMP/forge.txt"; fails=$((fails+1)); }

echo "test smoke: $fails failure(s)"
[ "$fails" -eq 0 ]
