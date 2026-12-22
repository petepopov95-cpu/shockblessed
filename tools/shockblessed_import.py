#!/usr/bin/env python3
"""Shockblessed history importer.

Reads the history that the Shockblessed addon saves for each character
(the `ShockblessedHistory` variable in WTF\\...\\SavedVariables\\Shockblessed.lua)
and keeps it for good in one DuckDB database file.

The saved files are treated as DATA only. Nothing in them is ever executed:
a small reader below accepts names, strings, numbers, true/false/nil, tables
and comments, and stops at anything else. The WTF folder is only ever read.

Needs Python 3 and the `duckdb` package. No network.
"""
import argparse
import csv
import datetime
import hashlib
import json
import math
import os
import re
import shutil
import struct
import sys
import tempfile
import time

TOOL_VER = 1          # raise when the import logic changes: files are then read again
KNOWN_V = 1           # newest ShockblessedHistory.v this tool understands
DB_SCHEMA = 1         # layout of the DuckDB file

MAX_FILE = 64 << 20   # bytes
MAX_DEPTH = 200       # nested tables
MAX_STR = 16 << 20    # bytes in one string
MAX_BAD = 0.01        # more than this share of bad rows: the file is not imported

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_WTF = r'D:\wow\World of Warcraft\_forever_\WTF'
DEFAULT_DB = os.path.join(HERE, 'shockblessed.duckdb')


# --------------------------------------------------------------------------
# 1. Lua data reader (never runs anything)
# --------------------------------------------------------------------------

class LuaDataError(ValueError):
    """The file is not plain data. `pos` is the byte where reading stopped."""

    def __init__(self, msg, pos):
        super().__init__('%s (at byte %d)' % (msg, pos))
        self.pos = pos


_SKIP = re.compile(rb'(?:[ \t\r\n]+|--\[\[.*?\]\]|--(?!\[\[)[^\n]*)*', re.S)
_NAME = re.compile(rb'[A-Za-z_][A-Za-z0-9_]*')
_DQ = re.compile(rb'"[^"\\]*(?:\\.[^"\\]*)*"', re.S)
_SQ = re.compile(rb"'[^'\\]*(?:\\.[^'\\]*)*'", re.S)
_NUM = re.compile(
    rb'-?(?:1\.#INF|1\.#IND|1\.#QNAN|nan\(ind\)|nan|inf'
    rb'|0[xX][0-9a-fA-F]+'
    rb'|(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)')
_INT = re.compile(rb'-?\d+\Z')
_ESC = re.compile(rb'\\(\d{1,3}|x[0-9a-fA-F]{2}|.)', re.S)
_ESC_MAP = {b'n': b'\n', b'r': b'\r', b't': b'\t', b'a': b'\a', b'b': b'\b',
            b'f': b'\f', b'v': b'\v', b'\\': b'\\', b'"': b'"', b"'": b"'",
            b'\n': b'\n'}
_CONST = {b'true': True, b'false': False, b'nil': None}
_KEYWORDS = {b'and', b'break', b'do', b'else', b'elseif', b'end', b'for',
             b'function', b'if', b'in', b'local', b'not', b'or', b'repeat',
             b'return', b'then', b'until', b'while', b'true', b'false', b'nil'}
_NAMECHARS = frozenset(b'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.#')


class _BoolKey:
    """A table key that is true or false (kept apart from the numbers 1 and 0)."""

    def __init__(self, name):
        self.name = name

    def __repr__(self):
        return self.name


KEY_TRUE, KEY_FALSE = _BoolKey('true'), _BoolKey('false')


def parse_lua(data):
    """Read a SavedVariables file. Returns {variable name: value}.

    Strings come back as `bytes` (they can hold binary data), tables as dict
    (array parts get keys 1, 2, 3...), numbers as int or float.
    Raises LuaDataError for anything that is not plain data.
    """
    if not isinstance(data, (bytes, bytearray)):
        raise TypeError('parse_lua needs bytes')
    data = bytes(data)
    n = len(data)
    if n > MAX_FILE:
        raise LuaDataError('file is larger than %d MB' % (MAX_FILE >> 20), 0)
    skip = _SKIP.match

    def fail(msg, pos):
        raise LuaDataError('%s, found %r' % (msg, data[pos:pos + 24]) if pos < n
                           else '%s, but the file ends here' % msg, pos)

    def string(pos):
        m = (_DQ if data[pos] == 0x22 else _SQ).match(data, pos)
        if not m:
            fail('string is never closed', pos)
        body = data[pos + 1:m.end() - 1]
        if len(body) > MAX_STR:
            raise LuaDataError('string is longer than %d MB' % (MAX_STR >> 20), pos)
        if b'\\' in body:
            def unesc(mm):
                g = mm.group(1)
                if g[:1].isdigit():
                    v = int(g)
                    if v > 255:
                        raise LuaDataError('bad escape \\%s in a string' % g.decode(), pos)
                    return bytes([v])
                if g[:1] == b'x' and len(g) == 3:
                    return bytes([int(g[1:], 16)])
                if g not in _ESC_MAP:
                    raise LuaDataError('bad escape \\%s in a string' % g.decode('latin-1'), pos)
                return _ESC_MAP[g]
            body = _ESC.sub(unesc, body)
        return body, m.end()

    def value(pos, depth):
        if pos >= n:
            fail('expected a value', pos)
        c = data[pos]
        if c == 0x22 or c == 0x27:
            return string(pos)
        if c == 0x7B:                                   # {
            if depth > MAX_DEPTH:
                raise LuaDataError('tables are nested deeper than %d' % MAX_DEPTH, pos)
            out = {}
            idx = 1
            pos = skip(data, pos + 1).end()
            while True:
                if pos >= n:
                    fail('table is never closed', pos)
                c = data[pos]
                if c == 0x7D:                           # }
                    return out, pos + 1
                if c == 0x5B:                           # [key] = value
                    if data[pos + 1:pos + 2] in (b'[', b'='):
                        fail('long strings are not accepted', pos)
                    key, pos = value(skip(data, pos + 1).end(), depth + 1)
                    pos = skip(data, pos).end()
                    if data[pos:pos + 1] != b']':
                        fail("expected ']'", pos)
                    pos = skip(data, pos + 1).end()
                    if data[pos:pos + 1] != b'=' or data[pos + 1:pos + 2] == b'=':
                        fail("expected '='", pos)
                    val, pos = value(skip(data, pos + 1).end(), depth + 1)
                    if key is None or isinstance(key, dict):
                        raise LuaDataError('a table key must be a string, number or boolean', pos)
                    if isinstance(key, bool):
                        key = KEY_TRUE if key else KEY_FALSE
                    elif isinstance(key, float):
                        if key != key:
                            raise LuaDataError('a table key cannot be NaN', pos)
                        if key.is_integer():
                            key = int(key)
                    if val is not None:
                        out[key] = val
                else:
                    m = _NAME.match(data, pos)
                    if m and m.group() not in _CONST:   # name = value
                        if m.group() in _KEYWORDS:
                            fail('code is not accepted, only data', pos)
                        q = skip(data, m.end()).end()
                        if data[q:q + 1] != b'=' or data[q + 1:q + 2] == b'=':
                            fail('code is not accepted, only data', pos)
                        val, pos = value(skip(data, q + 1).end(), depth + 1)
                        if val is not None:
                            out[m.group()] = val
                    else:                               # array item
                        val, pos = value(pos, depth + 1)
                        if val is not None:
                            out[idx] = val
                        idx += 1
                pos = skip(data, pos).end()
                c = data[pos:pos + 1]
                if c == b',' or c == b';':
                    pos = skip(data, pos + 1).end()
                elif c != b'}':
                    fail("expected ',' or '}' (code is not accepted, only data)", pos)
        m = _NUM.match(data, pos)
        if m:
            end = m.end()
            if end < n and data[end] in _NAMECHARS:
                fail('bad number', pos)
            t = m.group()
            if _INT.match(t):
                return int(t), end
            low = t.lower()
            if b'0x' in low:
                return int(t, 16), end
            if b'inf' in low:
                return (float('-inf') if t[:1] == b'-' else float('inf')), end
            if b'nan' in low or b'#' in low:
                return float('nan'), end
            return float(t), end
        m = _NAME.match(data, pos)
        if m and m.group() in _CONST:
            return _CONST[m.group()], m.end()
        fail('code is not accepted, only data', pos)

    out = {}
    pos = 3 if data[:3] == b'\xef\xbb\xbf' else 0
    pos = skip(data, pos).end()
    while pos < n:
        m = _NAME.match(data, pos)
        if not m or m.group() in _KEYWORDS:
            fail('expected a variable name', pos)
        name = m.group().decode('ascii')
        pos = skip(data, m.end()).end()
        if data[pos:pos + 1] != b'=' or data[pos + 1:pos + 2] == b'=':
            fail("expected '=' after %s (code is not accepted, only data)" % name, pos)
        val, pos = value(skip(data, pos + 1).end(), 1)
        out[name] = val
        pos = skip(data, pos).end()
        if data[pos:pos + 1] == b';':
            pos = skip(data, pos + 1).end()
    return out


def text(b):
    """Bytes from the file as text. Bytes that are not UTF-8 are kept visible as \\xNN."""
    if isinstance(b, bytes):
        return b.decode('utf-8', 'backslashreplace')
    return b


# --------------------------------------------------------------------------
# Small CBOR reader (Auctionator keeps its price history in this form)
# --------------------------------------------------------------------------

