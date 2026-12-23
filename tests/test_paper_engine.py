import unittest
from unittest.mock import patch
from paper_engine import Candle, Config, replay, votes

def candles(n=24):
    return [Candle(i,100,101,99,100,100) for i in range(n)]

class PaperTests(unittest.TestCase):
    def test_flat_market_no_trades(self):
        r=replay(candles())
        self.assertEqual(r["final"],50)
        self.assertEqual(r["trades"],[])
    def test_next_open_and_adverse_first(self):
        data=candles(21)+[Candle(21,100,110,90,100,100)]
        with patch("paper_engine.votes",return_value={"a":1,"b":1,"c":1,"d":1}):
            r=replay(data)
        t=r["trades"][0]
        self.assertEqual(t["entry_time"],21)
        self.assertEqual(t["reason"],"stop")
        self.assertLess(t["pnl"],0)
        self.assertGreater(r["fees"],0)
        self.assertGreaterEqual(r["cash"],0)
        self.assertLessEqual(-t["pnl"],.50000001)
    def test_no_future_data(self):
        data=candles(23)
        with patch("paper_engine.votes", wraps=votes) as f:
            replay(data)
        self.assertEqual(f.call_args_list[0].args[0][-1].time,20)
    def test_gap_can_exceed_budget(self):
        data=candles(22)+[Candle(22,80,81,79,80,100)]
        with patch("paper_engine.votes",return_value={"a":1,"b":1,"c":1,"d":1}):
            r=replay(data)
        self.assertEqual(r["trades"][0]["reason"],"stop_gap")
        self.assertLess(r["trades"][0]["pnl"],-.5)
    def test_drawdown_halts_new_entries(self):
        data=candles(22)+[Candle(22,50,51,49,50,100)]+[Candle(23,100,101,99,100,100)]
        with patch("paper_engine.votes",return_value={"a":1,"b":1,"c":1,"d":1}):
            r=replay(data,Config(drawdown_limit=.02))
        self.assertTrue(r["halted"])
        self.assertIsNone(r["open_position"])
        self.assertEqual(len(r["trades"]),1)
    def test_invalid_data(self):
        with self.assertRaises(ValueError):
            replay([Candle(1,100,90,80,100,10)])
        with self.assertRaises(ValueError):
            replay([candles()[0]]*2)
        with self.assertRaises(ValueError):
            Config(initial=float("nan"))
if __name__ == "__main__":
    unittest.main()
