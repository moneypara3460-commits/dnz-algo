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

## V3.2 grouped consensus research
The historical dashboard supports the original five-rule baseline and an opt-in
12-module consensus. Ten directional rules vote in four related groups;
volatility and data quality are mandatory veto gates. This is deterministic
OHLCV analysis, not twelve independent AI models, not statistically independent
signals, and not a calibrated probability. Thresholds are unoptimized.
The comparison uses a common start bar and includes cash and full-allocation
buy-and-hold net of estimated costs. A short historical comparison is not proof
of future results. 

## V3.3 forward consensus
Start `python forward_paper.py --strategy consensus12` for a separate 50 USDT
simulated session, default ~/.dnz-paper/consensus12.sqlite3. It seeds 35 closed
bars without trades. The existing baseline session format and default path
remain unchanged. A strategy change requires a new database. The dashboard
selects either session, displays votes and warns about stale data. Delayed bars
are counted when observed at least one interval after close; their simulated
fills are not actual live executions. No host is deployed by this change.

## V3.4 deployment package
On a Linux machine with Docker Engine and Compose v2 installed:
```sh
docker compose up -d --build
docker compose ps
docker compose logs --tail=50 observer
```
The observer and dashboard run as a non-root user. A named volume persists the
simulated account's source observations across normal container restarts. Do not
use `docker compose down -v` unless intentionally deleting the data.
The dashboard binds only to host loopback at port 8501, not the public internet.
For remote access, use an authenticated SSH tunnel (local port 8501 to server
localhost:8501) or configure a separately authenticated HTTPS proxy.
For a consistent backup, stop both services and back up the named volume,
then restart them. Keep backups private.
`python deployment_smoke.py` runs a finite check of the actual public data API
with a disposable database; it does not place trades. A successful smoke check
does not establish profitability, 24/7 availability, or exchange execution.
No cloud account, billing plan, VM, or public dashboard has been provisioned.
The host must remain running and have lawful access to the public data endpoint.