def cbor_load(b):
    """Decode one CBOR value from bytes. Data only; raises ValueError when damaged."""
    n = len(b)

    def item(i, depth):
        if depth > 32:
            raise ValueError('CBOR nested too deep')
        if i >= n:
            raise ValueError('CBOR data ends early')
        h = b[i]
        i += 1
        mt, ai = h >> 5, h & 31
        if ai < 24:
            val = ai
        elif ai < 28:
            k = 1 << (ai - 24)
            if i + k > n:
                raise ValueError('CBOR data ends early')
            if mt == 7:
                if k == 1:
                    return None, i + 1
                return struct.unpack('>' + {2: 'e', 4: 'f', 8: 'd'}[k], b[i:i + k])[0], i + k
            val = int.from_bytes(b[i:i + k], 'big')
            i += k
        elif ai == 31 and mt in (4, 5):
            out = {} if mt == 5 else []
            while True:
                if i >= n:
                    raise ValueError('CBOR data ends early')
                if b[i] == 0xFF:
                    return out, i + 1
                v, i = item(i, depth + 1)
                if mt == 5:
                    w, i = item(i, depth + 1)
                    out[key(v)] = w
                else:
                    out.append(v)
        else:
            raise ValueError('CBOR form not supported')
        if mt == 0:
            return val, i
        if mt == 1:
            return -1 - val, i
        if mt in (2, 3):
            if i + val > n:
                raise ValueError('CBOR data ends early')
            return b[i:i + val].decode('utf-8', 'backslashreplace'), i + val
        if mt == 4:
            out = []
            for _ in range(val):
                v, i = item(i, depth + 1)
                out.append(v)
            return out, i
        if mt == 5:
            out = {}
            for _ in range(val):
                v, i = item(i, depth + 1)
                w, i = item(i, depth + 1)
                out[key(v)] = w
            return out, i
        if mt == 7:
            return {20: False, 21: True}.get(ai), i
        raise ValueError('CBOR form not supported')

    def key(v):
        if isinstance(v, (dict, list)):
            raise ValueError('CBOR map key is not simple')
        return v

    v, _ = item(0, 0)
    return v


# --------------------------------------------------------------------------
# 2. What the history rows look like, and where they go
# --------------------------------------------------------------------------
# Each entry: (name in the file's `cols`, column in the database, type)
#   I whole number, F decimal, T text, E time in unix seconds
# The ORDER of fields is always taken from the file's own `cols` list.
# A name not listed here is kept in the `extra` column as JSON.

KINDS = {
    'f': dict(table='fight', label='fights', key=('seq',), rev=True, cols=[
        ('seq', 'seq', 'I'), ('rev', 'rev', 'I'), ('at', 'ts', 'E'), ('end_src', 'end_src', 'T'),
        ('combat_s', 'combat_s', 'F'), ('meter_s', 'meter_s', 'F'), ('pulls', 'pulls', 'I'),
        ('epoch', 'epoch', 'I'), ('sid', 'sid', 'I'), ('my_dmg', 'my_dmg', 'I'),
        ('group_dmg', 'group_dmg', 'I'), ('my_taken', 'my_taken', 'I'), ('deaths', 'deaths', 'I'),
        ('mana_used', 'mana_used', 'I'), ('mana_max', 'mana_max', 'I'), ('place', 'place', 'T'),
        ('inst', 'inst', 'I'), ('group', 'group_size', 'I'), ('boss', 'boss', 'T'),
        ('kinds', 'kinds', 'I'), ('count', 'enemy_count', 'I'), ('nq', 'count_quality', 'T'),
        ('level', 'level', 'I'), ('ilvl', 'ilvl', 'F'), ('sp', 'sp', 'I'),
        ('gear_seq', 'gear_seq', 'I'), ('flags', 'flags', 'T'), ('enemies', 'enemies', 'T'),
        ('spells', 'spells', 'T'), ('sname', 'sname', 'T'), ('zone', 'zone', 'I'),
        ('holy', 'holy', 'T')]),
    'd': dict(table='fight_day', label='fight days', key=('day', 'place', 'group_kind'), cols=[
        ('day', 'day', 'I'), ('place', 'place', 'T'), ('group_kind', 'group_kind', 'T'),
        ('fights', 'fights', 'I'), ('combat_s', 'combat_s', 'F'), ('my_dmg', 'my_dmg', 'I'),
        ('dps_p25', 'dps_p25', 'F'), ('dps_p50', 'dps_p50', 'F'), ('dps_p75', 'dps_p75', 'F'),
        ('dps_max', 'dps_max', 'F'), ('sp_p50', 'sp_p50', 'F')]),
    'c': dict(table='craft', label='crafts', key=('seq',), cols=[
        ('seq', 'seq', 'I'), ('at', 'ts', 'E'), ('recipe', 'recipe', 'I'), ('times', 'times', 'I'),
        ('qty', 'qty', 'I'), ('cost', 'cost_cp', 'I'), ('sale_net', 'sale_net_cp', 'I'),
        ('price_at', 'price_at_cp', 'I'), ('price_src', 'price_src', 'T'), ('flags', 'flags', 'T'),
        ('item', 'item', 'I')]),
    'g': dict(table='gear', label='gear snapshots', key=('seq',), cols=[
        ('seq', 'seq', 'I'), ('at', 'ts', 'E'), ('level', 'level', 'I'), ('ilvl_eq', 'ilvl_eq', 'F'),
        ('ilvl_all', 'ilvl_all', 'F'), ('bis', 'bis', 'I'), ('near', 'near', 'I'),
        ('rated', 'rated', 'I'), ('preset', 'preset', 'T'), ('rules_ver', 'rules_ver', 'T'),
        ('score', 'score', 'F'), ('sp', 'sp', 'I'), ('hit', 'hit', 'F'), ('crit', 'crit', 'F'),
        ('int', 'intellect', 'I'), ('items', 'items', 'T')]),
    'm': dict(table='gold_day', label='gold days', key=('day',), cols=[
        ('day', 'day', 'I'), ('open', 'open_cp', 'I'), ('close', 'close_cp', 'I'),
        ('min', 'min_cp', 'I'), ('max', 'max_cp', 'I'), ('played_s', 'played_s', 'I')]),
    'p': dict(table='watch_price', label='watched prices', key=('item', 'day', 'span'),
              outer=('item',), cols=[
        ('day', 'day', 'I'), ('last', 'last_cp', 'I'), ('low', 'low_cp', 'I'), ('high', 'high_cp', 'I'),
        ('qty', 'qty', 'I'), ('src', 'src', 'T'), ('seen_at', 'seen_ts', 'E'), ('span', 'span', 'I')]),
    'r': dict(table='recipe', label='recipes', key=('recipe',), outer=('recipe',), cols=[
        ('out', 'out_item', 'I'), ('yield', 'yield_qty', 'I'), ('reagents', 'reagents', 'T'),
        ('name', 'name', 'T')]),
    'n': dict(table='creature', label='creatures', key=('creature_id',), outer=('creature_id',), cols=[
        ('name', 'name', 'T'), ('type', 'type_id', 'I'), ('class', 'class', 'T')]),
}
KIND_ORDER = ('f', 'd', 'c', 'g', 'm', 'p', 'r', 'n')

# Lists packed inside one field: (kind, field) -> child table.
#   sep: between entries / inside an entry. First sub-field is the child's key.
CHILDREN = {
    ('f', 'enemies'): dict(table='fight_enemy', parent=('seq',), sep=(';', ','), cols=[
        ('creature_id', 'I'), ('seen', 'I'), ('group_dmg', 'I'), ('my_dmg', 'I')]),
    ('f', 'spells'): dict(table='fight_spell', parent=('seq',), sep=(';', ','), cols=[
        ('spell_id', 'I'), ('dmg', 'I'), ('overkill', 'I')]),
    ('g', 'items'): dict(table='gear_item', parent=('seq',), sep=(';', ':'), cols=[
        ('slot', 'I'), ('item', 'I'), ('enchant', 'I'), ('suffix', 'I'), ('ilvl', 'F')]),
    ('r', 'reagents'): dict(table='recipe_reagent', parent=('recipe',), sep=(',', ':'), cols=[
        ('item', 'I'), ('qty', 'I')]),
}

SQLTYPE = {'I': 'BIGINT', 'F': 'DOUBLE', 'T': 'TEXT', 'E': 'TIMESTAMPTZ', 'J': 'JSON'}
_RE_INT = re.compile(r'-?\d+(?:\.0+)?\Z')
_RE_NUM = re.compile(r'-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?\Z')
T_MIN, T_MAX = 946684800, 4102444800      # years 2000 .. 2100


class BadRow(Exception):
    pass


def conv(typ, s, name):
    """One field from the file -> a value for the database. '' means unknown."""
    if s == '':
        return None
    if typ == 'T':
        return s
    if typ == 'I':
        if not _RE_INT.match(s):
            raise BadRow('%s: %r is not a whole number' % (name, s[:40]))
        v = int(s.split('.')[0])
        if abs(v) >= 1 << 63:
            raise BadRow('%s: number too large' % name)
        return v
    if not _RE_NUM.match(s):
        raise BadRow('%s: %r is not a number' % (name, s[:40]))
    v = float(s)
    if not math.isfinite(v):
        raise BadRow('%s: number too large' % name)
    if typ == 'E':
        if not T_MIN <= v <= T_MAX:
            raise BadRow('%s: %r is not a believable time' % (name, s[:40]))
        return int(v) if v.is_integer() else v
    return v


