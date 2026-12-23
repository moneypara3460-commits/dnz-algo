# DNZ ALGO V3 Paper Lab
Run `pip install -r requirements.txt` and `streamlit run paper_app.py`.
Legacy V2.3 remains available via `streamlit run app.py`.
Run offline tests: `python -m unittest discover -s tests -v`.

Research only: historical OHLCV replay, no exchange credentials or order API.
Signals use prior closed candles; next-open fills, adverse-first stop/target ambiguity,
estimated fees and slippage, single spot position, no leverage, allocation cap,
risk sizing and a drawdown gate for new entries. Gaps can exceed risk estimates.
Open positions are marked net of estimated exit costs. No synthetic profits.
Rules are not AI models or calibrated probabilities. Defaults are research assumptions,
not optimized or recommended trading parameters. No profitability validation yet.
Public API availability, exchange execution constraints, liquidity, real spreads,
walk-forward performance and persistent live paper trading remain to be verified.

## Forward paper observer (experimental)
On a continuously running machine, start `python forward_paper.py`.
It polls public closed Binance spot candles (default BTCUSDT/5m, every 30 seconds).
Initial 21 closed bars are warm-up only; no historical trades are booked.
The SQLite file defaults to ~/.dnz-paper/forward.sqlite3 and retains observations
across restarts. Same bars are idempotent, revisions and gaps are rejected,
and configuration is locked per session. Use a different --db for a new session.
For one poll use --once; for a persisted report use --status.
Run `streamlit run forward_dashboard.py` on the same machine; set DNZ_PAPER_DB
if a custom database path is used. No deployment or background host is included.
The dashboard is read-only; do not expose it publicly without access control.
Catch-up after downtime is retrospective; OHLC next-open and stop/target fills
are calculated after candle close, not real-time executed quotes.
The whole observation history is replayed for reproducibility, so long-running
performance and disk growth still need benchmarking. No exchange key or order API.
