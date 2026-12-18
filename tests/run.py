#!/usr/bin/env python3
"""FableUI test runner.

Builds Library.lua, loads it in a strict mock of Roblox (tests/mock_roblox.lua) inside Lua 5.1 (lupa),
runs examples/demo.lua end to end and then the interaction tests in tests/suite.lua.

    python3 tests/run.py                 # build, run every test in both signal modes
    python3 tests/run.py --mode immediate
    python3 tests/run.py -k slider       # only tests whose name contains "slider"
    python3 tests/run.py --no-build -v   # skip the build, print swallowed errors and lints in full
    python3 tests/run.py --strict-edge   # also fail when an edge-case test (tests/edge.lua) fails
    python3 tests/run.py --gate-only     # only the join-gate tests (tests/gate.lua)

After the main suite, the edge-case suite in tests/edge.lua runs in a fresh mock (one per signal mode).
Its failures document known library bugs: they are reported as warnings and do not change the exit
status unless --strict-edge is given. --no-edge skips it, --edge-only runs only it.

Then the join-gate suite in tests/gate.lua runs, also in a fresh mock per signal mode. Its failures
are real failures. --no-gate skips it, --gate-only runs only it.

The suite runs twice by default: once with Roblox's Immediate signal behaviour and once with Deferred
(events and property-change signals queued until the next resumption point), since games differ.
"""
import argparse
import json
import math
import os
import re
import subprocess
import sys
import time

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TESTS = os.path.join(ROOT, "tests")

# Errors caught by a pcall inside the library that look like real bugs rather than feature detection.
SUSPICIOUS = re.compile(
    r"attempt to|is not a valid member of (?!\"Enum)|Unable to assign|strict mode|cannot be tweened|"
    r"no property named|expected, got|invalid argument|is locked|circular reference"
)


class SourceMap:
    """Maps Library.lua line numbers back to src/<file>.lua lines using the build markers."""

    def __init__(self, library_text):
        self.ranges = []
        for index, line in enumerate(library_text.split("\n"), start=1):
            match = re.match(r"^-- ==== (.+?) ====$", line)
            if match:
                self.ranges.append((index, match.group(1)))

    def locate(self, line):
        current = None
        for start, name in self.ranges:
            if start < line:
                current = (name, line - start)
            else:
                break
        return current

    def rewrite(self, text):
        def repl(match):
            line = int(match.group(1))
            where = self.locate(line)
            return f"src/{where[0]}:{where[1]}" if where else match.group(0)
        return re.sub(r"(?<![\w/])Library\.lua:(\d+)", repl, str(text))


def build():
    result = subprocess.run(["bash", os.path.join(ROOT, "tools", "build.sh")], cwd=ROOT, capture_output=True, text=True)
    if result.returncode != 0:
        print(result.stdout + result.stderr)
        raise SystemExit("build failed")
    return result.stdout.strip()


