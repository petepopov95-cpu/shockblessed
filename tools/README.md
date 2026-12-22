# Shockblessed history tool

## What it is

The Shockblessed addon remembers your fights, gold, gear and crafts, but only a
limited amount: about the newest 2,000 fights, then the oldest are dropped so the
game stays fast.

This tool copies that history out of the game's saved files into one database
file, `shockblessed.duckdb`, which keeps everything for good. You can then ask it
questions such as "how much damage per second did I do each day this month?".

It only **reads** the game folder. It never changes or deletes anything in it, and
it does not use the internet.

## How to run it

1. Log out of the character, or type `/reload` in the game. (See "Limits" below.)
2. Double-click **`run-import.bat`** in this folder.
3. A window shows what was copied and a short summary. Press a key to close it.

Run it about once a week. If you fight a lot, run it more often: fights that the
addon dropped before you ran the tool are gone, and the tool will warn you with
the word `GAP` when that has happened.

Running it twice does no harm. A file that has not changed is skipped.

By hand, from this folder:

```
python shockblessed_import.py --market --report
```

| Option | What it does |
|---|---|
| `--market` | also keep the auction prices that Forever Guide and Auctionator saved |
| `--report` | print the summary at the end |
| `--report-only` | print the summary and copy nothing |
| `--query "..."` | answer one question from the database and copy nothing |
| `--force` | read every file again, even if it did not change |
| `--wtf "folder"` | use another WTF folder |
| `--db "file"` | use another database file |

## How to open the database

**Easiest:** open a command window in this folder (type `cmd` in the folder's
address bar and press Enter) and put your question between the quotes:

```
python shockblessed_import.py --query "SELECT * FROM v_dps_by_day ORDER BY day DESC LIMIT 14"
```

This only reads the database. It prints up to 1,000 lines.

**With Python directly:**

```
python -c "import duckdb; duckdb.connect('shockblessed.duckdb', read_only=True).sql('SELECT * FROM v_dps_by_day ORDER BY day DESC LIMIT 14').show(max_rows=200, max_width=220)"
```

**With the DuckDB program** (a single small file from duckdb.org, if you want it):

```
duckdb -readonly shockblessed.duckdb
```

then type a question and end it with `;`. Type `.quit` to leave.

Close the database before you run the import again. Two programs cannot have it
open for writing at the same time.

## Ready-made tables to ask

| Name | What each line is |
|---|---|
| `v_fights` | one fight: enemy, length, damage, damage per second (`dps`), the usual for similar earlier fights (`usual_dps`), and a plain verdict |
| `v_dps_by_enemy` | one enemy or boss: how many fights, usual and best damage per second |
| `v_dps_by_day` | one day: fights, usual (median), best |
| `v_gold_by_day` | one day: gold held at the start and end, change since the day before |
| `v_gear_by_day` | one day: item level, best-in-slot count, spell power |
| `v_craft_profit` | one craft batch: estimated profit when made, and at the newest known prices |
| `v_price_latest` | one item: newest known auction price |

The raw tables behind them are `fight`, `fight_enemy`, `fight_spell`, `fight_day`,
`craft`, `recipe`, `recipe_reagent`, `gear`, `gear_item`, `gold_day`, `watch_price`,
`creature`, `price`, `store` (one line per character file), `import_file` (what was
read and when) and `reject` (lines that could not be understood, with the reason).

Money columns ending in `_cp` are copper (10,000 copper = 1 gold). Columns ending
in `_gold` are gold. An empty value means "not known". A 0 means it was measured
and it was zero.

## Five example questions

1. Damage per second by day, last two weeks:

```sql
SELECT day, fights, dps_p50 AS usual, dps_max AS best
FROM v_dps_by_day ORDER BY day DESC LIMIT 14;
```

2. My last 20 fights against what is usual for me:

```sql
SELECT ts, enemy_name, combat_s, dps, usual_dps, vs_usual_pct, verdict
FROM v_fights WHERE dps IS NOT NULL ORDER BY ts DESC LIMIT 20;
```

3. Which enemies I do the most damage per second on (at least 5 fights):

```sql
SELECT enemy_name, fights, dps_p50 AS usual, dps_max AS best
FROM v_dps_by_enemy WHERE fights >= 5 ORDER BY dps_p50 DESC LIMIT 15;
```

4. Gold held, week by week:

```sql
SELECT date_trunc('week', day) AS week, min(min_gold) AS lowest,
       max(max_gold) AS highest, arg_max(close_gold, day) AS at_week_end
FROM v_gold_by_day GROUP BY 1 ORDER BY 1;
```

5. Craft profit per recipe, when made and at today's prices:

```sql
SELECT recipe_name, sum(qty) AS made,
       sum(profit_then_gold) AS profit_then, sum(profit_now_gold) AS profit_today
FROM v_craft_profit GROUP BY 1 ORDER BY 2 DESC;
```

One more, for gear: `SELECT day, ilvl_eq, bis, rated, sp FROM v_gear_by_day ORDER BY day;`

## How "usual" is worked out

For each fight the tool looks at your earlier fights of the last 60 days (newest
40 at most) that were 15 seconds or longer, were measured properly, and had about
the same spell power. It first tries fights against the same enemy, then fights
like it (same kind of place, group size, number of enemy kinds, length), then
simply fights in the same kind of place of similar length. It takes the median,
the middle value, because one lucky fight should not move it.

- Fewer than 5 such fights: no comparison yet.
- 5 to 7: the usual is shown, marked `early`, with no verdict.
- 8 or more: `above usual` or `below usual` only when the gap is more than 10% and
  more than your normal spread. Otherwise `normal range`.

More enemies, a longer fight or a better group can raise damage without better
play. The number compares like with like as far as it can, no further.

## Limits, in plain words

- **The game writes its saved files only when you log out or type `/reload`.**
  Until then the tool sees the old file. If the game crashes, that session's
  history may be lost; the tool cannot get it back.
- The tool can only keep what the addon wrote. If you wait too long between runs,
  the oldest fights are already gone (the `GAP` warning).
- Craft profit is an **estimate**: auction price times 0.95 minus material cost.
  It is not a real sale. Deposits, unsold auctions and undercutting are not in it.
  "At today's prices" is empty when a material has no known auction price (for
  example things only vendors sell).
- Auction prices are only as fresh as the last scan you did in the game with
  Forever Guide or Auctionator. Forever Guide saves one current price per item, so
  a price history builds up only as you keep running this tool. If one of those
  addons changes how it saves, the tool says so and skips it; your own history is
  still copied.
- "Gold held" includes spending, mail and trades. It is not income.
- Days in `v_gold_by_day` and the addon's own day summaries are UTC days. Days in
  `v_dps_by_day` and `v_gear_by_day` are this PC's local days.
- If a saved file is damaged, cut short, or holds anything that is not plain data,
  nothing is copied from it and the tool says why. If more than 1 line in 100 of a
  file makes no sense, the whole file is left out, so a broken file cannot spoil
  the database.
- A character whose history was wiped starts again under a new store id. Both the
  old and the new history are kept, side by side.

## Back-up

Everything is in the one file `shockblessed.duckdb`. Copy it somewhere safe now
and then. If it is deleted, run the import with `--force`: you get back whatever
the game still holds, but not the older history.

## For the curious

- `shockblessed_import.py` is the whole tool. It needs Python 3 and the `duckdb`
  package (`python -m pip install duckdb`).
- The saved files are read as data by a small reader inside the script. Nothing in
  them is ever run.
- Tests: `python -m unittest discover -s tests -v` from this folder.
