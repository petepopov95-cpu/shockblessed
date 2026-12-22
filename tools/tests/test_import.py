"""Tests for shockblessed_import.py.  Run from the ShockblessedTools folder:

    python -m unittest discover -s tests -v

Every test builds its own pretend WTF folder in a temporary place and its own
database. The real game folder is never touched.
"""
import hashlib
import os
import shutil
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import shockblessed_import as sbi  # noqa: E402

FIX = os.path.join(HERE, 'fixtures')

COLS = {
    'f': 'seq|rev|at|end_src|combat_s|meter_s|pulls|epoch|sid|my_dmg|group_dmg|my_taken|deaths|mana_used|'
         'mana_max|place|inst|group|boss|kinds|count|nq|level|ilvl|sp|gear_seq|flags|enemies|spells|sname|zone|holy',
    'd': 'day|place|group_kind|fights|combat_s|my_dmg|dps_p25|dps_p50|dps_p75|dps_max|sp_p50',
    'c': 'seq|at|recipe|times|qty|cost|sale_net|price_at|price_src|flags|item',
    'g': 'seq|at|level|ilvl_eq|ilvl_all|bis|near|rated|preset|rules_ver|score|sp|hit|crit|int|items',
    'm': 'day|open|close|min|max|played_s',
    'p': 'day|last|low|high|qty|src|seen_at|span',
    'r': 'out|yield|reagents|name',
    'n': 'name|type|class',
}
T0 = 1797986401


def fight(seq, rev=1, at=None, dmg=20000, combat=40.0, enemies='9097,2,50100,9800', flags='', **kw):
    """One fight row in the contract's column order."""
    at = T0 + seq * 120 if at is None else at
    d = dict(seq=seq, rev=rev, at=at, end_src='l', combat_s=combat, meter_s=int(combat or 0), pulls=1, epoch=2,
             sid=seq, my_dmg=dmg, group_dmg=60000, my_taken=100, deaths=0, mana_used='', mana_max='',
             place='d', inst=229, group=5, boss='', kinds=1, count=2, nq='k', level=60, ilvl=62.4, sp=412,
             gear_seq=1, flags=flags, enemies=enemies, spells='25912,9800,120;0,198,', sname='Test', zone=250,
             holy='o')
    d.update(kw)
    return '|'.join(str(d[c]) for c in COLS['f'].split('|'))


def lua_str(s):
    b = s if isinstance(s, bytes) else s.encode('utf-8')
    return b'"' + b.replace(b'\\', b'\\\\').replace(b'"', b'\\"').replace(b'\n', b'\\n') + b'"'


