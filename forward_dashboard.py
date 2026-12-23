"""Read-only dashboard for a locally running forward paper observer."""
import os
from contextlib import closing
from pathlib import Path
import sqlite3
from datetime import datetime, timezone

import pandas as pd
import streamlit as st
from forward_paper import DEFAULT_DB, report

st.set_page_config(page_title="DNZ ALGO V3 Forward Paper",layout="wide")
st.title("DNZ ALGO V3 • Canlı Gözlem")
st.warning("Sanal işlem, kapanmış mumlar üzerinden gecikmeli simülasyon. Gerçek emir veya gerçekleşmiş piyasa dolumu değildir.")
path=Path(os.environ.get("DNZ_PAPER_DB",str(DEFAULT_DB))).expanduser().resolve()

@st.fragment(run_every="30s")
def view():
    if not path.is_file():
        st.info("Gözlem motoru henüz veritabanını oluşturmadı.")
        return
    try:
        with closing(sqlite3.connect(path.as_uri()+"?mode=ro",uri=True,timeout=5)) as db:
            db.execute("BEGIN")
            r=report(db)
    except (sqlite3.Error,ValueError,KeyError) as exc:
        st.error(f"Rapor okunamadı: {exc}")
        return
    a,b,c,d=st.columns(4)
    a.metric("Sanal portföy",f'{r["final"]:.2f} USDT')
    b.metric("Net sonuç",f'{r["pnl"]:+.2f} USDT')
    c.metric("Maks. düşüş",f'{r["max_drawdown"]:.2%}')
    d.metric("Kapanan işlem",len(r["trades"]))
    last=datetime.fromtimestamp(r["last_closed_open_ms"]/1000,tz=timezone.utc)
    st.caption(f'{r["market"]} | {r["interval"]} | Son mum açılışı: {last.isoformat()} | Gözlenen mum: {r["observed_bars"]}')
    st.write("Risk kilidi:",r["halted"],"Açık pozisyon:",r["open_position"])
    if r["curve"]:
        curve=pd.DataFrame(r["curve"])
        curve["time"]=pd.to_datetime(curve["time"],unit="ms",utc=True)
        st.line_chart(curve.set_index("time")["equity"])
    if r["trades"]:
        ledger=pd.DataFrame(r["trades"])
        for c in ("entry_time","exit_time"):
            ledger[c]=pd.to_datetime(ledger[c],unit="ms",utc=True)
        st.dataframe(ledger,hide_index=True)
        st.download_button("İşlem defteri",ledger.to_csv(index=False),"forward_paper.csv","text/csv")
    else:
        st.info("Henüz kapanan sanal işlem yok.")
    st.caption("Motor kapalıyken panel yeni veri üretmez. Son mum tarihini kontrol edin. Geriye dönük yakalama sonuçları canlı gerçekleşmiş işlem değildir.")

view()