def parse_children(spec, s):
    """'a,b,c;a,b,c' -> list of tuples. Raises BadRow."""
    out, seen = [], set()
    if not s:
        return out
    esep, fsep = spec['sep']
    cols = spec['cols']
    for ent in s.split(esep):
        ent = ent.strip()
        if not ent:
            continue
        parts = [p.strip() for p in ent.split(fsep)]
        vals = []
        for i, (cname, ctyp) in enumerate(cols):
            vals.append(conv(ctyp, parts[i] if i < len(parts) else '', spec['table'] + '.' + cname))
        if vals[0] is None:
            raise BadRow('%s: entry %r has no id' % (spec['table'], ent[:40]))
        if vals[0] in seen:
            raise BadRow('%s: id %s is listed twice' % (spec['table'], vals[0]))
        seen.add(vals[0])
        rest = fsep.join(parts[len(cols):])
        vals.append(rest or None)
        out.append(tuple(vals))
    return out


class Row:
    __slots__ = ('key', 'vals', 'raw', 'rev', 'children')


def convert_row(kind, names, raw, outer=()):
    """One record string -> Row. `names` is the file's own column list."""
    spec = KINDS[kind]
    if '\x00' in raw:
        raise BadRow('row holds a zero byte')
    parts = raw.split('|')
    known = {f: (d, t) for f, d, t in spec['cols']}
    vals, extra = {}, {}
    for i, name in enumerate(names):
        s = parts[i].strip() if i < len(parts) else ''
        if name in known:
            d, t = known[name]
            vals[d] = conv(t, s, name)
        elif s != '':
            extra[name] = s
    for i in range(len(names), len(parts)):
        if parts[i].strip() != '':
            extra['field_%d' % (i + 1)] = parts[i]
    for name, v in zip(spec.get('outer', ()), outer):
        vals[name] = v
    if kind == 'p' and vals.get('span') is None:
        vals['span'] = 1
    r = Row()
    key = []
    for k in spec['key']:
        v = vals.get(k)
        if v is None:
            typ = next((t for f, d, t in spec['cols'] if d == k), 'I')
            if typ != 'T':
                raise BadRow('%s is missing' % k)
            v = vals[k] = ''
        key.append(v)
    r.key = tuple(key)
    r.rev = vals.get('rev') or 0 if spec.get('rev') else None
    vals['extra'] = json.dumps(extra, ensure_ascii=False, sort_keys=True) if extra else None
    r.vals = vals
    r.raw = raw
    r.children = {}
    for (k, field), cspec in CHILDREN.items():
        if k == kind:
            dbname = known[field][0]
            r.children[cspec['table']] = parse_children(cspec, vals.get(dbname))
    return r


# --------------------------------------------------------------------------
# 3. Database
# --------------------------------------------------------------------------

def table_columns(kind):
    """[(column, sql type)] for a history table, in database order."""
    spec = KINDS[kind]
    cols = [('store_id', 'TEXT')]
    cols += [(o, 'BIGINT') for o in spec.get('outer', ())]
    cols += [(d, SQLTYPE[t]) for f, d, t in spec['cols']]
    cols += [('extra', 'JSON'), ('raw', 'TEXT'), ('src_ts', 'TIMESTAMPTZ')]
    return cols


def child_columns(cspec):
    cols = [('store_id', 'TEXT')] + [(p, 'BIGINT') for p in cspec['parent']]
    cols += [(c, SQLTYPE[t]) for c, t in cspec['cols']]
    cols += [('extra', 'TEXT')]
    return cols


def child_pk(cspec):
    return ('store_id',) + tuple(cspec['parent']) + (cspec['cols'][0][0],)


PRICE_COLS = [('market', 'TEXT'), ('item', 'BIGINT'), ('variant', 'TEXT'), ('ts', 'TIMESTAMPTZ'),
              ('source', 'TEXT'), ('low_cp', 'BIGINT'), ('high_cp', 'BIGINT'), ('qty', 'BIGINT'),
              ('avg_cp', 'BIGINT')]
PRICE_PK = ('market', 'item', 'variant', 'source', 'ts')


def schema_sql():
    out = ["""CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT)""",
           """CREATE TABLE IF NOT EXISTS import_file(sha256 TEXT, tool_ver INTEGER, kind TEXT,
                path TEXT, file_ts TIMESTAMPTZ, size BIGINT, imported_ts TIMESTAMPTZ,
                schema_v INTEGER, store_id TEXT, n_new BIGINT, n_changed BIGINT,
                n_unchanged BIGINT, n_rejected BIGINT, PRIMARY KEY(sha256, tool_ver))""",
           """CREATE TABLE IF NOT EXISTS store(store_id TEXT PRIMARY KEY, name TEXT, realm TEXT,
                class TEXT, guid TEXT, path TEXT, first_import_ts TIMESTAMPTZ, last_file_ts TIMESTAMPTZ)""",
           """CREATE TABLE IF NOT EXISTS reject(sha256 TEXT, kind TEXT, idx TEXT, path TEXT,
                store_id TEXT, raw TEXT, reason TEXT, imported_ts TIMESTAMPTZ,
                PRIMARY KEY(sha256, kind, idx))"""]
    for kind in KIND_ORDER:
        spec = KINDS[kind]
        cols = table_columns(kind)
        pk = ('store_id',) + spec['key']
        out.append('CREATE TABLE IF NOT EXISTS %s(%s, PRIMARY KEY(%s))' % (
            spec['table'], ', '.join('%s %s' % c for c in cols), ', '.join(pk)))
    for cspec in CHILDREN.values():
        out.append('CREATE TABLE IF NOT EXISTS %s(%s, PRIMARY KEY(%s))' % (
            cspec['table'], ', '.join('%s %s' % c for c in child_columns(cspec)),
            ', '.join(child_pk(cspec))))
    out.append('CREATE TABLE IF NOT EXISTS price(%s, PRIMARY KEY(%s))' % (
        ', '.join('%s %s' % c for c in PRICE_COLS), ', '.join(PRICE_PK)))
    return out


