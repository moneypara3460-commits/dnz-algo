"""V3 research dashboard. Read-only public market data; no real orders."""
import time
import pandas as pd
import requests
import streamlit as st
from paper_engine import Candle, Config, replay
from analysis_modules import analyse, WARMUP
from compare_strategies import compare

st.set_page_config(page_title="DNZ ALGO V3 Paper Lab",layout="wide")
st.title("DNZ ALGO V3 • Paper Lab")
st.warning("Yalnızca geçmiş veri simülasyonu. Gerçek emir yok. Geçmiş performans geleceği garanti etmez.")
symbol=st.selectbox("Piyasa",["BTCUSDT","ETHUSDT","SOLUSDT","BNBUSDT"])
interval=st.selectbox("Mum aralığı",["5m","15m","1h"])
strategy=st.selectbox("Strateji",["baseline","consensus12"],format_func=lambda x: {"baseline":"5 temel kural","consensus12":"12 analiz modülü"}[x])
limit=st.slider("Geçmiş mum sayısı",100,1000,500,50)
initial=st.number_input("Sanal sermaye (USDT)",min_value=1.0,value=50.0)
fee=st.number_input("Tek yön komisyon (%)",min_value=0.0,max_value=5.0,value=.1,step=.05)
slippage=st.number_input("Tek yön fiyat kayması (%)",min_value=0.0,max_value=5.0,value=.1,step=.05)

if st.button("Geçmiş veride simülasyonu çalıştır",type="primary"):
    try:
        response=requests.get("https://data-api.binance.vision/api/v3/klines",
            params={"symbol":symbol,"interval":interval,"limit":limit},timeout=15)
        response.raise_for_status()
        now=int(time.time()*1000)
        data=[Candle(int(x[0]),*map(float,x[1:6])) for x in response.json() if int(x[6])<now]
        if len(data)<=WARMUP:
            raise ValueError("Yeterli kapalı mum bulunamadı")
        cfg=Config(initial=initial,fee=fee/100,slippage=slippage/100)
        r=replay(data,cfg,strategy=strategy)
        comparison=compare(data,cfg)
    except (requests.RequestException,ValueError,TypeError,KeyError,IndexError) as e:
        st.error(f"Simülasyon başarısız: {e}")
        st.stop()
    a,b,c,d=st.columns(4)
    a.metric("Sanal portföy",f'{r["final"]:.2f} USDT')
    b.metric("Net sonuç",f'{r["pnl"]:+.2f} USDT')
    c.metric("Maksimum düşüş",f'{r["max_drawdown"]:.2%}')
    d.metric("Kapanan işlem",len(r["trades"]))
    st.caption(f'Ödenen simülasyon komisyonu: {r["fees"]:.4f} USDT | Risk kilidi: {r["halted"]} | Açık pozisyon: {r["open_position"] is not None}')
    curve=pd.DataFrame(r["curve"])
    curve["time"]=pd.to_datetime(curve["time"],unit="ms",utc=True)
    st.line_chart(curve.set_index("time")["equity"])
    ledger=pd.DataFrame(r["trades"])
    if not ledger.empty:
        for col in ("entry_time","exit_time"):
            ledger[col]=pd.to_datetime(ledger[col],unit="ms",utc=True)
        st.dataframe(ledger,hide_index=True)
        st.download_button("İşlem defterini indir",ledger.to_csv(index=False),"dnz_paper_trades.csv","text/csv")
    else:
        st.info("Bu veri aralığında kapanan işlem yok.")
    st.subheader("Aynı zaman aralığında strateji karşılaştırması")
    st.dataframe(pd.DataFrame(comparison),hide_index=True)
    st.caption("Karşılaştırma aynı başlangıç barını kullanır; yukarıdaki seçili strateji kendi doğal ısınma süresini kullanır. Al-tut karşılaştırması tam sermaye tahsis eder.")
    st.subheader("Son kapanmış mum: 12 analiz modülü")
    st.dataframe(pd.DataFrame([{"modül":k,"oy":v} for k,v in analyse(data).items()]),hide_index=True)
st.caption("Kural tabanlı modüller, LLM ajanı değildir. Spot, kaldıraçsız, tek pozisyon. Mum içi belirsizlikte stop öncelikli. Geçmiş veri karşılaştırması ileriye dönük doğrulama değildir.")
