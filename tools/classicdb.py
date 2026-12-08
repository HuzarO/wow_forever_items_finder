"""Read tables from a CMaNGOS Classic-DB MySQL dump without needing MySQL.

The dump (``Full_DB/ClassicDB_*.sql.gz`` in https://github.com/cmangos/classic-db,
GPL-3.0) holds one ``CREATE TABLE`` per table followed by ``INSERT INTO ... VALUES``
lines.  :func:`read_tables` returns ``{table: [row_dict, ...]}`` for the tables asked for.
"""
from __future__ import annotations

import gzip
import re
from pathlib import Path

_CREATE = re.compile(r"^CREATE TABLE `([^`]+)`")
_COLUMN = re.compile(r"^\s+`([^`]+)`")
_INSERT = re.compile(r"^INSERT INTO `([^`]+)` VALUES ")


def _open(path: Path):
    if str(path).endswith(".gz"):
        return gzip.open(path, "rt", encoding="utf-8", errors="replace")
    return open(path, encoding="utf-8", errors="replace")


def _convert(tok: str, quoted: bool):
    if quoted:
        return tok
    if tok == "NULL":
        return None
    try:
        return int(tok)
    except ValueError:
        try:
            return float(tok)
        except ValueError:
            return tok


def parse_values(s: str):
    """Yield tuples from the ``(...),(...);`` part of an INSERT statement."""
    i, n = 0, len(s)
    while i < n:
        if s[i] != "(":
            i += 1
            continue
        i += 1
        row, buf, quoted = [], [], False
        while i < n:
            ch = s[i]
            if ch == "'":
                i += 1
                quoted = True
                while i < n:
                    c = s[i]
                    if c == "\\" and i + 1 < n:
                        nxt = s[i + 1]
                        buf.append({"n": "\n", "r": "\r", "t": "\t", "0": "\0"}.get(nxt, nxt))
                        i += 2
                        continue
                    if c == "'":
                        if i + 1 < n and s[i + 1] == "'":
                            buf.append("'")
                            i += 2
                            continue
                        i += 1
                        break
                    buf.append(c)
                    i += 1
                continue
            if ch == ",":
                row.append(_convert("".join(buf).strip() if not quoted else "".join(buf), quoted))
                buf, quoted = [], False
            elif ch == ")":
                row.append(_convert("".join(buf).strip() if not quoted else "".join(buf), quoted))
                yield tuple(row)
                i += 1
                break
            else:
                buf.append(ch)
            i += 1


def read_tables(path: str | Path, tables: set[str]) -> dict[str, list[dict]]:
    out: dict[str, list[dict]] = {t: [] for t in tables}
    columns: dict[str, list[str]] = {}
    current = None
    with _open(Path(path)) as f:
        for line in f:
            m = _CREATE.match(line)
            if m:
                current = m.group(1)
                columns[current] = []
                continue
            if current is not None:
                if line.startswith(")"):
                    current = None
                    continue
                c = _COLUMN.match(line)
                if c:
                    columns[current].append(c.group(1))
                continue
            m = _INSERT.match(line)
            if m and m.group(1) in tables:
                name = m.group(1)
                cols = columns[name]
                rows = out[name]
                for tup in parse_values(line[m.end():]):
                    rows.append(dict(zip(cols, tup)))
    return out
