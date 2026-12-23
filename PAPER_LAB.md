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