def make_host(runtime):
    lua_type = lua51.lua_type

    def to_py(value, typeof, depth=0):
        if depth > 64:
            raise ValueError("tables cannot be cyclic")
        kind = lua_type(value)
        if kind is None:
            if isinstance(value, float):
                if math.isnan(value) or math.isinf(value):
                    raise ValueError("cannot encode NaN or infinity")
                if value.is_integer():
                    return int(value)
            return value
        if kind == "table":
            tname = typeof(value)
            if tname != "table":
                raise ValueError(f"Cannot convert a {tname} to JSON")
            keys = list(value.keys())
            if not keys:
                return []
            if all(isinstance(k, (int, float)) and float(k).is_integer() for k in keys):
                ints = sorted(int(k) for k in keys)
                if ints == list(range(1, len(ints) + 1)):
                    return [to_py(value[i], typeof, depth + 1) for i in ints]
            if all(isinstance(k, str) for k in keys):
                return {k: to_py(value[k], typeof, depth + 1) for k in keys}
            raise ValueError("Cannot convert mixed or non-array tables: keys must be strings")
        raise ValueError(f"Cannot convert a {kind} to JSON")

    def to_lua(value):
        if isinstance(value, dict):
            table = runtime.table()
            for key, item in value.items():
                if item is not None:
                    table[key] = to_lua(item)
            return table
        if isinstance(value, list):
            table = runtime.table()
            for index, item in enumerate(value, start=1):
                if item is not None:
                    table[index] = to_lua(item)
            return table
        return value

    def json_encode(value, typeof):
        try:
            return True, json.dumps(to_py(value, typeof), separators=(",", ":"), ensure_ascii=False)
        except Exception as exc:  # reported to Lua as a JSONEncode error
            return False, str(exc)

    def json_decode(text):
        try:
            return True, to_lua(json.loads(text))
        except Exception as exc:
            return False, str(exc)

    def read_repo_file(rel):
        rel = str(rel)
        if ".." in rel or rel.startswith("/"):
            return None
        path = os.path.join(ROOT, rel)
        if not os.path.isfile(path):
            return None
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        if rel == "Library.lua":
            # Test instrumentation only: expose the private namespace without shifting line numbers.
            index = text.rfind("\nreturn Library")
            if index != -1:
                text = text[:index] + "\nLibrary.__test_Fable = Fable return Library" + text[index + len("\nreturn Library"):]
        return text

    host = runtime.table()
    host.json_encode = json_encode
    host.json_decode = json_decode
    host.read_repo_file = read_repo_file
    return host


def lua_list(table):
    if table is None:
        return []
    out = []
    index = 1
    while table[index] is not None:
        out.append(table[index])
        index += 1
    return out