VIEWS = [
    # One row per fight with everything worked out. Other views build on it.
    ("v_fight_base", """
SELECT f.*, s.name AS char_name,
  CASE WHEN f.my_dmg IS NOT NULL AND f.combat_s > 0 THEN f.my_dmg / f.combat_s END AS dps,
  CAST(f.ts AS DATE) AS day_local,
  CASE WHEN f.group_size IS NULL THEN NULL WHEN f.group_size <= 1 THEN 's'
       WHEN f.group_size <= 5 THEN 'g' ELSE 'r' END AS group_kind,
  CASE WHEN f.combat_s IS NULL THEN NULL WHEN f.combat_s < 15 THEN 'under 15'
       WHEN f.combat_s < 30 THEN '15-30' WHEN f.combat_s < 60 THEN '30-60'
       WHEN f.combat_s < 120 THEN '60-120' ELSE '120+' END AS len_band,
  CASE WHEN f.kinds IS NULL THEN NULL WHEN f.kinds <= 1 THEN '1'
       WHEN f.kinds <= 3 THEN '2-3' ELSE '4+' END AS kinds_band,
  me.creature_id AS main_enemy,
  CASE WHEN f.boss LIKE 'c%' OR f.boss LIKE 'e%' THEN f.boss
       WHEN me.creature_id IS NOT NULL THEN 'c' || me.creature_id END AS target_key,
  COALESCE(nb.name, nm.name, f.sname) AS enemy_name,
  (f.ts IS NOT NULL AND f.my_dmg IS NOT NULL AND f.combat_s >= 15
     AND NOT regexp_matches(COALESCE(f.flags, ''), '[txny]')) AS usable
FROM fight f
LEFT JOIN store s USING (store_id)
LEFT JOIN (
  SELECT e.store_id, e.seq, e.creature_id
  FROM (SELECT e.*, sum(e.group_dmg) OVER (PARTITION BY e.store_id, e.seq) AS tot FROM fight_enemy e) e
  JOIN fight f2 ON f2.store_id = e.store_id AND f2.seq = e.seq
  WHERE e.creature_id <> 0 AND e.group_dmg > 0
    AND e.group_dmg >= 0.6 * COALESCE(f2.group_dmg, e.tot)
  QUALIFY row_number() OVER (PARTITION BY e.store_id, e.seq ORDER BY e.group_dmg DESC) = 1
) me ON me.store_id = f.store_id AND me.seq = f.seq
LEFT JOIN creature nb ON nb.store_id = f.store_id AND f.boss LIKE 'c%'
  AND nb.creature_id = TRY_CAST(substr(f.boss, 2) AS BIGINT)
LEFT JOIN creature nm ON nm.store_id = f.store_id AND nm.creature_id = me.creature_id
"""),
    # Every fight, its damage per second, and the median of earlier similar fights.
    ("v_fights", """
WITH base AS MATERIALIZED (SELECT * FROM v_fight_base),
cand AS (
  SELECT b.store_id, b.seq, c.dps,
    row_number() OVER (PARTITION BY b.store_id, b.seq, 1 ORDER BY c.ts DESC) AS rn, 1 AS step
  FROM base b JOIN base c ON c.store_id = b.store_id AND c.usable AND c.ts < b.ts
    AND c.ts >= b.ts - INTERVAL 60 DAY
    AND (c.sp IS NULL OR b.sp IS NULL OR abs(c.sp - b.sp) <= 0.1 * b.sp)
    AND c.target_key = b.target_key AND c.group_kind IS NOT DISTINCT FROM b.group_kind
  UNION ALL
  SELECT b.store_id, b.seq, c.dps,
    row_number() OVER (PARTITION BY b.store_id, b.seq, 2 ORDER BY c.ts DESC), 2
  FROM base b JOIN base c ON c.store_id = b.store_id AND c.usable AND c.ts < b.ts
    AND c.ts >= b.ts - INTERVAL 60 DAY
    AND (c.sp IS NULL OR b.sp IS NULL OR abs(c.sp - b.sp) <= 0.1 * b.sp)
    AND c.place IS NOT DISTINCT FROM b.place AND c.group_kind IS NOT DISTINCT FROM b.group_kind
    AND c.kinds_band = b.kinds_band AND c.len_band = b.len_band
  UNION ALL
  SELECT b.store_id, b.seq, c.dps,
    row_number() OVER (PARTITION BY b.store_id, b.seq, 3 ORDER BY c.ts DESC), 3
  FROM base b JOIN base c ON c.store_id = b.store_id AND c.usable AND c.ts < b.ts
    AND c.ts >= b.ts - INTERVAL 60 DAY
    AND (c.sp IS NULL OR b.sp IS NULL OR abs(c.sp - b.sp) <= 0.1 * b.sp)
    AND c.place IS NOT DISTINCT FROM b.place AND c.group_kind IS NOT DISTINCT FROM b.group_kind
    AND c.len_band = b.len_band
),
agg AS (
  SELECT store_id, seq, step, count(*) AS n, median(dps) AS med, mad(dps) AS mad
  FROM cand WHERE rn <= 40 GROUP BY store_id, seq, step
),
pick AS (
  SELECT store_id, seq,
    arg_min(step, step) FILTER (n >= 5) AS step,
    arg_min(n, step) FILTER (n >= 5) AS n,
    arg_min(med, step) FILTER (n >= 5) AS med,
    arg_min(mad, step) FILTER (n >= 5) AS mad,
    max(n) AS best_n
  FROM agg GROUP BY store_id, seq
)
SELECT b.store_id, b.char_name, b.seq, b.rev, b.ts, b.day_local, b.enemy_name, b.sname,
  b.place, b.inst, b.zone, b.group_size, b.group_kind, b.boss, b.main_enemy, b.target_key,
  b.combat_s, b.meter_s, b.pulls, b.len_band, b.kinds, b.kinds_band, b.enemy_count, b.count_quality,
  b.my_dmg, b.group_dmg, round(b.dps, 1) AS dps,
  round(100.0 * b.my_dmg / NULLIF(b.group_dmg, 0), 1) AS my_share_pct,
  b.my_taken, b.deaths, b.mana_used, b.mana_max, b.level, b.ilvl, b.sp, b.gear_seq,
  b.flags, b.holy, b.end_src, b.usable,
  round(p.med, 1) AS usual_dps,
  COALESCE(p.n, p.best_n, 0) AS usual_n,
  round(1.4826 * p.mad, 1) AS usual_spread,
  CASE p.step WHEN 1 THEN 'usual for this enemy' WHEN 2 THEN 'usual for fights like this'
       WHEN 3 THEN 'usual here' END AS usual_label,
  CASE WHEN b.dps IS NOT NULL AND p.med > 0 THEN round(100.0 * (b.dps - p.med) / p.med, 1) END AS vs_usual_pct,
  CASE WHEN b.dps IS NULL THEN NULL
       WHEN p.n IS NULL THEN COALESCE(p.best_n, 0) || ' of 5 similar fights needed'
       WHEN p.n < 8 THEN 'early'
       WHEN abs(b.dps - p.med) > 0.1 * p.med AND abs(b.dps - p.med) > 1.4826 * p.mad
         THEN CASE WHEN b.dps > p.med THEN 'above usual' ELSE 'below usual' END
       ELSE 'normal range' END AS verdict
FROM base b LEFT JOIN pick p ON p.store_id = b.store_id AND p.seq = b.seq
"""),
    ("v_dps_by_enemy", """
SELECT store_id, char_name, target_key, any_value(enemy_name) AS enemy_name,
  count(*) AS fights, round(median(dps), 1) AS dps_p50,
  round(quantile_cont(dps, 0.25), 1) AS dps_p25, round(quantile_cont(dps, 0.75), 1) AS dps_p75,
  round(max(dps), 1) AS dps_max, sum(my_dmg) AS my_dmg, round(sum(combat_s), 1) AS combat_s,
  min(ts) AS first_ts, max(ts) AS last_ts
FROM v_fight_base
WHERE target_key IS NOT NULL AND dps IS NOT NULL
  AND NOT regexp_matches(COALESCE(flags, ''), '[tny]')
GROUP BY store_id, char_name, target_key
"""),
    # Raw fights where we have them; the addon's own day summary only for days
    # with no raw fight in the database, so no day is counted twice.
    ("v_dps_by_day", """
WITH base AS MATERIALIZED (SELECT * FROM v_fight_base WHERE ts IS NOT NULL)
SELECT store_id, char_name, day_local AS day, count(*) AS fights,
  round(sum(combat_s), 1) AS combat_s, sum(my_dmg) AS my_dmg,
  round(sum(my_dmg) FILTER (combat_s > 0) / NULLIF(sum(combat_s) FILTER (my_dmg IS NOT NULL), 0), 1) AS dps_overall,
  round(quantile_cont(dps, 0.25) FILTER (usable), 1) AS dps_p25,
  round(median(dps) FILTER (usable), 1) AS dps_p50,
  round(quantile_cont(dps, 0.75) FILTER (usable), 1) AS dps_p75,
  round(max(dps) FILTER (usable), 1) AS dps_max,
  round(median(sp) FILTER (usable), 0) AS sp_p50,
  'fights' AS source
FROM base GROUP BY store_id, char_name, day_local
UNION ALL
SELECT d.store_id, s.name, DATE '1970-01-01' + CAST(d.day AS INTEGER), sum(d.fights),
  round(sum(d.combat_s), 1), sum(d.my_dmg),
  round(sum(d.my_dmg) / NULLIF(sum(d.combat_s), 0), 1),
  round(min(d.dps_p25), 1),
  round(sum(d.dps_p50 * d.fights) FILTER (d.dps_p50 IS NOT NULL)
        / NULLIF(sum(d.fights) FILTER (d.dps_p50 IS NOT NULL), 0), 1),
  round(max(d.dps_p75), 1), round(max(d.dps_max), 1), round(max(d.sp_p50), 0),
  'day summary' AS source
FROM fight_day d LEFT JOIN store s USING (store_id)
WHERE NOT EXISTS (SELECT 1 FROM fight f WHERE f.store_id = d.store_id
                  AND floor(epoch(f.ts) / 86400) = d.day)
GROUP BY d.store_id, s.name, d.day
"""),
    ("v_gold_by_day", """
SELECT g.store_id, s.name AS char_name, DATE '1970-01-01' + CAST(g.day AS INTEGER) AS day,
  round(g.open_cp / 10000.0, 2) AS open_gold, round(g.close_cp / 10000.0, 2) AS close_gold,
  round(g.min_cp / 10000.0, 2) AS min_gold, round(g.max_cp / 10000.0, 2) AS max_gold,
  round((g.close_cp - g.open_cp) / 10000.0, 2) AS change_in_day_gold,
  round((g.close_cp - lag(g.close_cp) OVER (PARTITION BY g.store_id ORDER BY g.day)) / 10000.0, 2)
    AS change_since_prev_gold,
  round(g.played_s / 3600.0, 2) AS played_h, g.close_cp
FROM gold_day g LEFT JOIN store s USING (store_id)
"""),
    ("v_gear_by_day", """
SELECT g.store_id, s.name AS char_name, CAST(g.ts AS DATE) AS day,
  arg_max(g.seq, g.seq) AS gear_seq, arg_max(g.level, g.seq) AS level,
  arg_max(g.ilvl_eq, g.seq) AS ilvl_eq, arg_max(g.ilvl_all, g.seq) AS ilvl_all,
  arg_max(g.bis, g.seq) AS bis, arg_max(g.near, g.seq) AS near, arg_max(g.rated, g.seq) AS rated,
  arg_max(g.preset, g.seq) AS preset, arg_max(g.rules_ver, g.seq) AS rules_ver,
  arg_max(g.score, g.seq) AS score, arg_max(g.sp, g.seq) AS sp, arg_max(g.hit, g.seq) AS hit,
  arg_max(g.crit, g.seq) AS crit, arg_max(g.intellect, g.seq) AS intellect,
  count(*) AS snapshots
FROM gear g LEFT JOIN store s USING (store_id)
WHERE g.ts IS NOT NULL
GROUP BY g.store_id, s.name, CAST(g.ts AS DATE)
"""),
    # Newest known price per item, from any source (--market files or the addon's own watch list).
    ("v_price_latest", """
SELECT item, arg_max(price_cp, ts) AS price_cp, max(ts) AS ts, arg_max(source, ts) AS source
FROM (
  SELECT item, ts, low_cp AS price_cp, source FROM price WHERE variant = '' AND low_cp > 0
  UNION ALL
  SELECT item, COALESCE(seen_ts, to_timestamp(day * 86400.0)), last_cp, 'addon watch'
  FROM watch_price WHERE span = 1 AND last_cp > 0
) GROUP BY item
"""),
    # Estimated profit of each craft batch: when it was made, and at the newest prices.
    ("v_craft_profit", """
SELECT c.store_id, s.name AS char_name, c.seq, c.ts, c.recipe, r.name AS recipe_name,
  COALESCE(c.item, r.out_item) AS item, c.times, c.qty,
  c.cost_cp, c.sale_net_cp, c.sale_net_cp - c.cost_cp AS profit_then_cp,
  round((c.sale_net_cp - c.cost_cp) / 10000.0, 2) AS profit_then_gold,
  CASE WHEN rc.n = rc.n_priced THEN rc.unit_cost * COALESCE(c.times, 1) END AS cost_now_cp,
  CAST(floor(pl.price_cp * c.qty * 0.95) AS BIGINT) AS sale_net_now_cp,
  CAST(floor(pl.price_cp * c.qty * 0.95) AS BIGINT)
    - CASE WHEN rc.n = rc.n_priced THEN rc.unit_cost * COALESCE(c.times, 1) END AS profit_now_cp,
  round((floor(pl.price_cp * c.qty * 0.95)
    - CASE WHEN rc.n = rc.n_priced THEN rc.unit_cost * COALESCE(c.times, 1) END) / 10000.0, 2) AS profit_now_gold,
  least(pl.ts, rc.oldest_ts) AS prices_now_from, c.price_at_cp, c.price_src, c.flags
FROM craft c
LEFT JOIN store s USING (store_id)
LEFT JOIN recipe r ON r.store_id = c.store_id AND r.recipe = c.recipe
LEFT JOIN v_price_latest pl ON pl.item = COALESCE(c.item, r.out_item)
LEFT JOIN (
  SELECT rr.store_id, rr.recipe, sum(rr.qty * p.price_cp) AS unit_cost, count(*) AS n,
    count(p.price_cp) FILTER (rr.qty IS NOT NULL) AS n_priced, min(p.ts) AS oldest_ts
  FROM recipe_reagent rr LEFT JOIN v_price_latest p ON p.item = rr.item
  GROUP BY rr.store_id, rr.recipe
) rc ON rc.store_id = c.store_id AND rc.recipe = c.recipe
"""),
]


