import unittest
from unittest.mock import patch
from analysis_modules import analyse, decision, NAMES, WARMUP
from paper_engine import Candle, replay

def series(n=40, flat=False, zero_volume=False):
    result=[]
    for i in range(n):
        p=100 if flat else 100+i*.15
        result.append(Candle(i*300000,p,p+.4,p-.4,p+.1,0 if zero_volume else 100+i))
    return result

class AnalysisTests(unittest.TestCase):
    def test_twelve_valid_votes(self):
        v=analyse(series())
        self.assertEqual(set(v),set(NAMES))
        self.assertTrue(all(x in (-1,0,1) for x in v.values()))
    def test_warmup_and_zero_volume_veto(self):
        self.assertFalse(decision(analyse(series(WARMUP-1))))
        self.assertFalse(decision(analyse(series(zero_volume=True))))
    def test_consensus_veto_overrides_unanimity(self):
        votes={k:1 for k in NAMES}
        self.assertTrue(decision(votes))
        votes["volatility"]=-1
        self.assertFalse(decision(votes))
        votes["volatility"]=1
        votes["data_quality"]=-1
        self.assertFalse(decision(votes))
    def test_conflicting_group_blocks_entry(self):
        votes={k:1 for k in NAMES}
        for k in ("trend","ema_alignment","macd"):
            votes[k]=-1
        self.assertFalse(decision(votes))
    def test_prior_closed_data_only(self):
        with patch("analysis_modules.analyse",return_value={k:1 for k in NAMES}) as call:
            replay(series(WARMUP+1),strategy="consensus12")
            self.assertEqual(call.call_count,1)
            self.assertEqual(len(call.call_args.args[0]),WARMUP)
            self.assertEqual(call.call_args.args[0][-1].time,(WARMUP-1)*300000)
    def test_strategy_is_explicit(self):
        data=series()
        self.assertEqual(replay(data),replay(data,strategy="baseline"))
        with self.assertRaises(ValueError):
            replay(data,strategy="invalid")
    def test_no_trade_flat_market(self):
        self.assertEqual(replay(series(flat=True),strategy="consensus12")["trades"],[])

if __name__=="__main__":
    unittest.main()
