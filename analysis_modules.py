"""Twelve deterministic OHLCV research modules. Not LLMs or calibrated forecasts."""
from statistics import mean, pstdev

NAMES = ("trend", "ema_alignment", "momentum", "rsi", "breakout",
         "macd", "bollinger", "volume", "money_flow", "stochastic",
         "volatility", "data_quality")
GROUPS = {
    "trend": ("trend", "ema_alignment", "macd"),
    "momentum": ("momentum", "rsi", "stochastic"),
    "structure": ("breakout", "bollinger"),
    "volume": ("volume", "money_flow"),
}
VETOES = ("volatility", "data_quality")
WARMUP = 35

def ema(values, period):
    alpha = 2 / (period + 1)
    out = [values[0]]
    for value in values[1:]:
        out.append(out[-1] + alpha * (value - out[-1]))
    return out

def sign(value, threshold=0):
    return int(value > threshold) - int(value < -threshold)

def analyse(history):
    """Only receives prior closed bars. +1 bullish/pass, -1 bearish/veto, 0 neutral."""
    if len(history) < WARMUP:
        return {name: 0 for name in NAMES}
    h = history[-WARMUP:]
    c = [x.close for x in h]
    v = [x.volume for x in h]
    last = c[-1]
    fast, slow = ema(c, 12), ema(c, 26)
    macd = [a-b for a,b in zip(fast,slow)]
    histogram = macd[-1]-ema(macd,9)[-1]
    delta = [b-a for a,b in zip(c[-15:-1],c[-14:])]
    gain = sum(max(0,d) for d in delta)
    loss = sum(max(0,-d) for d in delta)
    rsi = 100*gain/(gain+loss) if gain+loss else 50
    mid = mean(c[-20:])
    sd = pstdev(c[-20:])
    z = (last-mid)/sd if sd else 0
    high = max(x.high for x in h[-14:])
    low = min(x.low for x in h[-14:])
    k = (last-low)/(high-low) if high>low else .5
    flow = 0
    for x in h[-20:]:
        if x.high>x.low:
            flow += x.volume*(2*x.close-x.high-x.low)/(x.high-x.low)
    total_volume = sum(v[-20:])
    flow = flow/total_volume if total_volume else 0
    ranges = [max(b.high-b.low,abs(b.high-a.close),abs(b.low-a.close))
              for a,b in zip(h[-15:-1],h[-14:])]
    atr_ratio = mean(ranges)/last
    baseline_vol=mean(v[-21:-1])
    valid_volume=baseline_vol>0 and v[-1]>0
    recent = h[-21:-1]
    return {
        "trend": sign(last/mid-1,.001),
        "ema_alignment": sign(fast[-1]/slow[-1]-1,.001),
        "momentum": sign(last/c[-6]-1,.002),
        "rsi": 1 if 52<=rsi<=70 else -1 if 30<=rsi<=48 else 0,
        "breakout": 1 if last>max(x.high for x in recent) else -1 if last<min(x.low for x in recent) else 0,
        "macd": sign(histogram/last,.0001),
        "bollinger": 1 if .25<z<2 else -1 if -2<z<-.25 else 0,
        "volume": sign(last/c[-2]-1,.0005) if valid_volume and v[-1]>=baseline_vol*1.2 else 0,
        "money_flow": sign(flow,.10),
        "stochastic": 1 if .55<k<.85 else -1 if .15<k<.45 else 0,
        "volatility": 1 if .0005<=atr_ratio<=.04 else -1,
        "data_quality": 1 if valid_volume and all(x.volume>0 for x in h[-5:]) else -1,
    }

def decision(votes):
    """Group related indicators to avoid counting correlated votes as independent.
    Entry only, spot-only. No rule may bypass the portfolio risk gate.
    """
    if set(votes)!=set(NAMES) or any(votes[k]!=1 for k in VETOES):
        return False
    group_scores = [sum(votes[k] for k in members)/len(members)
                    for members in GROUPS.values()]
    return (sum(s>0 for s in group_scores)>=3
            and not any(s<0 for s in group_scores)
            and sum(group_scores)/len(group_scores)>=.25)
