"""Compile every MoonBit block in README.md, bridges/*/README.md, and docs/skills/*/SKILL.md.

A reader pastes these blocks into a project, so each one has to compile as written. The blocks of
one file are read in order, the way the page reads: a block may use a name that an earlier block of
the same file defined. `<!-- nocheck -->` on the line above a block skips it; a block opened with
```` ```mbt native ```` is checked on the native target only.

Usage: python scripts/check_snippets.py [--moon moon] [file ...]
"""

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CAKES = next((p / ".mooncakes" for p in (ROOT, *ROOT.parents) if (p / ".mooncakes").is_dir()), ROOT / ".mooncakes")
FENCE = re.compile(r"(<!--\s*nocheck\s*-->[ \t]*\n)?```(mbt|moonbit)([^\n]*)\n(.*?)^```", re.S | re.M)
TOP = re.compile(r"^(pub(\([a-z]+\))? |priv |fn |async fn |test |async test |struct |enum |suberror |impl |trait |typealias |type |extern |#[a-z])", re.M)
CORE = {"array", "bench", "bigint", "buffer", "builtin", "bytes", "char", "cmp", "coverage", "deque", "double", "encoding", "env", "error", "float", "hashmap", "hashset", "immut", "int", "int16", "int64", "json", "list", "math", "option", "queue", "quickcheck", "random", "rational", "ref", "result", "set", "sorted_map", "sorted_set", "strconv", "string", "test", "tuple", "uint", "uint16", "uint64", "unit"}
NESTED = {"utf8": "encoding/utf8", "utf16": "encoding/utf16"}


def module_info(mod_root):
    text = (mod_root / "moon.mod").read_text(encoding="utf-8")
    name = re.search(r'name\s*=\s*"([^"]+)"', text).group(1)
    source = re.search(r'source\s*=\s*"([^"]+)"', text)
    deps = re.findall(r'"([\w-]+/[\w-]+)@[\d.]+"', text)
    return name, mod_root / (source.group(1) if source else "."), deps


def scan_module_packages(found, dep_name, base):
    for pkg in sorted(base.rglob("moon.pkg")):
        rel = pkg.parent.relative_to(base).as_posix()
        if rel.startswith("snippet_check") or "examples" in rel.split("/") or "internal" in rel.split("/"):
            continue
        path = dep_name if rel == "." else f"{dep_name}/{rel}"
        found.setdefault(path.rsplit("/", 1)[-1], path)


def packages(mod_root, module, src, deps):
    """Alias to package path: this module's packages first, then workspace/mooncakes deps."""
    found = {}
    scan_module_packages(found, module, src)
    short = module.rsplit("/", 1)[-1]
    if "-" in short:
        found.setdefault(short.rsplit("-", 1)[-1], module)

    workspace_mods = {}
    for mod_file in (ROOT / "moon.mod", *(ROOT / "bridges").glob("*/moon.mod"), *(ROOT / "drivers").glob("*/moon.mod")):
        if mod_file.exists():
            m_name, m_src, _ = module_info(mod_file.parent)
            workspace_mods[m_name] = m_src

    for dep in deps:
        found.setdefault(dep.rsplit("/", 1)[-1], dep)
        if dep in workspace_mods:
            scan_module_packages(found, dep, workspace_mods[dep])
            continue
        root = CAKES / dep
        if root.is_dir():
            mod = (root / "moon.mod").read_text(encoding="utf-8") if (root / "moon.mod").exists() else ""
            m = re.search(r'source\s*=\s*"([^"]+)"', mod)
            base = root / (m.group(1) if m else ".")
            scan_module_packages(found, dep, base)
    return found


def blocks(path):
    text = path.read_text(encoding="utf-8")
    for m in FENCE.finditer(text):
        if m.group(1) or "nocheck" in m.group(3):
            continue
        if re.match(r"(?:\s*//[^\n]*\n)*\s*(import \{|options\(|name\s*=|pkgtype\()", m.group(4)):
            continue
        yield text[: m.start(4)].count("\n") + 1, "native" in m.group(3), m.group(4)


def program(items):
    out, spans, earlier = [], [], []
    n = 0
    for line, body in items:
        start = sum(s.count("\n") + 1 for s in out) + 1
        if TOP.search(body):
            chunk = body
        else:
            n += 1
            inner = "\n".join(earlier + [body])
            chunk = f"async fn snippet_{n}() -> Unit raise {{\n{inner}\n}}"
            earlier.append(body)
        out.append(chunk.rstrip("\n") + "\n")
        spans.append((start, start + chunk.count("\n"), line))
    return "\n".join(out), spans


