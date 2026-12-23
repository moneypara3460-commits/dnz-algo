import tempfile
import unittest
from pathlib import Path
from contextlib import closing
from unittest.mock import patch
from analysis_modules import NAMES, WARMUP
from forward_paper import connect, ingest, report, history, INTERVALS
from paper_engine import Candle

STEP=INTERVALS["5m"]
def bar(i, close=100):
    return Candle(i*STEP,100,max(101,close),min(99,close),close,100)

class ForwardConsensusTests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path=Path(tmp.name)/"session.sqlite3"
        self.db=connect(self.path)
        self.addCleanup(self.db.close)
    def add(self, rows, now, strategy="consensus12"):
        return ingest(self.db,rows,"BTCUSDT","5m",now_ms=now*STEP,strategy=strategy)
    def seed(self):
        self.add([bar(i) for i in range(WARMUP)],WARMUP)
    def test_no_seed_fills_and_restart(self):
        with patch("analysis_modules.analyse",return_value={k:1 for k in NAMES}):
            self.seed()
            r=report(self.db)
            self.assertEqual(r["strategy"],"consensus12")
            self.assertEqual(r["final"],50)
            self.assertEqual(r["observed_bars"],0)
            self.assertEqual(r["trades"],[])
            self.add([bar(WARMUP,95)],WARMUP+1)
            r=report(self.db)
            self.assertEqual(len(r["trades"]),1)
            self.assertEqual(r["trades"][0]["entry_time"],WARMUP*STEP)
            with closing(connect(self.path)) as reopened:
                self.assertEqual(report(reopened),r)
    def test_strategy_lock(self):
        self.seed()
        with self.assertRaisesRegex(ValueError,"configuration"):
            self.add([bar(WARMUP)],WARMUP+1,"baseline")
        self.assertEqual(len(history(self.db)),WARMUP)
    def test_late_bar_visible(self):
        self.seed()
        self.add([bar(WARMUP),bar(WARMUP+1)],WARMUP+2)
        self.assertEqual(report(self.db)["late_bars"],1)
    def test_legacy_session_preserved(self):
        self.add([bar(i) for i in range(21)],21,"baseline")
        self.assertEqual(report(self.db)["strategy"],"baseline")
        with self.assertRaisesRegex(ValueError,"configuration"):
            self.add([bar(21)],22)

if __name__=="__main__":
    unittest.main()