def history(store='aaaa-1', v=1, cols=None, name='Kaladin', **kinds):
    """Build the text of a saved file. kinds: f=[rows], n={id: row}, p={item: [rows]} ..."""
    cols = dict(COLS, **(cols or {}))
    out = [b'ShockblessedCharDB = {\n["fights"] = {\n},\n}\nShockblessedHistory = {',
           b'["v"] = %d,' % v, b'["store"] = ' + lua_str(store) + b',',
           b'["char"] = { ["name"] = ' + lua_str(name) + b', ["realm"] = "Shockblessed", ["class"] = "PALADIN" },',
           b'["cols"] = {']
    out += [b'["%s"] = %s,' % (k.encode(), lua_str(c)) for k, c in cols.items()]
    out.append(b'},')
    for k, rows in kinds.items():
        out.append(b'["%s"] = {' % k.encode())
        if isinstance(rows, dict):
            for key, val in rows.items():
                if isinstance(val, list):
                    out.append(b'[%d] = {' % key)
                    out += [lua_str(r) + b', -- [%d]' % (i + 1) for i, r in enumerate(val)]
                    out.append(b'},')
                else:
                    out.append(b'[%d] = %s,' % (key, lua_str(val)))
        else:
            out += [lua_str(r) + b', -- [%d]' % (i + 1) for i, r in enumerate(rows)]
        out.append(b'},')
    out.append(b'["st"] = { ["dday"] = 20808 },\n}\n')
    return b'\n'.join(out)


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix='sbtest-')
        self.wtf = os.path.join(self.tmp, 'WTF')
        self.db = os.path.join(self.tmp, 'test.duckdb')
        os.makedirs(os.path.join(self.wtf, 'Account', 'ACC', 'SavedVariables'))
        self.lines = []

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def put(self, data, char='Kaladin', mtime=None):
        d = os.path.join(self.wtf, 'Account', 'ACC', 'Shockblessed', char, 'SavedVariables')
        os.makedirs(d, exist_ok=True)
        p = os.path.join(d, 'Shockblessed.lua')
        with open(p, 'wb') as fh:
            fh.write(data)
        if mtime:
            os.utime(p, (mtime, mtime))
        return p

    def put_account(self, name, data):
        p = os.path.join(self.wtf, 'Account', 'ACC', 'SavedVariables', name)
        with open(p, 'wb') as fh:
            fh.write(data)
        return p

    def run_tool(self, *extra):
        self.lines = []
        code = sbi.run(['--wtf', self.wtf, '--db', self.db] + list(extra), out=self.lines.append)
        self.text = '\n'.join(self.lines)
        return code

    def q(self, sql, *args):
        import duckdb
        con = duckdb.connect(self.db, read_only=True)
        try:
            return con.execute(sql, list(args)).fetchall()
        finally:
            con.close()

    def snapshot(self):
        """Everything in the data tables, to prove that nothing changed."""
        out = {}
        for t in ('fight', 'fight_enemy', 'fight_spell', 'fight_day', 'craft', 'gear', 'gear_item', 'gold_day',
                  'watch_price', 'recipe', 'recipe_reagent', 'creature', 'store', 'price'):
            out[t] = self.q('SELECT * FROM %s ORDER BY ALL' % t)
        return out

    def fixture(self, name):
        with open(os.path.join(FIX, name), 'rb') as fh:
            return fh.read()