# a file read again with --force only refreshes its line in import_file
IMPORT_FILE_AGAIN = """ ON CONFLICT (sha256, tool_ver) DO UPDATE SET imported_ts = excluded.imported_ts, path = excluded.path,
              file_ts = excluded.file_ts, n_new = excluded.n_new, n_changed = excluded.n_changed,
              n_unchanged = excluded.n_unchanged, n_rejected = excluded.n_rejected"""


class Problem(Exception):
    """Something the owner should read; not a crash."""


def open_db(path):
    try:
        import duckdb
    except ImportError:
        raise Problem('The Python package "duckdb" is not installed. Run:  python -m pip install duckdb')
    is_new = path == ':memory:' or not os.path.exists(path)
    try:
        con = duckdb.connect(path)
    except Exception as e:
        raise Problem('Cannot open the database %s\n  %s\n  Is it open in another program? Close it and try again.'
                      % (path, str(e).splitlines()[0]))
    con.execute('SET enable_progress_bar = false')
    have = None
    if not is_new:
        try:
            row = con.execute("SELECT value FROM meta WHERE key = 'db_schema'").fetchone()
            have = int(row[0]) if row else None
        except Exception:
            have = None
    if have is not None and have > DB_SCHEMA:
        con.close()
        raise Problem('This database was made by a newer version of the tool (layout %d, this tool knows %d).'
                      % (have, DB_SCHEMA))
    if have is not None and have < DB_SCHEMA and path != ':memory:':
        con.close()                               # keep a copy before changing the layout
        shutil.copy2(path, '%s.before-layout-%d' % (path, DB_SCHEMA))
        con = duckdb.connect(path)
        con.execute('SET enable_progress_bar = false')
    for sql in schema_sql():
        con.execute(sql)
    for name, body in VIEWS:
        con.execute('CREATE OR REPLACE VIEW %s AS %s' % (name, body))
    con.execute("INSERT INTO meta VALUES ('db_schema', ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
                [str(DB_SCHEMA)])
    return con


def _cast(name, typ):
    if typ == 'TIMESTAMPTZ':
        return 'to_timestamp(CAST(%s AS DOUBLE))' % name
    if typ == 'TEXT':
        return name
    return 'CAST(%s AS %s)' % (name, typ)


