"""Same-data, fixed-parameter research comparison; no optimization or claims."""
from analysis_modules import WARMUP
from paper_engine import Config, replay, validate

def compare(candles,cfg=Config()):
    data=list(candles)
    validate(data)
    if len(data)<=WARMUP:
        raise ValueError("Not enough closed candles")
    # Both strategies begin at the same bar; baseline gets its normal 21-bar lookback.
    baseline=replay(data[WARMUP-21:],cfg,strategy="baseline")
    consensus=replay(data,cfg,strategy="consensus12")
    entry=data[WARMUP].open*(1+cfg.slippage)
    exit=data[-1].close*(1-cfg.slippage)
    qty=cfg.initial/(entry*(1+cfg.fee))
    hold=qty*exit*(1-cfg.fee)
    rows=[]
    for name,r in (("Baseline 5",baseline),("Consensus 12",consensus)):
        rows.append({"strategy":name,"final":r["final"],"pnl":r["pnl"],
            "max_drawdown":r["max_drawdown"],"closed_trades":len(r["trades"]),
            "fees":r["fees"]})
    rows.extend([{"strategy":"Cash","final":cfg.initial,"pnl":0.0},
                 {"strategy":"Buy and hold (full allocation)","final":hold,"pnl":hold-cfg.initial}])
    return rows