class ParserTests(Base):
    def test_parse_example_fixture(self):
        d = sbi.parse_lua(self.fixture('example-ShockblessedHistory.lua'))
        h = d['ShockblessedHistory']
        self.assertEqual(h[b'v'], 1)
        self.assertEqual(h[b'store'], b'k3f9-1797912263')
        self.assertEqual(len(h[b'f']), 6)
        self.assertTrue(h[b'f'][5].startswith(b'5|1|1797987702|l|112.4'))
        self.assertEqual(h[b'r'][17187], b'12360|1|12359:1,12363:1|Transmute: Arcanite')
        self.assertEqual(h[b'st'][b'dday'], 20808)

    def test_parse_other_fixtures(self):
        fg = sbi.parse_lua(self.fixture('ForeverGuide.lua'))
        self.assertEqual(fg['ForeverGuideDB'][b'ah'][b'?-Alliance'][b'items'][12360][b'm'], 320000)
        d = sbi.parse_lua(self.fixture('cyrillic-binary.lua'))
        self.assertEqual(d['ShockblessedCharDB'][b'n'], {1: 1, 2: 2.5, 3: -3, 4: 16, 5: 1000.0, 6: True, 7: False, 9: b'x'})

    def test_values_and_comments(self):
        d = sbi.parse_lua(b'-- top\nA = { 1, [5] = "five"; name = \'q\', --[[ block\n ]] { {} }, [true] = -0.5, [2.0] = "two" }\n'
                          b'B = "x" C = nil D = -12 E = 1e+15 F = inf G = -nan(ind)\n')
        self.assertEqual(d['A'][1], 1)
        self.assertEqual(d['A'][5], b'five')
        self.assertEqual(d['A'][b'name'], b'q')
        self.assertEqual(d['A'][2], b'two')       # [2.0] is the same key as 2 and comes later
        self.assertEqual(d['A'][sbi.KEY_TRUE], -0.5)
        self.assertEqual(d['B'], b'x')
        self.assertIsNone(d['C'])
        self.assertEqual(d['D'], -12)
        self.assertEqual(d['F'], float('inf'))
        self.assertNotEqual(d['G'], d['G'])

    def test_refuses_embedded_code(self):
        with self.assertRaises(sbi.LuaDataError) as cm:
            sbi.parse_lua(self.fixture('embedded-code.lua'))
        self.assertEqual(cm.exception.pos, self.fixture('embedded-code.lua').index(b'os.execute'))
        bad = [b'X = os.execute("calc")', b'X = {["a"] = os.execute("calc")}', b'X = { f() }', b'X = 1 + 1',
               b'X = {1} .. "a"', b'X = function() end', b'os.exit()', b'X = { a = b }', b'X = "a" .. "b"',
               b'local X = 1', b'X = { [f()] = 1 }', b'X = require("x")', b'X = [[long]]', b'X = { [[long]] }',
               b'X = #t', b'X = not true', b'X.y = 1', b'X = (1)', b'return 1', b'X = "open', b'X = {1, 2',
               b'X = 12abc', b'X = { [nil] = 1 }', b'X = "bad \\q escape"', b'X = "\\999"', b'X == 1',
               b'X = {} Y = load("x")()', b'X = 1 -- ok\n--[[ never closed']
        for src in bad:
            with self.assertRaises(sbi.LuaDataError, msg=src):
                sbi.parse_lua(src)

    def test_limits(self):
        ok = b'X = ' + b'{' * 200 + b'}' * 200
        sbi.parse_lua(ok)
        with self.assertRaises(sbi.LuaDataError):
            sbi.parse_lua(b'X = ' + b'{' * 201 + b'}' * 201)
        with self.assertRaises(sbi.LuaDataError):
            sbi.parse_lua(b'X = ' + b'{' * 50000)
        old = sbi.MAX_STR
        sbi.MAX_STR = 10
        try:
            with self.assertRaises(sbi.LuaDataError):
                sbi.parse_lua(b'X = "12345678901"')
        finally:
            sbi.MAX_STR = old

    def test_cyrillic_and_binary_strings(self):
        d = sbi.parse_lua(self.fixture('cyrillic-binary.lua'))
        c = d['ShockblessedCharDB']
        self.assertEqual(c[b'note'].decode('utf-8'), 'Страж Чёрной горы')
        self.assertEqual(c[b'blob'], bytes([0xB9, 0x27, 0x10, 0xFF, 0xFE, 0x80, 0, 200]) + b'"q"\\\n')

    def test_cbor(self):
        blob = bytes.fromhex('a2' '4161' 'a1' '4432353436' '03' '4168' 'a1' '4432353436' '190d70')
        self.assertEqual(sbi.cbor_load(blob), {'a': {'2546': 3}, 'h': {'2546': 3440}})
        for bad in (b'', b'\xa2\x41', b'\x5a\xff\xff\xff\xff', b'\x81' * 100):
            with self.assertRaises(ValueError):
                sbi.cbor_load(bad)


