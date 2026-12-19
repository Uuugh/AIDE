#!/usr/bin/env python3
"""Rewrite folder paths in the OpenCode database (SQLite).

Usage (run with python3 -I):
  db-paths.py rewrite DB OLD NEW [OLD NEW ...]  rewrite in ONE transaction; prints the total
  db-paths.py count DB OLD                      prints how many rows hold OLD
  db-paths.py check DB                          integrity_check on a copy; exit 0 if ok

A path matches when it equals OLD, or starts with OLD + "/". Columns are found with
pragma table_info: TEXT columns named directory, worktree or cwd hold absolute folders;
a column named path holds the folder without its first slash (OpenCode session.path).
Tables message and part (chat text) are never touched. With several OLD NEW pairs they are applied in order, as in the old install.sh.
Per-table counts go to stderr, the total to stdout.
"""
import sqlite3
import sys

ABSOLUTE = ("directory", "worktree", "cwd")
RELATIVE = ("path",)
SKIP_TABLES = ("message", "part")


def targets(con):
    """(table, column, relative) for every folder column, found by pragma."""
    found = []
    rows = con.execute("select name from sqlite_master where type = 'table' and name not like 'sqlite_%'").fetchall()
    for (table,) in rows:
        if table in SKIP_TABLES:
            continue
        for _, col, ctype, *_ in con.execute('pragma table_info("%s")' % table.replace('"', '""')):
            if "TEXT" not in (ctype or "").upper() and ctype:
                continue
            if col in ABSOLUTE:
                found.append((table, col, False))
            elif col in RELATIVE:
                found.append((table, col, True))
    return found


def move(con, table, col, old, new):
    q = '"%s"' % col
    sql = ('update "%s" set %s = ? || substr(%s, ?) where %s = ? or substr(%s, 1, ?) = ?'
           % (table.replace('"', '""'), q, q, q, q))
    return con.execute(sql, (new, len(old) + 1, old, len(old) + 1, old + "/")).rowcount


def has(con, table, col, old):
    q = '"%s"' % col
    sql = 'select count(*) from "%s" where %s = ? or substr(%s, 1, ?) = ?' % (table.replace('"', '""'), q, q)
    return con.execute(sql, (old, len(old) + 1, old + "/")).fetchone()[0]


def rewrite(db, pairs):
    con = sqlite3.connect(db, isolation_level=None)
    con.execute("pragma busy_timeout = 5000")
    total = 0
    con.execute("begin immediate")
    try:
        for table, col, rel in targets(con):
            n = 0
            for old, new in pairs:
                o, w = (old.lstrip("/"), new.lstrip("/")) if rel else (old, new)
                n += move(con, table, col, o, w)
            if n:
                print("%s.%s: %d" % (table, col, n), file=sys.stderr)
            total += n
        con.execute("commit")
    except BaseException:
        con.execute("rollback")
        raise
    finally:
        con.close()
    return total


def count(db, old):
    con = sqlite3.connect("file:%s?mode=ro" % db, uri=True)
    total = 0
    for table, col, rel in targets(con):
        total += has(con, table, col, old.lstrip("/") if rel else old)
    con.close()
    return total


def check(db):
    con = sqlite3.connect("file:%s?mode=ro" % db, uri=True)
    ok = con.execute("pragma integrity_check").fetchall() == [("ok",)]
    con.close()
    return ok


def main(argv):
    try:
        cmd = argv[1]
        if cmd == "rewrite" and len(argv) >= 5 and len(argv) % 2 == 1:
            print(rewrite(argv[2], list(zip(argv[3::2], argv[4::2]))))
            return 0
        if cmd == "count" and len(argv) == 4:
            print(count(argv[2], argv[3]))
            return 0
        if cmd == "check" and len(argv) == 3:
            return 0 if check(argv[2]) else 1
    except sqlite3.Error as err:
        print("db-paths: %s" % err, file=sys.stderr)
        return 1
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
