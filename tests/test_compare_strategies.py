import unittest
from compare_strategies import compare
from paper_engine import Candle, Config

class CompareTests(unittest.TestCase):
    def test_flat_market_and_costs(self):
        data=[Candle(i,100,101,99,100,100) for i in range(50)]
        rows=compare(data)
        self.assertEqual(len(rows),4)
        self.assertEqual(rows[0]["final"],50)
        self.assertEqual(rows[1]["final"],50)
        self.assertEqual(rows[2]["final"],50)
        self.assertLess(rows[3]["final"],50)
    def test_insufficient_data(self):
        with self.assertRaises(ValueError):
            compare([])
if __name__=="__main__":
    unittest.main()
