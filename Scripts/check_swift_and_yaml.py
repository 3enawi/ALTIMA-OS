#!/usr/bin/env python3
"""Proper Swift lexical brace/paren/bracket validator + YAML & project.yml cross-check."""

import json
import os
import re
import sys


def check_swift(path: str):
    s = open(path, encoding="utf-8").read()
    i, n = 0, len(s)
    stack = []
    line = 1
    errors = []

    def skip_interp():
        nonlocal i, line
        # assumes currently just after \(
        d = 1
        while i < n and d > 0:
            c = s[i]
            if c == "\n":
                line += 1
            if s.startswith("//", i):
                end = s.find("\n", i)
                i = n if end == -1 else end
                continue
            if c == '"':
                skip_string()
                continue
            if c == "(":
                d += 1
            elif c == ")":
                d -= 1
            i += 1

    def skip_string():
        nonlocal i, line
        if s.startswith('"""', i):
            i += 3
            while i < n:
                if s.startswith('"""', i):
                    i += 3
                    return
                if s[i] == "\\" and i + 1 < n:
                    if s[i + 1] == "(":
                        i += 2
                        skip_interp()
                        continue
                    if s[i + 1] == "\n":
                        line += 1
                    i += 2
                    continue
                if s[i] == "\n":
                    line += 1
                i += 1
            errors.append("Unclosed multiline string")
            return

        i += 1
        while i < n:
            if s[i] == "\\" and i + 1 < n:
                if s[i + 1] == "(":
                    i += 2
                    skip_interp()
                    continue
                if s[i + 1] == "\n":
                    line += 1
                i += 2
                continue
            if s[i] == '"':
                i += 1
                return
            if s[i] == "\n":
                line += 1
            i += 1
        errors.append("Unclosed string literal")

    while i < n:
        c = s[i]
        if c == "\n":
            line += 1
            i += 1
            continue
        if s.startswith("//", i):
            end = s.find("\n", i)
            i = n if end == -1 else end
            continue
        if s.startswith("/*", i):
            depth = 1
            i += 2
            while i < n and depth > 0:
                if s[i] == "\n":
                    line += 1
                if s.startswith("/*", i):
                    depth += 1
                    i += 2
                elif s.startswith("*/", i):
                    depth -= 1
                    i += 2
                else:
                    i += 1
            continue
        if s.startswith('#"', i):
            i += 2
            while i < n and not s.startswith('"#', i):
                if s[i] == "\n":
                    line += 1
                i += 1
            i += 2
            continue
        if c == '"':
            skip_string()
            continue
        if c in "({[":
            stack.append((c, line))
        elif c in ")}]":
            match = {")": "(", "}": "{", "]": "["}[c]
            if not stack or stack[-1][0] != match:
                errors.append(f"Mismatch '{c}' at line {line} (stack top: {stack[-1] if stack else None})")
            else:
                stack.pop()
        i += 1

    if stack:
        errors.append(f"Unclosed at EOF: {stack[:5]}")
    return errors


