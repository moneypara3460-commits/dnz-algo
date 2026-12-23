"""Offline, spot-only research simulator. No exchange orders or credentials."""
from dataclasses import dataclass
from math import isfinite
from statistics import mean

@dataclass(frozen=True)
class Candle:
    time: int
    open: float
    high: float
    low: float
    close: float
    volume: float

@dataclass(frozen=True)
class Config:
    initial: float = 50.0
    fee: float = .001
    slippage: float = .001
    risk_fraction: float = .01
    max_allocation: float = .25
    drawdown_limit: float = .10
    stop_fraction: float = .02
    reward_ratio: float = 2.0

    def __post_init__(self):
        values = vars(self).values()
        if not all(isfinite(v) for v in values):
            raise ValueError("Non-finite configuration")
        if not (self.initial > 0 and 0 <= self.fee < .1 and
                0 <= self.slippage < .1 and 0 < self.risk_fraction <= .05 and
                0 < self.max_allocation <= 1 and 0 < self.drawdown_limit < 1 and
                0 < self.stop_fraction < .5 and 0 < self.reward_ratio <= 10):
            raise ValueError("Invalid risk configuration")

def validate(candles):
    previous = None
    for c in candles:
        if (not all(isfinite(v) for v in (c.open, c.high, c.low, c.close, c.volume))
            or not 0 < c.low <= min(c.open, c.close)
            or not max(c.open, c.close) <= c.high or c.volume < 0
            or (previous is not None and c.time <= previous)):
            raise ValueError("Invalid or unordered candle")
        previous = c.time

def votes(history):
    """Five deterministic research rules, not LLM agents or probabilities."""
    if len(history) < 21:
        return {}
    closes = [c.close for c in history[-21:]]
    volumes = [c.volume for c in history[-21:]]
    latest = closes[-1]
    baseline = mean(closes[-20:])
    change = latest / closes[-6] - 1
    diffs = [b-a for a,b in zip(closes[-15:-1], closes[-14:])]
    up = sum(max(d,0) for d in diffs)
    down = sum(max(-d,0) for d in diffs)
    rsi = 100*up/(up+down) if up+down else 50
    return {
        "trend": int(latest > baseline),
        "momentum": int(change > 0),
        "rsi": int(50 < rsi < 70),
        "volume": int(volumes[-1] > mean(volumes[:-1]) and latest > closes[-2]),
        "breakout": int(latest > max(closes[-11:-1])),
    }

def replay(candles, cfg=Config(), *, strategy='baseline'):
    """Signal at prior close, entry at next open; adverse-first OHLC exits.
    Single position, no leverage, no shorting. Final open position marked,
    not force-closed. Gap losses may exceed the estimated risk budget.
    """
    from analysis_modules import analyse, decision, WARMUP
    if strategy not in ("baseline", "consensus12"):
        raise ValueError("Unknown strategy")
    warmup = 21 if strategy == "baseline" else WARMUP
    candles = list(candles)
    validate(candles)
    cash = cfg.initial
    peak = cash
    halted = False
    position = None
    trades, curve = [], []
    fees = 0.0
    for i, c in enumerate(candles):
        if position is None and not halted and i >= warmup:
            prior = candles[i-warmup:i]
            allowed = (sum(votes(prior).values()) >= 4 if strategy == "baseline"
                       else decision(analyse(prior)))
            if allowed:
                entry = c.open * (1+cfg.slippage)
                stop = entry * (1-cfg.stop_fraction)
                target = entry * (1+cfg.stop_fraction*cfg.reward_ratio)
                unit_cost = entry*(1+cfg.fee)
                loss_per_unit = unit_cost-stop*(1-cfg.slippage)*(1-cfg.fee)
                qty = min(cash*cfg.risk_fraction/loss_per_unit,
                          cash*cfg.max_allocation/unit_cost, cash/unit_cost)
                cost = qty*unit_cost
                if qty > 0:
                    cash -= cost
                    fees += qty*entry*cfg.fee
                    position = dict(time=c.time, entry=entry, stop=stop,
                                    target=target, qty=qty, cost=cost)
        if position is not None:
            p = position
            raw_exit, reason = None, None
            if c.open <= p["stop"]:
                raw_exit, reason = c.open, "stop_gap"
            elif c.open >= p["target"]:
                raw_exit, reason = p["target"], "target"
            elif c.low <= p["stop"]:
                raw_exit, reason = p["stop"], "stop"
            elif c.high >= p["target"]:
                raw_exit, reason = p["target"], "target"
            if raw_exit is not None:
                price = raw_exit*(1-cfg.slippage)
                proceeds = p["qty"]*price*(1-cfg.fee)
                fees += p["qty"]*price*cfg.fee
                cash += proceeds
                trades.append(dict(entry_time=p["time"], exit_time=c.time,
                                   entry=p["entry"], exit=price, qty=p["qty"],
                                   pnl=proceeds-p["cost"], reason=reason))
                position = None
        equity = cash + (position["qty"]*c.close*(1-cfg.slippage)*(1-cfg.fee)
                         if position else 0)
        peak = max(peak, equity)
        dd = (peak-equity)/peak
        if dd >= cfg.drawdown_limit:
            halted = True
        curve.append(dict(time=c.time, equity=equity, drawdown=dd))
    final = curve[-1]["equity"] if curve else cash
    return dict(initial=cfg.initial, final=final, cash=cash, fees=fees,
                pnl=final-cfg.initial, trades=trades, curve=curve,
                open_position=position, halted=halted,
                max_drawdown=max((x["drawdown"] for x in curve), default=0))
