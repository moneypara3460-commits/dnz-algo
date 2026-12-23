import tempfile
import unittest
from contextlib import closing
from pathlib import Path
from unittest.mock import patch

from forward_paper import connect, ingest, report, history, INTERVALS
from paper_engine import Candle, Config

STEP=INTERVALS["5m"]
def bar(i, close=100):
    return Candle(i*STEP,100,max(101,close),min(99,close),close,100)

class ForwardTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path=Path(self.tmp.name)/"session.sqlite3"
        self.db=connect(self.path)
        self.addCleanup(self.db.close)
    def add(self, rows, n, cfg=Config()):
        return ingest(self.db,rows,"BTCUSDT","5m",cfg,n*STEP)
    def seed(self):
        self.add([bar(i) for i in range(21)],21)
    def test_seed_has_no_historical_fills(self):
        with patch("paper_engine.votes",return_value={"a":1,"b":1,"c":1,"d":1}):
            self.seed()
            r=report(self.db)
            self.assertEqual(r["final"],50)
            self.assertEqual(r["observed_bars"],0)
            self.assertEqual(r["trades"],[])
            self.assertIsNone(r["open_position"])
    def test_restart_and_idempotent_replay(self):
        self.seed()
        with patch("paper_engine.votes",return_value={"a":1,"b":1,"c":1,"d":1}):
            self.assertEqual(self.add([bar(20),bar(21,95)],22),1)
            first=report(self.db)
            self.assertEqual(len(first["trades"]),1)
            self.assertEqual(self.add([bar(21,95)],22),0)
            with closing(connect(self.path)) as reopened:
                self.assertEqual(report(reopened),first)
    def test_gap_is_atomic(self):
        self.seed()
        with self.assertRaisesRegex(ValueError,"Missing candles"):
            self.add([bar(22)],23)
        self.assertEqual(len(history(self.db)),21)
    def test_revised_candle_is_atomic(self):
        self.seed()
        with self.assertRaisesRegex(ValueError,"revision"):
            self.add([bar(20,99),bar(21)],22)
        self.assertEqual(len(history(self.db)),21)
    def test_unclosed_and_stale_candles(self):
        with self.assertRaisesRegex(ValueError,"Unclosed"):
            self.add([bar(i) for i in range(22)],21)
        with self.assertRaisesRegex(ValueError,"stale"):
            self.add([bar(i) for i in range(21)],23)
        self.assertEqual(history(self.db),[])
    def test_config_is_immutable(self):
        self.seed()
        with self.assertRaisesRegex(ValueError,"configuration"):
            self.add([bar(21)],22,Config(initial=100))
        self.assertEqual(len(history(self.db)),21)

if __name__=="__main__":
    unittest.main()