class ImportTests(Base):
    def test_import_example(self):
        self.put(self.fixture('example-ShockblessedHistory.lua'))
        self.assertEqual(self.run_tool('--report'), 0)
        self.assertIn('imported', self.text)
        self.assertEqual(self.q('SELECT count(*) FROM fight')[0][0], 6)
        self.assertEqual(self.q('SELECT name, realm, class FROM store'), [('Kaladin', 'Shockblessed', 'PALADIN')])
        # backfilled row: no time; leading space in the enemy list is fine
        self.assertEqual(self.q('SELECT ts, end_src, my_dmg FROM fight WHERE seq = 2'), [(None, 'b', 15233)])
        self.assertEqual(self.q('SELECT count(*) FROM fight_enemy WHERE seq = 3')[0][0], 3)
        self.assertEqual(self.q('SELECT seen, my_dmg FROM fight_enemy WHERE seq = 2 AND creature_id = 10430'), [(None, None)])
        self.assertEqual(self.q('SELECT dmg, overkill FROM fight_spell WHERE seq = 3 AND spell_id = 0'), [(198, None)])
        self.assertEqual(self.q('SELECT count(*) FROM gear_item')[0][0], 13)
        self.assertEqual(self.q('SELECT item, qty FROM recipe_reagent ORDER BY item'), [(12359, 1), (12363, 1)])
        self.assertEqual(self.q('SELECT count(*) FROM watch_price')[0][0], 3)
        self.assertEqual(self.q('SELECT close_cp FROM gold_day ORDER BY day'), [(4391120,), (4402230,)])
        self.assertEqual(self.q('SELECT count(*) FROM reject')[0][0], 0)
        # damage per second is my_dmg / combat_s
        self.assertEqual(self.q('SELECT dps, enemy_name, target_key FROM v_fights WHERE seq = 5'),
                         [(round(44504 / 112.4, 1), 'General Drakkisath', 'c10363')])
        self.assertEqual(self.q("SELECT profit_then_cp FROM v_craft_profit WHERE seq = 1"), [(70000,)])
        for v in ('v_fights', 'v_dps_by_enemy', 'v_dps_by_day', 'v_gold_by_day', 'v_gear_by_day', 'v_craft_profit'):
            self.q('SELECT * FROM %s' % v)
        self.assertIn('Kaladin-Shockblessed', self.text)
        self.assertIn('Gold held', self.text)

    def test_import_twice_changes_nothing(self):
        self.put(self.fixture('example-ShockblessedHistory.lua'))
        self.run_tool()
        before = self.snapshot()
        self.assertEqual(self.run_tool(), 0)
        self.assertIn('no change since the last import', self.text)
        self.assertEqual(self.snapshot(), before)
        self.assertEqual(self.run_tool('--force'), 0)        # read it again in full: still nothing changes
        self.assertRegex(self.text, r'fights\s+0 new\s+0 changed\s+6 unchanged')
        self.assertEqual(self.snapshot(), before)

    def test_higher_rev_replaces_row_and_its_lists(self):
        self.put(history(f=[fight(1), fight(2, enemies='9097,2,30100,9800;9098,1,500,100')]), mtime=T0 + 1000)
        self.run_tool()
        self.put(history(f=[fight(1), fight(2, rev=2, dmg=31000, enemies='9097,3,50100,19800;9583,1,700,300')]),
                 mtime=T0 + 2000)
        self.run_tool()
        self.assertRegex(self.text, r'fights\s+0 new\s+1 changed\s+1 unchanged')
        self.assertEqual(self.q('SELECT rev, my_dmg FROM fight WHERE seq = 2'), [(2, 31000)])
        self.assertEqual(self.q('SELECT creature_id, seen FROM fight_enemy WHERE seq = 2 ORDER BY 1'), [(9097, 3), (9583, 1)])

    def test_older_file_after_newer(self):
        newer = history(f=[fight(1), fight(2, rev=3, dmg=33333)], m=['20808|100|900|100|900|60'])
        older = history(f=[fight(1), fight(2, rev=1, dmg=11111), fight(3)], m=['20808|100|500|100|500|30', '20807|1|2|1|2|5'])
        self.put(newer, mtime=T0 + 5000)
        self.run_tool()
        self.put(older, mtime=T0 + 1000)
        self.assertEqual(self.run_tool(), 0)
        self.assertEqual(self.q('SELECT rev, my_dmg FROM fight WHERE seq = 2'), [(3, 33333)])   # newer kept
        self.assertEqual(self.q('SELECT count(*) FROM fight')[0][0], 3)                          # row 3 was still new
        self.assertEqual(self.q('SELECT day, close_cp FROM gold_day ORDER BY day'), [(20807, 2), (20808, 900)])
        self.assertRegex(self.text, r'fights\s+1 new\s+0 changed\s+2 unchanged')

    def test_later_file_wins_for_day_rows(self):
        self.put(history(m=['20808|100|500|100|500|30'], n={9097: 'Old name|7|elite'}), mtime=T0 + 1000)
        self.run_tool()
        self.put(history(m=['20808|100|900|100|900|60'], n={9097: 'New name|7|elite'}), mtime=T0 + 2000)
        self.run_tool()
        self.assertEqual(self.q('SELECT close_cp, played_s FROM gold_day'), [(900, 60)])
        self.assertEqual(self.q('SELECT name FROM creature'), [('New name',)])

    def test_pruned_file_deletes_nothing(self):
        self.put(history(f=[fight(i) for i in range(1, 11)], c=['1|%d|17187|1|1|10|30|30|f||12360' % T0]), mtime=T0 + 1000)
        self.run_tool()
        # the addon pruned rows 1..6 and added 11, 12
        self.put(history(f=[fight(i) for i in range(7, 13)]), mtime=T0 + 2000)
        self.assertEqual(self.run_tool(), 0)
        self.assertEqual(self.q('SELECT count(*), min(seq), max(seq) FROM fight'), [(12, 1, 12)])
        self.assertEqual(self.q('SELECT count(*) FROM fight_enemy')[0][0], 12)
        self.assertEqual(self.q('SELECT count(*) FROM craft')[0][0], 1)
        self.assertNotIn('GAP', self.text)
        # rows 13..19 were pruned before they were ever imported: say so
        self.put(history(f=[fight(i) for i in range(20, 23)]), mtime=T0 + 3000)
        self.run_tool()
        self.assertIn('GAP in fights', self.text)
        self.assertIn('7 record(s)', self.text)
        self.assertEqual(self.q('SELECT count(*) FROM fight')[0][0], 15)

    def test_wiped_store_gets_new_id(self):
        self.put(history(store='aaaa-1', f=[fight(1), fight(2)]), mtime=T0 + 1000)
        self.run_tool()
        self.put(history(store='bbbb-2', f=[fight(1, dmg=777)]), mtime=T0 + 2000)   # seq starts again at 1
        self.assertEqual(self.run_tool(), 0)
        self.assertEqual(self.q('SELECT store_id, count(*) FROM fight GROUP BY 1 ORDER BY 1'), [('aaaa-1', 2), ('bbbb-2', 1)])
        self.assertEqual(self.q("SELECT my_dmg FROM fight WHERE store_id = 'aaaa-1' AND seq = 1"), [(20000,)])
        self.assertNotIn('GAP', self.text)

    def test_truncated_file(self):
        good = self.fixture('example-ShockblessedHistory.lua')
        self.put(history(f=[fight(1)]), mtime=T0)
        self.run_tool()
        before = self.snapshot()
        for cut in (len(good) // 2, len(good) - 3, good.index(b'["f"]') + 40):
            self.put(good[:cut])
            self.assertEqual(self.run_tool(), 1)
            self.assertIn('NOT imported', self.text)
            self.assertEqual(self.snapshot(), before)
        self.assertEqual(self.q("SELECT count(*) FROM import_file")[0][0], 1)
        self.put(good)                       # the whole file later imports fine
        self.assertEqual(self.run_tool(), 0)

    def test_cyrillic_and_binary_names(self):
        self.put(self.fixture('cyrillic-binary.lua'))
        self.assertEqual(self.run_tool('--report'), 0)
        self.assertEqual(self.q('SELECT name FROM store'), [('Каладин',)])
        self.assertEqual(self.q('SELECT name FROM creature WHERE creature_id = 9097'), [('Страж Чёрной горы',)])
        self.assertEqual(self.q('SELECT name FROM creature WHERE creature_id = 9098'), [('Bad \\xff\\xfe bytes',)])

    def test_empty_damage_stays_null(self):
        self.put(history(f=[fight(1, dmg='', flags='n', group_dmg=''), fight(2, dmg=0, my_taken=0),
                            fight(3, combat='', meter_s='')]))
        self.run_tool()
        self.assertEqual(self.q('SELECT seq, my_dmg, group_dmg, my_taken FROM fight ORDER BY seq'),
                         [(1, None, None, 100), (2, 0, 60000, 0), (3, 20000, 60000, 100)])
        self.assertEqual(self.q('SELECT seq, dps FROM v_fights ORDER BY seq'), [(1, None), (2, 0.0), (3, None)])
        self.assertEqual(self.q('SELECT mana_used FROM fight WHERE seq = 2'), [(None,)])

    def test_unknown_extra_column_and_order_from_cols(self):
        # a future build: one unknown column in the middle, one at the end, and two known ones swapped
        names = COLS['f'].split('|')
        i, j = names.index('my_dmg'), names.index('group_dmg')
        names[i], names[j] = names[j], names[i]
        names.insert(4, 'mood')
        names.append('weather')
        vals = dict(zip(COLS['f'].split('|'), fight(1, dmg=111, group_dmg=999).split('|')), mood='calm', weather='rain')
        row = '|'.join(vals[n] for n in names)
        row2 = dict(vals, seq='2', mood='', weather='')
        self.put(history(cols={'f': '|'.join(names)}, f=[row, '|'.join(row2[n] for n in names)]))
        self.assertEqual(self.run_tool(), 0)
        self.assertEqual(self.q('SELECT my_dmg, group_dmg FROM fight WHERE seq = 1'), [(111, 999)])
        import json
        self.assertEqual(json.loads(self.q('SELECT extra FROM fight WHERE seq = 1')[0][0]), {'mood': 'calm', 'weather': 'rain'})
        self.assertEqual(self.q('SELECT extra FROM fight WHERE seq = 2'), [(None,)])
        self.assertEqual(self.q('SELECT count(*) FROM reject')[0][0], 0)

    def test_short_rows_and_missing_optional_columns(self):
        short = 'seq|rev|at|end_src|combat_s|meter_s|pulls|epoch|sid|my_dmg'
        self.put(history(cols={'f': short, 'p': 'day|last|low|high'},
                         f=['1|1|%d|l|30.5|30|1|1|1|9150' % T0, '2|1|%d' % (T0 + 60)],
                         p={12360: ['20808|300000|295000|300000']}))
        self.assertEqual(self.run_tool(), 0)
        self.assertEqual(self.q('SELECT seq, my_dmg, place, sname FROM fight ORDER BY seq'),
                         [(1, 9150, None, None), (2, None, None, None)])
        self.assertEqual(self.q('SELECT dps FROM v_fights WHERE seq = 1'), [(300.0,)])
        self.assertEqual(self.q('SELECT item, day, span, last_cp FROM watch_price'), [(12360, 20808, 1, 300000)])

    def test_bad_rows_rejected_or_rolled_back(self):
        rows = [fight(i) for i in range(1, 301)]
        rows[150] = fight(151, dmg='lots')
        self.put(history(f=rows), mtime=T0)
        self.assertEqual(self.run_tool(), 0)
        self.assertEqual(self.q('SELECT count(*) FROM fight')[0][0], 299)
        rj = self.q('SELECT kind, idx, reason FROM reject')
        self.assertEqual(len(rj), 1)
        self.assertEqual(rj[0][:2], ('f', '151'))
        self.assertIn('my_dmg', rj[0][2])
        # more than 1% bad: nothing from that file goes in
        self.put(history(store='cccc-3', f=[fight(1), fight(2, at='yesterday'), fight(3), 'x|y', fight(5)]), char='Other')
        self.assertEqual(self.run_tool(), 1)
        self.assertIn('NOT imported', self.text)
        self.assertEqual(self.q("SELECT count(*) FROM fight WHERE store_id = 'cccc-3'")[0][0], 0)
        self.assertEqual(self.q("SELECT count(*) FROM store WHERE store_id = 'cccc-3'")[0][0], 0)
        self.assertEqual(self.q("SELECT count(*) FROM reject WHERE store_id = 'cccc-3'")[0][0], 2)

    def test_newer_format_is_refused(self):
        self.put(history(v=2, f=[fight(1)]))
        self.assertEqual(self.run_tool(), 1)
        self.assertIn('newer format', self.text)
        self.assertEqual(self.q('SELECT count(*) FROM fight')[0][0], 0)

    def test_embedded_code_file_is_refused(self):
        self.put(self.fixture('embedded-code.lua'))
        self.assertEqual(self.run_tool(), 1)
        self.assertIn('NOT imported', self.text)
        self.assertEqual(self.q('SELECT count(*) FROM store')[0][0], 0)

    def test_query_option_reads_only(self):
        self.put(self.fixture('example-ShockblessedHistory.lua'))
        self.run_tool()
        self.assertEqual(self.run_tool('--query', 'SELECT seq, my_dmg FROM fight WHERE seq = 5'), 0)
        self.assertEqual(self.lines[2].split(), ['5', '44504'])
        with self.assertRaises(sbi.Problem):
            self.run_tool('--query', 'DELETE FROM fight')
        self.assertEqual(self.q('SELECT count(*) FROM fight')[0][0], 6)

    def test_no_history_yet(self):
        self.put(b'ShockblessedCharDB = {\n["fights"] = {\n["list"] = {\n},\n},\n}\n')
        self.assertEqual(self.run_tool('--report'), 0)
        self.assertIn('No ShockblessedHistory found yet', self.text)

    def test_usual_median(self):
        # 10 similar fights at 400..490 a second, then one far above and one inside the normal range
        rows = [fight(i, dmg=(400 + 10 * (i - 1)) * 40) for i in range(1, 11)]
        rows.append(fight(11, dmg=700 * 40))
        rows.append(fight(12, dmg=460 * 40))
        rows.append(fight(13, dmg=5000 * 40, flags='t'))      # flagged: shown, but never part of "usual"
        rows.append(fight(14, dmg=450 * 40))
        self.put(history(f=rows, n={9097: 'Scarshield Legionnaire|7|elite'}))
        self.run_tool('--report')
        got = {r[0]: r[1:] for r in self.q('SELECT seq, dps, usual_dps, usual_n, verdict, usual_label FROM v_fights')}
        self.assertEqual(got[1][3], '0 of 5 similar fights needed')
        self.assertEqual(got[6][1:4], (420.0, 5, 'early'))
        self.assertEqual(got[11], (700.0, 445.0, 10, 'above usual', 'usual for this enemy'))
        self.assertEqual(got[12][3], 'normal range')
        self.assertEqual(got[14][2], 12)                      # 13 is left out
        self.assertEqual(self.q('SELECT fights, enemy_name FROM v_dps_by_enemy'), [(13, 'Scarshield Legionnaire')])
        self.assertIn('Most fought enemies', self.text)

    def test_file_changing_while_read(self):
        p = self.put(history(f=[fight(1)]))
        real, calls = os.stat, []

        class Fake:
            def __init__(self, st, bump):
                self.st_size, self.st_mtime, self.st_mtime_ns = st.st_size, st.st_mtime, st.st_mtime_ns + bump

        def fake_stat(path, *a, **k):
            st = real(path, *a, **k)
            if path == p:
                calls.append(1)
                if len(calls) == 2:                  # the game saved between our two looks
                    return Fake(st, 1)
            return st
        sbi.os.stat = fake_stat
        try:
            data, _, size = sbi.stable_read(p, wait=0)
        finally:
            sbi.os.stat = real
        self.assertEqual(len(calls), 4)              # looked, read, saw a change, did it all again
        self.assertEqual(len(data), size)

    def test_wtf_is_never_written(self):
        self.put(self.fixture('example-ShockblessedHistory.lua'))
        self.put_account('ForeverGuide.lua', self.fixture('ForeverGuide.lua'))

        def state():
            out = {}
            for root, _, files in os.walk(self.wtf):
                for f in files:
                    p = os.path.join(root, f)
                    with open(p, 'rb') as fh:
                        out[p] = (hashlib.sha256(fh.read()).hexdigest(), os.stat(p).st_mtime_ns)
            return out
        before = state()
        self.run_tool('--market', '--report')
        self.assertEqual(state(), before)


def cbor(v):
    """Tiny CBOR writer for the test (maps, byte strings, whole numbers)."""
    def head(mt, n):
        if n < 24:
            return bytes([mt << 5 | n])
        if n < 256:
            return bytes([mt << 5 | 24, n])
        if n < 65536:
            return bytes([mt << 5 | 25]) + n.to_bytes(2, 'big')
        return bytes([mt << 5 | 26]) + n.to_bytes(4, 'big')
    if isinstance(v, dict):
        return head(5, len(v)) + b''.join(cbor(k) + cbor(x) for k, x in v.items())
    if isinstance(v, str):
        return head(2, len(v.encode())) + v.encode()
    return head(0, v)


def auctionator_file(version=8):
    chunk = cbor({
        '12360': {'a': {'2546': 14, '2545': 9}, 'l': {'2546': 290000}, 'h': {'2546': 300000, '2545': 310000}, 'm': 290000},
        'gr:9841:11': {'a': {'2546': 3}, 'l': {}, 'h': {'2546': 3440}, 'm': 3440},
        'p:39': {'a': {}, 'l': {}, 'h': {'2546': 5}, 'm': 5},
    })
    esc = b''.join(b'\\%d' % c if c in (34, 92, 10, 13, 0) else bytes([c]) for c in chunk)
    return (b'AUCTIONATOR_CONFIG = {\n["debug"] = false,\n}\nAUCTIONATOR_PRICE_DATABASE = {\n["__dbversion"] = %d,\n'
            b'["PvE Alliance"] = {\n"' % version + esc + b'", -- [1]\n["serialized"] = true,\n},\n}\n')


class MarketTests(Base):
    def test_market_sources(self):
        self.put_account('ForeverGuide.lua', self.fixture('ForeverGuide.lua'))
        self.put_account('Auctionator.lua', auctionator_file())
        self.put(self.fixture('example-ShockblessedHistory.lua'))
        self.assertEqual(self.run_tool('--market', '--report'), 0)
        self.assertEqual(self.q("SELECT item, low_cp, qty, avg_cp FROM price WHERE source = 'forever_guide' ORDER BY item"),
                         [(12359, 140000, 211, 150000), (12360, 320000, 9, 301000), (12363, 90000, 40, None)])
        self.assertEqual(self.q("SELECT item, variant, low_cp, high_cp, qty FROM price WHERE source = 'auctionator' ORDER BY ts, item"),
                         [(12360, '', 310000, 310000, 9), (9841, 'gr:9841:11', 3440, 3440, 3), (12360, '', 290000, 300000, 14)])
        day = self.q("SELECT CAST(ts AS DATE) FROM price WHERE source = 'auctionator' AND item = 9841")[0][0]
        self.assertEqual(str(day), '2026-12-21')
        # craft 1 made 1 Arcanite Bar: then 285000 - 215000. Today: the newest price of each item wins,
        # whichever source saw it last: bar 310000 and crystal 150000 (addon watch list), essence 90000
        # (Forever Guide). 310000 * 0.95 - (150000 + 90000)
        self.assertEqual(self.q('SELECT profit_then_cp, cost_now_cp, sale_net_now_cp, profit_now_cp FROM v_craft_profit WHERE seq = 1'),
                         [(70000, 240000, 294500, 54500)])
        self.assertIn('Auction prices kept', self.text)
        before = self.snapshot()
        self.assertEqual(self.run_tool('--market'), 0)
        self.assertEqual(self.text.count('no change since the last import'), 3)
        self.assertEqual(self.snapshot(), before)

    def test_unknown_market_format_is_skipped_with_a_warning(self):
        self.put_account('ForeverGuide.lua', self.fixture('ForeverGuide.lua').replace(b'["schema"] = 1', b'["schema"] = 2'))
        self.put_account('Auctionator.lua', auctionator_file(version=9))
        self.assertEqual(self.run_tool('--market'), 0)
        self.assertEqual(self.text.count('WARNING'), 2)
        self.assertEqual(self.q('SELECT count(*) FROM price')[0][0], 0)

    def test_damaged_market_file_is_skipped(self):
        self.put_account('ForeverGuide.lua', self.fixture('ForeverGuide.lua')[:200])
        self.put_account('Auctionator.lua', auctionator_file().replace(b'\xa3', b'\xbf', 1)[:-60] + b'",\n},\n}\n')
        self.assertEqual(self.run_tool('--market'), 0)
        self.assertEqual(self.text.count('WARNING'), 2)


if __name__ == '__main__':
    unittest.main()
