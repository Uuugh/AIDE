#!/usr/bin/env python3
"""Refresh docs/report.html from the real files, so the report cannot drift.

Marker pairs in the report are rewritten:
  <!--src:FILE-->...<!--/src:FILE-->   the full text of FILE, HTML-escaped, in <pre><code>
  <!--n:FILE-->N<!--/n:FILE-->          the number of lines in FILE
  <!--gen-->...<!--/gen-->              the date of the last run

Usage:
  python3 scripts/update-report.py           rewrite docs/report.html
  python3 scripts/update-report.py --check   change nothing; exit 1 if a marker is stale
Prose between the markers is edited by hand when the build changes.
Exit: 0 ok, 1 stale (--check) or runtime problem, 2 usage error.
"""
import datetime
import html
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPORT = ROOT / "docs" / "report.html"
SOURCES = ["Dockerfile", "compose.yaml", ".env", "aide-entrypoint.sh", "aide-office-update.sh", "etc/aide/environment.md"]

SRC = re.compile(r"<!--src:(.+?)-->.*?<!--/src:\1-->", re.S)
NUM = re.compile(r"<!--n:(.+?)-->.*?<!--/n:\1-->", re.S)
GEN = re.compile(r"<!--gen-->.*?<!--/gen-->", re.S)


def read(name):
    path = ROOT / name
    if not path.is_file():
        raise SystemExit(f"update-report: file not found: {name}")
    return path.read_text(encoding="utf-8")


def sub_src(match):
    name = match.group(1)
    body = html.escape(read(name).rstrip("\n"), quote=False)
    return f"<!--src:{name}--><pre><code>{body}</code></pre><!--/src:{name}-->"


def sub_num(match):
    name = match.group(1)
    count = len(read(name).splitlines())
    return f"<!--n:{name}-->{count}<!--/n:{name}-->"


def sub_gen(_match):
    today = datetime.date.today().isoformat()
    return f"<!--gen-->Generated {today}<!--/gen-->"


def main(argv):
    check = False
    for arg in argv:
        if arg == "--check":
            check = True
        elif arg in ("-h", "--help"):
            print(__doc__)
            return 0
        else:
            print(f"update-report: unknown argument: {arg}", file=sys.stderr)
            return 2
    if not REPORT.is_file():
        print(f"update-report: not found: {REPORT}", file=sys.stderr)
        return 1
    old = REPORT.read_text(encoding="utf-8")
    new = SRC.sub(sub_src, old)
    new = NUM.sub(sub_num, new)
    if check:
        # The date and commit change on every run, so --check ignores them.
        flat = lambda text: GEN.sub("<!--gen--><!--/gen-->", text)
        if flat(new) != flat(old):
            stale = [m.group(1) for m in SRC.finditer(old) if sub_src(m) != m.group(0)]
            stale += [m.group(1) for m in NUM.finditer(old) if sub_num(m) != m.group(0)]
            print("update-report: docs/report.html is stale: " + ", ".join(sorted(set(stale))), file=sys.stderr)
            print("Run: python3 scripts/update-report.py", file=sys.stderr)
            return 1
        print("update-report: report is up to date")
        return 0
    new = GEN.sub(sub_gen, new)
    if new != old:
        REPORT.write_text(new, encoding="utf-8")
        print("update-report: wrote docs/report.html")
    else:
        print("update-report: no change")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
