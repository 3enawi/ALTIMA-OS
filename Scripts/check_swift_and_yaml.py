#!/usr/bin/env python3
"""Proper Swift lexical brace/paren/bracket validator + YAML & project.yml cross-check."""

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