def run_mode(mode, selected, verbose, smap, suite="suite.lua"):
    runtime = lua51.LuaRuntime(unpack_returned_tuples=True, encoding="utf-8")
    loader = runtime.eval("function(src, name) local fn, err = loadstring(src, name) if not fn then error(err, 0) end return fn end")
    with open(os.path.join(TESTS, "mock_roblox.lua"), encoding="utf-8") as handle:
        factory = loader(handle.read(), "=mock_roblox.lua")()
    M = factory(make_host(runtime))
    M.deferredEvents = mode == "deferred"
    with open(os.path.join(TESTS, suite), encoding="utf-8") as handle:
        suite_fn = loader(handle.read(), "=" + suite)
    runtime.globals().setfenv(suite_fn, M.testEnv)
    tests = lua_list(suite_fn()(M))

    results = []
    swallowed_all = []
    seen = {"errors": 0, "warnings": 0, "swallowed": 0}
    for test in tests:
        name = test.name
        if selected and not any(s.lower() in name.lower() for s in selected):
            continue
        started = time.time()
        ok, err = M.run(test.fn)
        elapsed = time.time() - started
        problems = []
        if not ok:
            problems.append(smap.rewrite(err))
        errors = lua_list(M.errors)
        for entry in errors[seen["errors"]:]:
            problems.append(f"error in {entry.kind}: " + smap.rewrite(entry.msg))
        seen["errors"] = len(errors)
        warnings = lua_list(M.warnings)
        for entry in warnings[seen["warnings"]:]:
            text = smap.rewrite(f"{entry.msg}  (warn at {entry.at})")
            if "callback error" in entry.msg:
                problems.append("library warned: " + text)
            elif verbose:
                print(f"    [warn] {text}")
        seen["warnings"] = len(warnings)
        swallowed = lua_list(M.swallowed)
        for entry in swallowed[seen["swallowed"]:]:
            msg = smap.rewrite(entry.msg)
            swallowed_all.append((name, msg, smap.rewrite(entry.trace)))
            if SUSPICIOUS.search(entry.msg) and "HttpGet failed" not in entry.msg:
                problems.append("pcall swallowed: " + msg + "\n        " + smap.rewrite(entry.trace).replace("\n", "\n        "))
        seen["swallowed"] = len(swallowed)
        results.append((name, not problems, problems, elapsed))
        status = "PASS" if not problems else "FAIL"
        print(f"  [{status}] {name}  ({elapsed:.2f}s)")
        for problem in problems:
            print("        " + problem.replace("\n", "\n        "))

    lints = lua_list(M.lints)
    return results, swallowed_all, lints, M


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--mode", choices=["immediate", "deferred", "both"], default="both")
    parser.add_argument("-k", dest="selected", action="append", help="only run tests whose name contains this")
    parser.add_argument("--no-build", action="store_true", help="use the existing Library.lua")
    parser.add_argument("-v", "--verbose", action="store_true", help="print warnings, swallowed errors and lints in full")
    parser.add_argument("--strict-edge", action="store_true", help="edge-case failures (tests/edge.lua) fail the run")
    parser.add_argument("--no-edge", action="store_true", help="skip tests/edge.lua")
    parser.add_argument("--edge-only", action="store_true", help="run only tests/edge.lua")
    parser.add_argument("--no-gate", action="store_true", help="skip tests/gate.lua")
    parser.add_argument("--gate-only", action="store_true", help="run only tests/gate.lua")
    args = parser.parse_args()
    has_edge = os.path.isfile(os.path.join(TESTS, "edge.lua"))
    has_gate = os.path.isfile(os.path.join(TESTS, "gate.lua"))
    suites = [] if args.edge_only or args.gate_only else ["suite.lua"]
    if has_edge and not args.no_edge and not args.gate_only:
        suites.append("edge.lua")
    if has_gate and not args.no_gate and not args.edge_only:
        suites.append("gate.lua")

    os.chdir(ROOT)
    if not args.no_build:
        print(build())
    with open(os.path.join(ROOT, "Library.lua"), encoding="utf-8") as handle:
        smap = SourceMap(handle.read())

    modes = ["immediate", "deferred"] if args.mode == "both" else [args.mode]
    summary = []
    lint_report = {}
    for suite, mode in [(name, m) for name in suites for m in modes]:
        if suite == "suite.lua":
            label = mode
            print(f"\n== {label} signal behaviour ==")
        elif suite == "gate.lua":
            label = f"gate/{mode}"
            print(f"\n== join gate ({suite}), {mode} signal behaviour ==")
        else:
            label = f"edge/{mode}"
            print(f"\n== edge cases ({suite}), {mode} signal behaviour ==")
        results, swallowed, lints, M = run_mode(mode, args.selected, args.verbose, smap, suite)
        summary.append((label, results))
        for entry in lints:
            key = (entry.kind, smap.rewrite(entry.msg), smap.rewrite(entry.trace))
            lint_report[key] = lint_report.get(key, 0) + int(entry.count)
        if args.verbose and swallowed:
            print("\n  errors swallowed by pcall (informational):")
            for name, msg, trace in swallowed:
                print(f"    - [{name}] {msg}")
        reads = dict(M.optionalReads.items()) if M.optionalReads else {}
        if args.verbose and reads:
            print("  optional executor globals read (nil here): " + ", ".join(sorted(reads)))
        notes = lua_list(M.notes) if M.notes else []
        for note in dict.fromkeys(notes):
            print("  note: " + str(note))

    if lint_report:
        print("\n== lints (legal in Roblox, worth a look) ==")
        items = sorted(lint_report.items())
        shown = items if args.verbose else items[:25]
        for (kind, msg, trace), count in shown:
            print(f"  [{kind}] {msg}  x{count}\n      at {trace}")
        if len(items) > len(shown):
            print(f"  ... {len(items) - len(shown)} more (use -v)")

    print("\n== summary ==")
    failed = 0
    edge_failed = 0
    for mode, results in summary:
        edge = mode.startswith("edge/")
        passed = sum(1 for r in results if r[1])
        if edge:
            edge_failed += len(results) - passed
        else:
            failed += len(results) - passed
        print(f"  {mode:14s}: {passed}/{len(results)} passed" + ("  (edge cases)" if edge else ""))
        for name, ok, problems, _ in results:
            if not ok:
                first = problems[0].split("\n")[0]
                print(f"     {'WARN' if edge and not args.strict_edge else 'FAIL'} {name}: {first[:300]}")
    if edge_failed:
        if args.strict_edge:
            failed += edge_failed
        else:
            print(f"  edge cases: {edge_failed} failing (known library bugs; warnings only, use --strict-edge to fail)")
    print("  RESULT: " + ("PASS" if failed == 0 else f"FAIL ({failed} failing)"))
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
