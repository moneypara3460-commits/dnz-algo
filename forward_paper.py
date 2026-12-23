"""Persistent forward paper observation; simulated OHLC fills, never real orders."""
import argparse
from contextlib import closing
from dataclasses import asdict
import json
from pathlib import Path
import sqlite3
import time

from paper_engine import Candle, Config, replay, validate

INTERVALS = {"5m": 300_000, "15m": 900_000, "1h": 3_600_000}
SYMBOLS = ("BTCUSDT", "ETHUSDT", "SOLUSDT", "BNBUSDT")
PUBLIC_URL = "https://data-api.binance.vision/api/v3/klines"
DEFAULT_DB = Path.home() / ".dnz-paper" / "forward.sqlite3"
VERSION = 1

def connect(path):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(path, timeout=15)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("CREATE TABLE IF NOT EXISTS meta (id INTEGER PRIMARY KEY CHECK(id=1), settings TEXT NOT NULL)")
    db.execute("CREATE TABLE IF NOT EXISTS candles (t INTEGER PRIMARY KEY, o REAL, h REAL, l REAL, c REAL, v REAL, observed_ms INTEGER NOT NULL)")
    db.commit()
    return db

def history(db):
    return [Candle(*r) for r in db.execute("SELECT t,o,h,l,c,v FROM candles ORDER BY t")]

def settings(symbol, interval, cfg):
    if symbol not in SYMBOLS or interval not in INTERVALS:
        raise ValueError("Unsupported market or interval")
    return json.dumps({"version": VERSION, "symbol": symbol, "interval": interval,
                       "config": asdict(cfg)}, sort_keys=True)

def ingest(db, candles, symbol, interval, cfg=Config(), now_ms=None):
    """First sync seeds exactly 21 closed bars without trades.
    Later syncs append contiguous closed bars, reject changes to stored bars,
    and replay only forward from the initial seed. Catch-up is retrospective.
    """
    now_ms = int(time.time()*1000) if now_ms is None else now_ms
    expected = settings(symbol, interval, cfg)
    step = INTERVALS[interval]
    incoming = list(candles)
    validate(incoming)
    if any(c.time % step or c.time+step > now_ms for c in incoming):
        raise ValueError("Unclosed or misaligned candle")
    if any(b.time-a.time != step for a,b in zip(incoming,incoming[1:])):
        raise ValueError("Gap in incoming candles")
    db.execute("BEGIN IMMEDIATE")
    try:
        row = db.execute("SELECT settings FROM meta WHERE id=1").fetchone()
        old = history(db)
        if row is None:
            if old or len(incoming)<21:
                raise ValueError("Need 21 closed warm-up candles")
            incoming = incoming[-21:]
            if now_ms-(incoming[-1].time+step) >= step:
                raise ValueError("Initial data is stale")
            db.execute("INSERT INTO meta VALUES(1,?)", (expected,))
        elif row[0] != expected:
            raise ValueError("Session configuration changed; use a new database")
        elif not old:
            raise ValueError("Session data missing")
        if old:
            known = {c.time:c for c in old}
            for c in incoming:
                if c.time in known and known[c.time] != c:
                    raise ValueError("Stored candle revision detected")
            incoming = [c for c in incoming if c.time>old[-1].time]
            if incoming and incoming[0].time != old[-1].time+step:
                raise ValueError("Missing candles; recover history before continuing")
        for c in incoming:
            db.execute("INSERT INTO candles VALUES(?,?,?,?,?,?,?)",
                       (*asdict(c).values(), now_ms))
        db.commit()
    except BaseException:
        db.rollback()
        raise
    return len(incoming)

def report(db):
    row = db.execute("SELECT settings FROM meta WHERE id=1").fetchone()
    if row is None:
        raise ValueError("Session has not been initialized")
    meta = json.loads(row[0])
    if meta["version"] != VERSION:
        raise ValueError("Unsupported session version")
    candles = history(db)
    if len(candles)<21:
        raise ValueError("Incomplete session")
    r = replay(candles, Config(**meta["config"]))
    r["curve"] = r["curve"][21:]
    r.update(market=meta["symbol"], interval=meta["interval"],
             last_closed_open_ms=candles[-1].time,
             seed_last_open_ms=candles[20].time,
             observed_bars=len(candles)-21,
             mode="forward OHLC simulation; delayed fills, not executable quotes")
    return r

def fetch_closed(symbol, interval, start=None, now_ms=None):
    import requests
    now_ms = int(time.time()*1000) if now_ms is None else now_ms
    settings(symbol, interval, Config())
    step = INTERVALS[interval]
    params = {"symbol":symbol,"interval":interval,"limit":1000 if start is not None else 22}
    if start is not None:
        params["startTime"] = start
    response = requests.get(PUBLIC_URL, params=params, timeout=15)
    response.raise_for_status()
    rows = response.json()
    if not isinstance(rows,list):
        raise ValueError("Invalid market response")
    return [Candle(int(x[0]),*map(float,x[1:6])) for x in rows
            if int(x[6])<now_ms and int(x[0])+step<=now_ms]

def sync(db, symbol, interval, cfg=Config()):
    expected = settings(symbol,interval,cfg)
    meta = db.execute("SELECT settings FROM meta WHERE id=1").fetchone()
    if meta and meta[0]!=expected:
        raise ValueError("Session configuration changed")
    last = db.execute("SELECT MAX(t) FROM candles").fetchone()[0]
    step = INTERVALS[interval]
    now = int(time.time()*1000)
    # Include the last candle to detect provider revisions; each poll can recover 999 new bars.
    batch = fetch_closed(symbol,interval,last,now)
    return ingest(db,batch,symbol,interval,cfg,now)

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--db",type=Path,default=DEFAULT_DB)
    p.add_argument("--symbol",choices=SYMBOLS,default="BTCUSDT")
    p.add_argument("--interval",choices=INTERVALS,default="5m")
    p.add_argument("--poll",type=int,default=30)
    p.add_argument("--once",action="store_true")
    p.add_argument("--status",action="store_true")
    args = p.parse_args()
    if args.poll<15:
        p.error("poll must be >=15 seconds")
    with closing(connect(args.db)) as db:
        if args.status:
            print(json.dumps(report(db),ensure_ascii=False))
            return
        while True:
            try:
                added=sync(db,args.symbol,args.interval)
                r=report(db)
                print(json.dumps({k:r[k] for k in ("market","final","pnl","observed_bars","halted","last_closed_open_ms")}|{"new_bars":added}),flush=True)
            except Exception as exc:
                print(f"Sync failed; no new simulated fills: {type(exc).__name__}: {exc}",flush=True)
                if args.once:
                    raise
            if args.once:
                return
            time.sleep(args.poll)

if __name__ == "__main__":
    main()