def check_tabs_and_paths(root: str):
    errors = []
    for yml_rel in ("project.yml", os.path.join(".github", "workflows", "ci.yml")):
        full = os.path.join(root, yml_rel)
        text = open(full, encoding="utf-8").read()
        for idx, l in enumerate(text.splitlines(), 1):
            if "\t" in l:
                errors.append(f"TAB char in {yml_rel}:{idx}")
    # Optional PyYAML parse
    try:
        import yaml  # type: ignore
        for yml_rel in ("project.yml", os.path.join(".github", "workflows", "ci.yml")):
            with open(os.path.join(root, yml_rel), encoding="utf-8") as f:
                data = yaml.safe_load(f)
            if not isinstance(data, dict):
                errors.append(f"YAML root not dict: {yml_rel}")
        print("OK: PyYAML parsed project.yml and ci.yml cleanly.")
    except ImportError:
        print("INFO: PyYAML not installed; verified UTF-8 + zero tab chars.")

    # Verify project.yml source/resource paths exist
    proj = open(os.path.join(root, "project.yml"), encoding="utf-8").read()
    for m in re.finditer(r"^\s*-\s*path:\s*(.+)$", proj, re.MULTILINE):
        rel = m.group(1).strip()
        target = os.path.join(root, rel)
        if not os.path.exists(target):
            errors.append(f"project.yml path missing: {rel}")

    # Verify MARKETING_VERSION matches CFBundleShortVersionString in both targets
    mv = re.search(r'(?m)^\s*MARKETING_VERSION:\s*"?([^"\s]+)"?\s*$', proj)
    if not mv or not re.match(r"^\d+\.\d+(?:\.\d+)?$", mv.group(1)):
        errors.append(f"project.yml MARKETING_VERSION invalid or missing: {mv.group(1) if mv else None}")
    else:
        expected_ver = mv.group(1)
        bundle_vers = re.findall(r'(?m)^\s*CFBundleShortVersionString:\s*"?([^"\s]+)"?\s*$', proj)
        if len(bundle_vers) < 2 or any(v != expected_ver for v in bundle_vers):
            errors.append(f"CFBundleShortVersionString mismatch vs MARKETING_VERSION ({expected_ver}): {bundle_vers}")

    # Verify source.json schema skeleton
    source_path = os.path.join(root, "source.json")
    if os.path.exists(source_path):
        try:
            with open(source_path, encoding="utf-8") as fh:
                src = json.load(fh)
            if src.get("identifier") != "com.altimaos.source":
                errors.append(f"source.json identifier unexpected: {src.get('identifier')}")
            app_ids = [a.get("bundleIdentifier") for a in src.get("apps", [])]
            for req_id in ("com.altimaos.infotainment", "com.altimaos.link"):
                if req_id not in app_ids:
                    errors.append(f"source.json missing app: {req_id}")
        except Exception as exc:
            errors.append(f"source.json invalid JSON: {exc}")

    # Verify shell scripts use LF only & contain no BSD-incompatible '\s' inside sed expressions
    shell_targets = []
    scripts_dir = os.path.join(root, "Scripts")
    if os.path.isdir(scripts_dir):
        for fn in os.listdir(scripts_dir):
            if fn.endswith(".sh"):
                shell_targets.append(os.path.join(scripts_dir, fn))
    ci_path = os.path.join(root, ".github", "workflows", "ci.yml")
    if os.path.exists(ci_path):
        shell_targets.append(ci_path)

    for sp in shell_targets:
        rel_sp = os.path.relpath(sp, root)
        raw = open(sp, "rb").read()
        if sp.endswith(".sh") and b"\r" in raw:
            errors.append(f"CRLF line ending found in shell script: {rel_sp}")
        text = raw.decode("utf-8")
        for idx, l in enumerate(text.splitlines(), 1):
            if re.search(r"\bsed\b", l) and r"\s" in l:
                errors.append(f"BSD-incompatible '\\s' in sed command at {rel_sp}:{idx}")

    return errors


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    bad = 0
    swift_count = 0
    type_defs = {}

    for dp, _, fns in os.walk(root):
        if ".git" in dp.split(os.sep):
            continue
        for fn in fns:
            if fn.endswith(".swift"):
                swift_count += 1
                p = os.path.join(dp, fn)
                rel = os.path.relpath(p, root)
                errs = check_swift(p)
                if errs:
                    bad += 1
                    print(f"SWIFT FAIL: {rel} -> {errs}")
                content = open(p, encoding="utf-8").read()
                for m in re.finditer(r"(?m)^(?:public\s+|internal\s+|private\s+|final\s+)*(?:struct|class|enum|protocol|actor)\s+([A-Za-z_][A-Za-z0-9_]*)", content):
                    name = m.group(1)
                    if name in ("CodingKeys", "MessageType", "Keys", "Coordinator", "PlayerContainerView"):
                        continue
                    if name in type_defs and os.path.dirname(type_defs[name]) != os.path.dirname(rel):
                        print(f"INFO: Shared/duplicate type name '{name}' in {type_defs[name]} and {rel}")
                    type_defs[name] = rel

    yml_errs = check_tabs_and_paths(root)
    for e in yml_errs:
        bad += 1
        print(f"YAML FAIL: {e}")

    print(f"Checked {swift_count} Swift files, {len(type_defs)} top-level types -> {bad} failures.")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