def mod_root_for(file):
    for parent in (file.parent, *file.parents):
        if parent == ROOT:
            return ROOT
        if (parent / "moon.mod").exists():
            return parent
    return ROOT


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--moon", default="moon")
    ap.add_argument("files", nargs="*")
    args = ap.parse_args()
    root_module, _, _ = module_info(ROOT)
    if root_module.endswith("CHANGE-ME"):
        print("the template itself: nothing to check until CHANGE-ME is replaced")
        return 0
    subprocess.run([args.moon, "update"], cwd=ROOT, capture_output=True)
    files = [Path(f) for f in args.files] or [
        ROOT / "README.md",
        *sorted((ROOT / "bridges").glob("*/README.md")),
        *sorted((ROOT / "drivers").glob("*/README.md")),
        *sorted((ROOT / "docs" / "skills").glob("*/SKILL.md")),
    ]
    failed = 0
    for file in files:
        file = file if file.is_absolute() else ROOT / file
        if not file.exists():
            continue
        mod_root = mod_root_for(file)
        module, src, deps = module_info(mod_root)
        aliases = packages(mod_root, module, src, deps)
        found = list(blocks(file))
        for native in (False, True):
            items = [(line, body) for line, nat, body in found if nat == native]
            if not items:
                continue
            code, spans = program(items)
            used = set(re.findall(r"@([a-z_][a-z0-9_]*)\.", code))
            import_lines = []
            seen_pkgs = set()
            for a in sorted(used):
                if a in aliases:
                    p = aliases[a]
                    key = (p, a)
                    if key not in seen_pkgs:
                        seen_pkgs.add(key)
                        if p.rsplit("/", 1)[-1] == a:
                            import_lines.append(f'  "{p}",\n')
                        else:
                            import_lines.append(f'  "{p}" @{a},\n')
                elif a in CORE:
                    p = f"moonbitlang/core/{a}"
                    if (p, a) not in seen_pkgs:
                        seen_pkgs.add((p, a))
                        import_lines.append(f'  "{p}",\n')
                elif a in NESTED:
                    p = f"moonbitlang/core/{NESTED[a]}"
                    if (p, a) not in seen_pkgs:
                        seen_pkgs.add((p, a))
                        import_lines.append(f'  "{p}",\n')
            if "async test" in code and ("moonbitlang/async", "async") not in seen_pkgs:
                import_lines.append('  "moonbitlang/async",\n')
            pkg = src / "snippet_check"
            shutil.rmtree(pkg, ignore_errors=True)
            pkg.mkdir(parents=True)
            head = "import {\n" + "".join(import_lines) + "}\n" if import_lines else ""
            if re.search(r"^(async )?fn main", code, re.M):
                head += '\noptions("is-main": true)\n'
            (pkg / "moon.pkg").write_text(head, encoding="utf-8", newline="\n")
            (pkg / "snippets.mbt").write_text(code, encoding="utf-8", newline="\n")
            target = "native" if native else "all"
            try:
                r = subprocess.run([args.moon, "check", "--target", target, str(pkg.relative_to(mod_root))], cwd=mod_root, capture_output=True, text=True, encoding="utf-8", errors="replace")
            finally:
                shutil.rmtree(pkg, ignore_errors=True)
            out = r.stdout + r.stderr
            bad = set()
            for m in re.finditer(r"Error: \[\d+\][^\n]*\n[^\n]*snippets\.mbt:(\d+):\d+[^\n]*\n(?:[^\n]*\n){0,6}?[^\n]*╰[─┬ ]*(?:─ )?([^\n]+)", out):
                at = int(m.group(1))
                block = next((b for s, e, b in spans if s <= at <= e), None)
                bad.add((block, m.group(2).strip()))
            if r.returncode and not bad:
                bad.add((None, out.strip().splitlines()[-1] if out.strip() else "moon check failed"))
            for block, msg in sorted(bad, key=lambda x: (x[0] or 0)):
                print(f"{file.relative_to(ROOT).as_posix()}:{block}: {msg}")
            failed += len(bad)
            if not bad:
                print(f"{file.relative_to(ROOT).as_posix()}: {len(items)} {target} blocks compile")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