class Stager:
    """Loads many rows fast: writes them to a temporary CSV file and lets DuckDB read it.
    (Row-by-row inserts are far too slow for 100,000 price rows.)"""

    def __init__(self, con):
        self.con = con
        self.dir = tempfile.mkdtemp(prefix='shockblessed-import-')
        self.n = 0

    def close(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def load(self, cols, rows):
        """cols [(name, sqltype)], rows tuples -> name of a temp table with typed columns."""
        self.n += 1
        name = 'stage_%d' % self.n
        path = os.path.join(self.dir, name + '.csv')
        with open(path, 'w', newline='', encoding='utf-8') as fh:
            w = csv.writer(fh, quoting=csv.QUOTE_NOTNULL, lineterminator='\n')
            w.writerow([c for c, _ in cols])
            w.writerows(rows)
        coldef = '{' + ', '.join("'%s': 'VARCHAR'" % c for c, _ in cols) + '}'
        self.con.execute(
            'CREATE OR REPLACE TEMP TABLE %s AS SELECT %s FROM read_csv(?, header = true, '
            "auto_detect = false, columns = %s, delim = ',', quote = '\"', escape = '\"', "
            "nullstr = '', allow_quoted_nulls = false, parallel = false, max_line_size = 40000000)"
            % (name, ', '.join('%s AS %s' % (_cast(c, t), c) for c, t in cols), coldef), [path])
        os.remove(path)
        return name

    def upsert(self, table, cols, pk, rows):
        if not rows:
            return
        st = self.load(cols, rows)
        names = [c for c, _ in cols]
        sets = ', '.join('%s = excluded.%s' % (c, c) for c in names if c not in pk)
        self.con.execute('INSERT INTO %s (%s) SELECT %s FROM %s ON CONFLICT (%s) DO %s' % (
            table, ', '.join(names), ', '.join(names), st, ', '.join(pk),
            'UPDATE SET ' + sets if sets else 'NOTHING'))
        self.con.execute('DROP TABLE %s' % st)


# --------------------------------------------------------------------------
# 4. Reading files safely
# --------------------------------------------------------------------------

def stable_read(path, tries=5, wait=0.4):
    """Read a file that the game may be writing. Returns (bytes, mtime, size).
    Opens read-only. Reads again if size or time changed while reading."""
    for _ in range(tries):
        a = os.stat(path)
        if a.st_size > MAX_FILE:
            raise Problem('file is larger than %d MB' % (MAX_FILE >> 20))
        with open(path, 'rb') as fh:
            data = fh.read(MAX_FILE + 1)
        b = os.stat(path)
        if (a.st_size, a.st_mtime_ns) == (b.st_size, b.st_mtime_ns) and len(data) == b.st_size:
            return data, b.st_mtime, b.st_size
        time.sleep(wait)
    raise Problem('the file kept changing while it was read (is the game saving?). Try again.')


def find_history_files(wtf):
    """Every per-character Shockblessed.lua under WTF\\Account\\<acct>\\<realm>\\<char>\\SavedVariables."""
    out = []
    acc_root = os.path.join(wtf, 'Account')
    if not os.path.isdir(acc_root):
        return out
    for acct in sorted(os.listdir(acc_root)):
        ad = os.path.join(acc_root, acct)
        if not os.path.isdir(ad) or acct == 'SavedVariables':
            continue
        for realm in sorted(os.listdir(ad)):
            rd = os.path.join(ad, realm)
            if not os.path.isdir(rd) or realm == 'SavedVariables':
                continue
            for char in sorted(os.listdir(rd)):
                p = os.path.join(rd, char, 'SavedVariables', 'Shockblessed.lua')
                if os.path.isfile(p):
                    out.append(p)
    return out


def find_account_files(wtf, filename):
    out = []
    acc_root = os.path.join(wtf, 'Account')
    if os.path.isdir(acc_root):
        for acct in sorted(os.listdir(acc_root)):
            p = os.path.join(acc_root, acct, 'SavedVariables', filename)
            if os.path.isfile(p):
                out.append(p)
    return out


def already_imported(con, sha):
    return con.execute('SELECT 1 FROM import_file WHERE sha256 = ? AND tool_ver = ?',
                       [sha, TOOL_VER]).fetchone() is not None


def utc(ts):
    return datetime.datetime.fromtimestamp(ts, datetime.timezone.utc)


# --------------------------------------------------------------------------
# 5. Importing one character's history
# --------------------------------------------------------------------------

class FileResult:
    def __init__(self, path):
        self.path = path
        self.status = ''          # imported / same / none / failed / rolled back
        self.message = ''
        self.who = ''
        self.store_id = None
        self.counts = {}          # label -> [new, changed, unchanged, rejected]
        self.warnings = []
        self.rejects = []         # (kind, idx, raw, reason)


def _rows_of(tbl):
    """A Lua array of strings -> [(index, value)] in order."""
    if not isinstance(tbl, dict):
        return []
    ints = sorted(k for k in tbl if isinstance(k, int))
    out = [(k, tbl[k]) for k in ints]
    out += [(repr(k), tbl[k]) for k in tbl if not isinstance(k, int)]
    return out


def read_history(H, res):
    """Parsed ShockblessedHistory -> (store info, {kind: [Row]}). Fills res.rejects.
    Raises Problem when the file as a whole cannot be used."""
    if not isinstance(H, dict):
        raise Problem('ShockblessedHistory is not a table')
    v = H.get(b'v')
    if not isinstance(v, int) or isinstance(v, bool) or v < 1:
        raise Problem('ShockblessedHistory has no format number (v)')
    if v > KNOWN_V:
        raise Problem('this file was written in a newer format (v = %d, this tool knows %d). '
                      'Nothing was imported from it. Get the newer import tool.' % (v, KNOWN_V))
    store = H.get(b'store')
    if not isinstance(store, bytes) or not store or len(store) > 100:
        raise Problem('ShockblessedHistory has no store id')
    char = H.get(b'char') if isinstance(H.get(b'char'), dict) else {}
    info = {'v': v, 'store_id': text(store)}
    for k in ('name', 'realm', 'class', 'guid'):
        x = char.get(k.encode())
        info[k] = text(x)[:200] if isinstance(x, bytes) else None
    cols = H.get(b'cols') if isinstance(H.get(b'cols'), dict) else {}
    rows = {}
    for kind in KIND_ORDER:
        spec = KINDS[kind]
        tbl = H.get(kind.encode())
        if not isinstance(tbl, dict) or not tbl:
            rows[kind] = []
            continue
        cl = cols.get(kind.encode())
        if not isinstance(cl, bytes) or not cl:
            raise Problem('the file has %s but no column list for them (cols.%s)' % (spec['label'], kind))
        names = [x.strip() for x in text(cl).split('|')]
        if len(set(names)) != len(names) or '' in names:
            raise Problem('the column list cols.%s is damaged' % kind)
        have = {f: d for f, d, t in spec['cols'] if f in names}
        missing = [k for k in spec['key'] if k not in have.values() and k not in spec.get('outer', ())
                   and not (kind == 'p' and k == 'span')]
        if missing:
            raise Problem('the column list cols.%s has no %s' % (kind, ', '.join(missing)))
        items = []                               # (idx label, outer key tuple, value)
        if kind == 'p':
            for item, sub in tbl.items():
                if not isinstance(item, int) or isinstance(item, bool) or not isinstance(sub, dict):
                    res.rejects.append((kind, repr(item), repr(sub)[:200], 'not an item id with a list of rows'))
                    continue
                items += [('%s/%s' % (item, i), (item,), val) for i, val in _rows_of(sub)]
        elif spec.get('outer'):
            for k, val in tbl.items():
                if not isinstance(k, int) or isinstance(k, bool):
                    res.rejects.append((kind, repr(k), repr(val)[:200], 'the id is not a number'))
                    continue
                items.append((str(k), (k,), val))
        else:
            items = [(str(i), (), val) for i, val in _rows_of(tbl)]
        best = {}
        for idx, outer, val in items:
            if not isinstance(val, bytes):
                res.rejects.append((kind, idx, repr(val)[:200], 'the row is not a string'))
                continue
            raw = text(val)
            try:
                r = convert_row(kind, names, raw, outer)
            except BadRow as e:
                res.rejects.append((kind, idx, raw, str(e)))
                continue
            old = best.get(r.key)
            if old is not None:
                if spec.get('rev') and r.rev > old[1].rev:
                    res.rejects.append((kind, old[0], old[1].raw, 'same id twice in the file; kept the higher rev'))
                else:
                    res.rejects.append((kind, idx, raw, 'same id twice in the file; kept the first'))
                    continue
            best[r.key] = (idx, r)
        rows[kind] = [r for _, r in best.values()]
        res.counts[spec['label']] = [0, 0, 0, sum(1 for x in res.rejects if x[0] == kind)]
    info['total'] = sum(len(x) for x in rows.values()) + len(res.rejects)
    return info, rows


def write_history(con, info, rows, res, sha, path, mtime, size):
    """All database changes for one file, inside the caller's transaction."""
    store = info['store_id']
    src = mtime
    stager = Stager(con)
    try:
        con.execute("""INSERT INTO store VALUES (?, ?, ?, ?, ?, ?, now(), to_timestamp(?))
            ON CONFLICT (store_id) DO UPDATE SET
              name = COALESCE(excluded.name, store.name), realm = COALESCE(excluded.realm, store.realm),
              class = COALESCE(excluded.class, store.class), guid = COALESCE(excluded.guid, store.guid),
              path = CASE WHEN excluded.last_file_ts >= store.last_file_ts THEN excluded.path ELSE store.path END,
              last_file_ts = greatest(store.last_file_ts, excluded.last_file_ts)""",
                    [store, info['name'], info['realm'], info['class'], info['guid'], path, mtime])
        for kind in KIND_ORDER:
            spec = KINDS[kind]
            rs = rows[kind]
            if not rs:
                continue
            table = spec['table']
            cnt = res.counts[spec['label']]
            pkcols = spec['key']
            has_rev = bool(spec.get('rev'))
            existing = {}
            for rec in con.execute('SELECT %s, raw, epoch(src_ts), %s FROM %s WHERE store_id = ?' % (
                    ', '.join(pkcols), 'rev' if has_rev else 'NULL', table), [store]).fetchall():
                existing[tuple(rec[:len(pkcols)])] = rec[len(pkcols):]
            # rows lost between imports: the file starts after the newest row we hold
            if pkcols == ('seq',) and existing:
                newest = max(k[0] for k in existing)
                oldest = min(r.key[0] for r in rs)
                if oldest > newest + 1:
                    res.warnings.append(
                        'GAP in %s: the database ends at number %d but this file starts at %d. '
                        '%d record(s) in between were removed by the game before they were imported. '
                        'Import more often.' % (spec['label'], newest, oldest, oldest - newest - 1))
            write, clashes = [], 0
            for r in rs:
                old = existing.get(r.key)
                if old is None:
                    cnt[0] += 1
                    write.append(r)
                    continue
                old_raw, old_src, old_rev = old
                if old_raw == r.raw:
                    cnt[2] += 1
                elif has_rev:
                    if r.rev > (old_rev or 0):
                        cnt[1] += 1
                        write.append(r)
                    else:
                        cnt[2] += 1
                        if r.rev == (old_rev or 0):
                            clashes += 1
                elif src + 0.001 >= (old_src or 0):
                    cnt[1] += 1
                    write.append(r)
                else:
                    cnt[2] += 1
            if clashes:
                res.warnings.append('%d of the %s differ from the stored copy but carry the same rev; '
                                    'the stored copy was kept.' % (clashes, spec['label']))
            if not write:
                continue
            tcols = table_columns(kind)
            out = []
            for r in write:
                v = r.vals
                out.append(tuple(store if c == 'store_id' else r.raw if c == 'raw' else src if c == 'src_ts'
                                 else v.get(c) for c, _ in tcols))
            stager.upsert(table, tcols, ('store_id',) + pkcols, out)
            for (k, field), cspec in CHILDREN.items():
                if k != kind:
                    continue
                ccols = child_columns(cspec)
                cpk = child_pk(cspec)
                crow, parents = [], []
                for r in write:
                    parents.append((store,) + r.key)
                    for ch in r.children[cspec['table']]:
                        crow.append((store,) + r.key + ch)
                # remove child rows that the rewritten parent no longer lists
                pst = stager.load(ccols[:1 + len(cspec['parent'])], parents)
                cst = stager.load(ccols, crow)
                pj = ' AND '.join('p.%s = t.%s' % (c, c) for c in cpk[:-1])
                cj = ' AND '.join('c.%s = t.%s' % (c, c) for c in cpk)
                con.execute('DELETE FROM %s t WHERE EXISTS (SELECT 1 FROM %s p WHERE %s) '
                            'AND NOT EXISTS (SELECT 1 FROM %s c WHERE %s)'
                            % (cspec['table'], pst, pj, cst, cj))
                stager.upsert(cspec['table'], ccols, cpk, crow)
        if res.rejects:
            save_rejects(con, stager, res, sha, path, store)
        tot = [sum(c[i] for c in res.counts.values()) for i in range(4)]
        con.execute('INSERT INTO import_file VALUES (?, ?, ?, ?, to_timestamp(?), ?, now(), ?, ?, ?, ?, ?, ?)' + IMPORT_FILE_AGAIN,
                    [sha, TOOL_VER, 'history', path, mtime, size, info['v'], store,
                     tot[0], tot[1], tot[2], len(res.rejects)])
    finally:
        stager.close()


def save_rejects(con, stager, res, sha, path, store):
    cols = [('sha256', 'TEXT'), ('kind', 'TEXT'), ('idx', 'TEXT'), ('path', 'TEXT'), ('store_id', 'TEXT'),
            ('raw', 'TEXT'), ('reason', 'TEXT'), ('imported_ts', 'TIMESTAMPTZ')]
    now = time.time()
    seen, out = set(), []
    for kind, idx, raw, reason in res.rejects:
        if (kind, idx) in seen:
            idx = '%s#%d' % (idx, len(seen))
        seen.add((kind, idx))
        out.append((sha, kind, idx, path, store, raw.replace('\x00', ' ')[:4000], reason, now))
    st = stager.load(cols, out)
    con.execute('INSERT INTO reject SELECT * FROM %s ON CONFLICT DO NOTHING' % st)


def import_history_file(con, path, force=False):
    res = FileResult(path)
    try:
        data, mtime, size = stable_read(path)
    except (OSError, Problem) as e:
        res.status, res.message = 'failed', 'could not read the file: %s' % e
        return res
    if b'ShockblessedHistory' not in data:
        res.status = 'none'
        return res
    sha = hashlib.sha256(data).hexdigest()
    if not force and already_imported(con, sha):
        res.status = 'same'
        return res
    try:
        parsed = parse_lua(data)
    except LuaDataError as e:
        res.status = 'failed'
        res.message = ('the file is damaged, cut short, or holds something that is not plain data: %s. '
                       'Nothing was imported from it.' % e)
        return res
    except RecursionError:
        res.status, res.message = 'failed', 'the file is nested too deep. Nothing was imported from it.'
        return res
    if 'ShockblessedHistory' not in parsed:
        res.status = 'none'
        return res
    try:
        info, rows = read_history(parsed['ShockblessedHistory'], res)
    except Problem as e:
        res.status, res.message = 'failed', str(e)
        return res
    res.store_id = info['store_id']
    res.who = '%s-%s' % (info['name'] or '?', info['realm'] or '?')
    bad, total = len(res.rejects), info['total']
    if total and bad / total > MAX_BAD:
        res.status = 'rolled back'
        res.message = ('%d of %d rows could not be understood (more than %g%%). Nothing was imported from '
                       'this file. The bad rows are listed in the table "reject".' % (bad, total, MAX_BAD * 100))
        st = Stager(con)
        try:
            con.execute('BEGIN')
            save_rejects(con, st, res, sha, path, info['store_id'])
            con.execute('COMMIT')
        except Exception:
            _rollback(con)
        finally:
            st.close()
        return res
    try:
        con.execute('BEGIN')
        write_history(con, info, rows, res, sha, path, mtime, size)
        con.execute('COMMIT')
        res.status = 'imported'
    except Exception as e:
        _rollback(con)
        res.status = 'failed'
        res.message = 'database error, nothing was imported from this file: %s' % str(e).splitlines()[0]
        for c in res.counts.values():
            c[0] = c[1] = c[2] = 0
    return res


def _rollback(con):
    try:
        con.execute('ROLLBACK')
    except Exception:
        pass


# --------------------------------------------------------------------------
# 6. Market prices from other addons (--market)
# --------------------------------------------------------------------------

FG_SCHEMA = 1            # ForeverGuideDB.schema this reader was checked against
AUCTIONATOR_DB = 8       # AUCTIONATOR_PRICE_DATABASE.__dbversion likewise


def _is_int(x):
    return isinstance(x, int) and not isinstance(x, bool)


def forever_guide_prices(parsed):
    """ForeverGuideDB.ah[market].items[itemID] = {m = lowest price now, q = on sale, t = seen, a = average}."""
    db = parsed.get('ForeverGuideDB')
    if not isinstance(db, dict):
        raise Problem('no ForeverGuideDB in the file')
    if db.get(b'schema') != FG_SCHEMA:
        raise Problem('Forever Guide data format is %r, this tool knows %d' % (db.get(b'schema'), FG_SCHEMA))
    ah = db.get(b'ah')
    if not isinstance(ah, dict):
        raise Problem('no auction data (ForeverGuideDB.ah) in the file')
    rows, odd = [], 0
    for mk, store in ah.items():
        if not isinstance(mk, bytes) or not isinstance(store, dict) or not isinstance(store.get(b'items'), dict):
            continue
        market = text(mk)
        for item, e in store[b'items'].items():
            if not (_is_int(item) and isinstance(e, dict)):
                odd += 1
                continue
            m, t, q, a = e.get(b'm'), e.get(b't'), e.get(b'q'), e.get(b'a')
            if not (_is_int(m) and m > 0 and _is_int(t) and T_MIN <= t <= T_MAX):
                odd += 1
                continue
            rows.append((market, item, '', t, 'forever_guide', m, m,
                         q if _is_int(q) else None, a if _is_int(a) else None))
    return rows, odd


def auctionator_day0():
    # Auctionator counts days from local midnight, 1 Jan 2020, on the PC that ran the game.
    return time.mktime((2020, 1, 1, 0, 0, 0, 0, 0, -1))


def auctionator_prices(parsed):
    """AUCTIONATOR_PRICE_DATABASE[realm] = CBOR chunks {itemKey = {h = {day = high}, l = {day = low}, a = {day = qty}}}."""
    db = parsed.get('AUCTIONATOR_PRICE_DATABASE')
    if not isinstance(db, dict):
        raise Problem('no AUCTIONATOR_PRICE_DATABASE in the file')
    if db.get(b'__dbversion') != AUCTIONATOR_DB:
        raise Problem('Auctionator data format is %r, this tool knows %d' % (db.get(b'__dbversion'), AUCTIONATOR_DB))
    day0 = auctionator_day0()
    rows, odd = [], 0

    def num(x):
        return int(x) if isinstance(x, (int, float)) and not isinstance(x, bool) and x == x else None

    for realm, val in db.items():
        if not isinstance(realm, bytes) or realm.startswith(b'__'):
            continue
        market = text(realm)
        chunks = []
        if isinstance(val, bytes):
            chunks = [cbor_load(val)]
        elif isinstance(val, dict):
            packed = [x for x in val.values() if isinstance(x, bytes)]
            if packed:                               # {chunk, chunk, ..., serialized = true}
                chunks = [cbor_load(x) for x in packed]
            else:                                    # plain Lua tables (older saves)
                chunks = [{text(k) if isinstance(k, bytes) else str(k): _plain(v)
                           for k, v in val.items() if isinstance(v, dict)}]
        for chunk in chunks:
            if not isinstance(chunk, dict):
                raise ValueError('price chunk is not a map')
            for key, e in chunk.items():
                key = str(key)
                parts = key.split(':')
                if key.isdigit():
                    item, variant = int(key), ''
                elif parts[0] in ('g', 'gr') and len(parts) >= 2 and parts[1].isdigit():
                    item, variant = int(parts[1]), key
                else:
                    odd += 1
                    continue
                if not isinstance(e, dict) or not isinstance(e.get('h'), dict):
                    odd += 1
                    continue
                low = e.get('l') if isinstance(e.get('l'), dict) else {}
                qty = e.get('a') if isinstance(e.get('a'), dict) else {}
                for day, high in e['h'].items():
                    d, hi = str(day), num(high)
                    if not d.isdigit() or hi is None or hi <= 0 or int(d) > 40000:
                        odd += 1
                        continue
                    lo = num(low.get(day))
                    rows.append((market, item, variant, day0 + int(d) * 86400, 'auctionator',
                                 lo if lo and lo > 0 else hi, hi, num(qty.get(day)), None))
    return rows, odd


def _plain(v):
    if isinstance(v, dict):
        return {text(k) if isinstance(k, bytes) else str(k): _plain(x) for k, x in v.items()}
    return text(v)


MARKET_SOURCES = [
    ('forever_guide', 'Forever Guide', 'ForeverGuide.lua', forever_guide_prices),
    ('auctionator', 'Auctionator', 'Auctionator.lua', auctionator_prices),
]


def import_market(con, wtf, out, force=False):
    """Returns True when nothing failed (a skipped source is only a warning)."""
    ok = True
    for kind, label, fname, reader in MARKET_SOURCES:
        files = find_account_files(wtf, fname)
        if not files:
            out('  %s: no saved file found, skipped.' % label)
            continue
        for path in files:
            rel = os.path.relpath(path, wtf)
            try:
                data, mtime, size = stable_read(path)
            except (OSError, Problem) as e:
                out('  WARNING %s: could not read %s (%s). Skipped.' % (label, rel, e))
                continue
            sha = hashlib.sha256(data).hexdigest()
            if not force and already_imported(con, sha):
                out('  %s: no change since the last import.' % label)
                continue
            try:
                rows, odd = reader(parse_lua(data))
            except (Problem, ValueError, RecursionError) as e:
                out('  WARNING %s: %s. This source was skipped.' % (label, e))
                continue
            dedup = {}
            for r in rows:
                dedup[(r[0], r[1], r[2], r[3])] = r
            rows = list(dedup.values())
            st = Stager(con)
            try:
                con.execute('BEGIN')
                before = con.execute('SELECT count(*) FROM price').fetchone()[0]
                st.upsert('price', PRICE_COLS, PRICE_PK, rows)
                after = con.execute('SELECT count(*) FROM price').fetchone()[0]
                con.execute('INSERT INTO import_file VALUES (?, ?, ?, ?, to_timestamp(?), ?, now(), ?, NULL, ?, ?, ?, ?)' + IMPORT_FILE_AGAIN,
                            [sha, TOOL_VER, kind, path, mtime, size, None,
                             after - before, 0, len(rows) - (after - before), odd])
                con.execute('COMMIT')
                items = len({(r[0], r[1]) for r in rows})
                out('  %s: %d prices for %d items read, %d new in the database%s.' % (
                    label, len(rows), items, after - before,
                    ', %d entries without a usable price left out' % odd if odd else ''))
            except Exception as e:
                _rollback(con)
                ok = False
                out('  ERROR %s: database error, nothing imported from it: %s' % (label, str(e).splitlines()[0]))
            finally:
                st.close()
    return ok


# --------------------------------------------------------------------------
# 7. Report
# --------------------------------------------------------------------------

def gold(cp):
    if cp is None:
        return '?'
    sign = '-' if cp < 0 else ''
    cp = abs(int(cp))
    return '%s%dg %02ds' % (sign, cp // 10000, cp // 100 % 100)


def _n(v, fmt='%.0f'):
    return '?' if v is None else fmt % v


def print_report(con, out):
    q = lambda sql, *a: con.execute(sql, list(a)).fetchall()
    out('')
    out('==== Summary ====')
    stores = q('SELECT store_id, name, realm FROM store ORDER BY last_file_ts DESC')
    if not stores:
        out('No fight history in the database yet.')
        out('The addon writes its history file when you log out or type /reload. Play, log out, then run this again.')
    for sid, name, realm in stores:
        out('')
        out('%s-%s  (store %s)' % (name or '?', realm or '?', sid))
        n, first, last = q('SELECT count(*), min(ts), max(ts) FROM fight WHERE store_id = ?', sid)[0]
        if n:
            out('  Fights kept: %d%s' % (n, ', from %s to %s' % (first.strftime('%Y-%m-%d'), last.strftime('%Y-%m-%d'))
                                        if first else ''))
        days = q('SELECT day, fights, dps_p50, dps_max, source FROM v_dps_by_day WHERE store_id = ? '
                 'ORDER BY day DESC LIMIT 7', sid)
        if days:
            out('  Damage per second by day (newest first; usual = median of fights of 15 s or more):')
            for day, fights, p50, mx, source in days:
                out('    %s  %3d fights  usual %s  best %s%s' % (
                    day, fights, _n(p50), _n(mx), '' if source == 'fights' else '  (day summary only)'))
        en = q('SELECT enemy_name, target_key, fights, dps_p50, dps_max FROM v_dps_by_enemy WHERE store_id = ? '
               'ORDER BY fights DESC, dps_p50 DESC LIMIT 5', sid)
        if en:
            out('  Most fought enemies:')
            for nm, key, fights, p50, mx in en:
                out('    %-28s %3d fights  usual %s  best %s' % ((nm or key)[:28], fights, _n(p50), _n(mx)))
        lastf = q('SELECT ts, enemy_name, dps, usual_dps, vs_usual_pct, verdict, usual_label FROM v_fights '
                  'WHERE store_id = ? AND dps IS NOT NULL AND ts IS NOT NULL ORDER BY ts DESC LIMIT 1', sid)
        if lastf:
            ts, nm, dps, usual, pct, verdict, label = lastf[0]
            line = '  Last fight: %s, %s, %s damage per second' % (ts.strftime('%Y-%m-%d %H:%M'), nm or '?', _n(dps))
            if usual is not None and verdict not in (None, 'early'):
                line += ' against %s (%+.0f%%): %s, %s' % (_n(usual), pct or 0, verdict, label)
            elif verdict:
                line += ' (%s)' % verdict
            out(line)
        gd = q('SELECT day, close_cp, change_since_prev_gold FROM v_gold_by_day WHERE store_id = ? '
               'ORDER BY day DESC LIMIT 5', sid)
        if gd:
            out('  Gold held at the end of the day:')
            for day, close, chg in gd:
                out('    %s  %s%s' % (day, gold(close), '' if chg is None else '  (%+.0fg since the day before)' % chg))
        ge = q('SELECT day, ilvl_eq, bis, rated, sp, preset FROM v_gear_by_day WHERE store_id = ? ORDER BY day', sid)
        if ge:
            a, b = ge[0], ge[-1]
            out('  Gear: item level %s on %s%s; %s of %s slots best (%s), spell power %s' % (
                _n(b[1], '%.1f'), b[0], '' if len(ge) == 1 else ' (was %s on %s)' % (_n(a[1], '%.1f'), a[0]),
                _n(b[2], '%d'), _n(b[3], '%d'), b[5] or '?', _n(b[4], '%d')))
        cr = q('SELECT COALESCE(recipe_name, \'item \' || item), count(*), sum(qty), sum(profit_then_cp), '
               'sum(profit_now_cp), count(profit_then_cp), count(profit_now_cp) FROM v_craft_profit '
               'WHERE store_id = ? GROUP BY 1 ORDER BY sum(profit_then_cp) DESC NULLS LAST LIMIT 5', sid)
        if cr:
            out('  Crafts (estimated profit, before deposits; not real sales):')
            for nm, batches, qty, then, now, n_then, n_now in cr:
                out('    %-28s %3d made  then %s  at today\'s prices %s' % (
                    (nm or '?')[:28], qty or 0, gold(then) if n_then else 'unknown', gold(now) if n_now else 'unknown'))
    pr = q('SELECT source, market, count(*), count(DISTINCT item), min(ts), max(ts) FROM price GROUP BY 1, 2 ORDER BY 1, 2')
    if pr:
        out('')
        out('Auction prices kept:')
        for source, market, n, items, a, b in pr:
            out('  %-14s %-16s %7d prices, %5d items, %s to %s' % (
                source, market, n, items, a.strftime('%Y-%m-%d'), b.strftime('%Y-%m-%d')))
    rj = q('SELECT count(*) FROM reject')[0][0]
    if rj:
        out('')
        out('%d row(s) could not be understood so far. See the table "reject".' % rj)


def print_query(con, sql, out):
    """Run one question and print the answer as a plain table."""
    cur = con.execute(sql)
    if cur.description is None:
        out('Done.')
        return
    heads = [d[0] for d in cur.description]
    rows = cur.fetchmany(1000)
    more = cur.fetchone() is not None

    def show(v):
        if v is None:
            return ''
        if isinstance(v, datetime.datetime):
            return v.strftime('%Y-%m-%d %H:%M')
        if isinstance(v, float):
            return ('%.2f' % v).rstrip('0').rstrip('.')
        return str(v).replace('\n', ' ')[:60]
    cells = [[show(v) for v in r] for r in rows]
    width = [max([len(h)] + [len(r[i]) for r in cells]) for i, h in enumerate(heads)]
    num = [bool(rows) and all(isinstance(r[i], (int, float)) or r[i] is None for r in rows) for i in range(len(heads))]
    line = lambda vals: '  '.join(v.rjust(w) if n else v.ljust(w) for v, w, n in zip(vals, width, num)).rstrip()
    out(line(heads))
    out('  '.join('-' * w for w in width))
    for r in cells:
        out(line(r))
    out('(%d line%s%s)' % (len(rows), '' if len(rows) == 1 else 's', ', more not shown' if more else ''))


# --------------------------------------------------------------------------
# 8. Command line
# --------------------------------------------------------------------------

def run(argv=None, out=None):
    ap = argparse.ArgumentParser(
        description='Copy the Shockblessed addon history into a DuckDB database. The WTF folder is only read.')
    ap.add_argument('--wtf', default=DEFAULT_WTF, help='the game\'s WTF folder (default: %(default)s)')
    ap.add_argument('--db', default=DEFAULT_DB, help='database file (default: shockblessed.duckdb beside this script)')
    ap.add_argument('--market', action='store_true', help='also read auction prices saved by Forever Guide and Auctionator')
    ap.add_argument('--report', action='store_true', help='print a short summary at the end')
    ap.add_argument('--report-only', action='store_true', help='print the summary and import nothing')
    ap.add_argument('--force', action='store_true', help='read files again even if they did not change')
    ap.add_argument('--query', metavar='SQL', help='ask the database one question, print the answer, import nothing')
    args = ap.parse_args(argv)
    if out is None:
        def out(s=''):
            print(s)
    wtf = os.path.abspath(args.wtf)
    if args.query:
        if not os.path.exists(args.db):
            raise Problem('There is no database yet at %s. Run the import first.' % args.db)
        try:
            import duckdb
            con = duckdb.connect(args.db, read_only=True)       # a question can never change anything
        except Exception as e:
            raise Problem('Cannot open the database: %s' % str(e).splitlines()[0])
        try:
            print_query(con, args.query, out)
        except Exception as e:
            raise Problem('The question could not be answered: %s' % str(e).strip())
        finally:
            con.close()
        return 0
    con = open_db(args.db)
    failed = False
    try:
        if not args.report_only:
            if not os.path.isdir(wtf):
                raise Problem('The WTF folder was not found: %s\n  Give the right one with --wtf "path".' % wtf)
            out('Shockblessed import, tool version %d' % TOOL_VER)
            out('Reading from: %s' % wtf)
            out('Database:     %s' % args.db)
            out('')
            files = find_history_files(wtf)
            n_hist = 0
            for path in files:
                res = import_history_file(con, path, args.force)
                rel = os.path.relpath(path, wtf)
                if res.status == 'none':
                    continue
                n_hist += 1
                who = (' [%s]' % res.who) if res.who else ''
                if res.status == 'same':
                    out('%s: no change since the last import.' % rel)
                elif res.status == 'imported':
                    out('%s%s: imported.' % (rel, who))
                    for label, (new, chg, same, rej) in res.counts.items():
                        out('  %-15s %5d new  %5d changed  %5d unchanged  %5d rejected' % (label, new, chg, same, rej))
                    for kind, idx, raw, reason in res.rejects[:5]:
                        out('  rejected %s row %s: %s' % (kind, idx, reason))
                    if len(res.rejects) > 5:
                        out('  ... and %d more, see the table "reject".' % (len(res.rejects) - 5))
                else:
                    failed = True
                    out('%s%s: NOT imported. %s' % (rel, who, res.message))
                    for kind, idx, raw, reason in res.rejects[:5]:
                        out('  rejected %s row %s: %s' % (kind, idx, reason))
                for w in res.warnings:
                    out('  WARNING %s' % w)
            if not n_hist:
                out('No ShockblessedHistory found yet in %d character file(s).' % len(files))
                out('The game writes it only when you log out or type /reload, with the new addon version on.')
            if args.market:
                out('')
                out('Auction prices:')
                if not import_market(con, wtf, out, args.force):
                    failed = True
        if args.report or args.report_only:
            print_report(con, out)
    finally:
        con.close()
    return 1 if failed else 0


def main():
    for s in (sys.stdout, sys.stderr):
        try:
            s.reconfigure(errors='replace')
        except Exception:
            pass
    try:
        sys.exit(run())
    except Problem as e:
        print('STOPPED: %s' % e)
        sys.exit(2)


if __name__ == '__main__':
    main()
