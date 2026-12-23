"""Finite read-only public-data smoke check; never places orders."""
import tempfile
from contextlib import closing
from pathlib import Path
from forward_paper import connect, sync, report
from analysis_modules import NAMES

def main():
    with tempfile.TemporaryDirectory() as tmp:
        with closing(connect(Path(tmp)/"smoke.sqlite3")) as db:
            added=sync(db,"BTCUSDT","5m",strategy="consensus12")
            result=report(db)
            assert added==35, added
            assert result["observed_bars"]==0
            assert result["final"]==50
            assert result["trades"]==[]
            assert set(result["latest_votes"])==set(NAMES)
            print("Public API seed verified: 35 closed candles; 12 analysis outputs; 50 USDT synthetic balance; zero simulated trades.")
            print("Last closed candle open (UTC ms):",result["last_closed_open_ms"])

if __name__=="__main__":
    main()
