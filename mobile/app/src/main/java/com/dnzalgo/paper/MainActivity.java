package com.dnzalgo.paper;
import android.app.Activity;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.view.*;
import android.widget.*;
import android.text.InputType;
import java.net.*;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;
import org.json.*;
import java.text.SimpleDateFormat;

public final class MainActivity extends Activity {
 private static final String[] MARKETS={"BTCUSDT","ETHUSDT","SOLUSDT","BNBUSDT"};
 private static final int BG=0xff0b1525, PANEL=0xff17283a, INK=0xffe6eff6, DIM=0xff9bb0c5, MINT=0xff54d3b2, RED=0xffff9a9a;
 private final ExecutorService worker=Executors.newSingleThreadExecutor();
 private final Handler handler=new Handler(Looper.getMainLooper());
 private LinearLayout root,details,login,marketRow; private JSONObject report; private int selected=0; private TextView marketTitle,marketPrice,summary; private Button[] tabs=new Button[4]; private Button logout; private boolean promptShown; private EditText key; private TextView state,balance,sub; private Button refresh; private Curve chart;
 private boolean active,busy; private String access="";
 private final Runnable poll=new Runnable(){public void run(){if(active&&!access.isEmpty())load();if(active)handler.postDelayed(this,30000);}};
 private int dp(float n){return Math.round(n*getResources().getDisplayMetrics().density);}
 private TextView text(String s,int size,int color){TextView t=new TextView(this);t.setText(s);t.setTextSize(size);t.setTextColor(color);t.setPadding(0,dp(4),0,dp(4));return t;}
 private LinearLayout box(){LinearLayout l=new LinearLayout(this);l.setOrientation(LinearLayout.VERTICAL);l.setPadding(dp(16),dp(12),dp(16),dp(12));GradientDrawable d=new GradientDrawable();d.setColor(PANEL);d.setCornerRadius(dp(16));l.setBackground(d);return l;}
 private void add(LinearLayout l,View v){LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(-1,-2);p.bottomMargin=dp(10);l.addView(v,p);}
 @Override public void onCreate(Bundle b){super.onCreate(b);
  getWindow().setStatusBarColor(BG);getWindow().setNavigationBarColor(BG);
  ScrollView scroll=new ScrollView(this);scroll.setFillViewport(true);scroll.setBackgroundColor(BG);
  root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);root.setPadding(dp(16),dp(40),dp(16),dp(32));scroll.addView(root);setContentView(scroll);
  add(root,text("DNZ ALGO  /  V5",28,MINT));add(root,text("PAPER LAB  •  DÖRT BAĞIMSIZ SANAL PORTFÖY",12,DIM));
  login=box();add(root,login);add(login,text("Özel okuma erişimi",17,INK));
  key=new EditText(this);key.setSingleLine(true);key.setHint("64 karakterli erişim kodu");key.setTextColor(INK);key.setHintTextColor(DIM);key.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_PASSWORD);key.setAutofillHints("password");add(login,key);
  refresh=new Button(this);refresh.setText("Buluta bağlan / Yenile");refresh.setAllCaps(false);add(login,refresh);
  refresh.setOnClickListener(v->{String candidate=key.getText().toString().trim();if(!candidate.matches("[a-f0-9]{64}")){state.setText("Geçerli erişim kodunu gir.");return;}access=candidate;load();});
  state=text("Bağlantı bekleniyor",14,DIM);add(root,state);
  logout=new Button(this);logout.setText("Oturumu kapat");logout.setAllCaps(false);logout.setVisibility(View.GONE);add(root,logout);logout.setOnClickListener(v->{access="";report=null;SecureSession.clear(this);PaperAlerts.cancel(this);key.setText("");login.setVisibility(View.VISIBLE);logout.setVisibility(View.GONE);balance.setText("— USDT");sub.setText("Oturum kapatıldı");summary.setText("Piyasalar için bağlan");marketPrice.setText("—");chart.set(null);details.removeAllViews();state.setText("Bağlantı bekleniyor");state.setTextColor(DIM);});
  summary=text("Piyasalar için bağlan",14,DIM);add(root,summary);
  marketRow=new LinearLayout(this);marketRow.setOrientation(LinearLayout.HORIZONTAL);add(root,marketRow);
  for(int i=0;i<4;i++){final int index=i;Button b0=new Button(this);b0.setText(MARKETS[i].replace("USDT",""));b0.setAllCaps(false);b0.setTextSize(12);tabs[i]=b0;marketRow.addView(b0,new LinearLayout.LayoutParams(0,dp(48),1));b0.setOnClickListener(v->{selected=index;if(report!=null)try{renderSelected();}catch(JSONException e){state.setText("Rapor biçimi geçersiz");}});}
  Button renew=new Button(this);renew.setText("Şimdi yenile");renew.setAllCaps(false);add(root,renew);renew.setOnClickListener(v->load());
  LinearLayout wallet=box();add(root,wallet);marketTitle=text("BTC / USDT • SANAL PORTFÖY",13,DIM);add(wallet,marketTitle);marketPrice=text("Son kapanış: —",14,DIM);add(wallet,marketPrice);balance=text("— USDT",35,MINT);add(wallet,balance);sub=text("Veri henüz alınmadı",14,DIM);add(wallet,sub);
  chart=new Curve();wallet.addView(chart,new LinearLayout.LayoutParams(-1,dp(160)));
  details=new LinearLayout(this);details.setOrientation(LinearLayout.VERTICAL);add(root,details);
  add(root,text("Her piyasa 50 USDT ile ayrı simüle edilir. Gerçek para ve emir yoktur. OHLC simülasyonu; gerçekleşmiş fiyat veya kazanç garantisi değildir.",12,DIM));
  access=SecureSession.read(this);if(!access.isEmpty()){login.setVisibility(View.GONE);logout.setVisibility(View.VISIBLE);}
  Button notifyButton=new Button(this);notifyButton.setAllCaps(false);notifyButton.setText("İşlem bildirimlerini etkinleştir");add(root,notifyButton);notifyButton.setOnClickListener(v->{if(access.isEmpty()){state.setText("Önce buluta bağlan");return;}enableAlerts();});
 }
 @Override protected void onStart(){super.onStart();active=true;handler.removeCallbacks(poll);handler.post(poll);}
 @Override protected void onStop(){active=false;handler.removeCallbacks(poll);super.onStop();}
 @Override protected void onDestroy(){handler.removeCallbacksAndMessages(null);worker.shutdownNow();access="";super.onDestroy();}
 private void load(){if(busy||access.isEmpty())return;busy=true;refresh.setEnabled(false);state.setText("Bulut verisi alınıyor…");final String token=access;
  worker.execute(()->{try{JSONObject data=PaperClient.fetch(token);handler.post(()->{if(!isDestroyed()&&token.equals(access)){try{showReport(data);if(!token.equals(SecureSession.read(this)))SecureSession.save(this,token);login.setVisibility(View.GONE);logout.setVisibility(View.VISIBLE);key.setText("");if(PaperAlerts.allowed(this)){PaperAlerts.observe(this,data);PaperAlerts.schedule(this);}else if(!promptShown){promptShown=true;enableAlerts();}}catch(Exception e){state.setText("Rapor veya oturum hatası; yeniden bağlan.");state.setTextColor(RED);login.setVisibility(View.VISIBLE);}}finishLoad();});
  }catch(Exception e){handler.post(()->{if(!isDestroyed()&&token.equals(access)){state.setText("Bağlantı başarısız • "+e.getMessage()+" • Eski veri güncel değildir.");state.setTextColor(RED);login.setVisibility(View.VISIBLE);if("Erişim kodu geçersiz".equals(e.getMessage())){SecureSession.clear(this);PaperAlerts.cancel(this);access="";logout.setVisibility(View.GONE);}}finishLoad();});}});
 }
 private void finishLoad(){busy=false;if(!isDestroyed())refresh.setEnabled(true);}
 private void enableAlerts(){if(android.os.Build.VERSION.SDK_INT>=33&&checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS)!=android.content.pm.PackageManager.PERMISSION_GRANTED){requestPermissions(new String[]{android.Manifest.permission.POST_NOTIFICATIONS},501);return;}if(PaperAlerts.allowed(this)){if(report!=null)PaperAlerts.observe(this,report);PaperAlerts.schedule(this);}else state.setText("Bildirim izni Android ayarlarından açılabilir.");}
 @Override public void onRequestPermissionsResult(int requestCode,String[] permissions,int[] results){super.onRequestPermissionsResult(requestCode,permissions,results);if(requestCode==501&&!access.isEmpty()&&PaperAlerts.allowed(this)){if(report!=null)PaperAlerts.observe(this,report);PaperAlerts.schedule(this);}}
 void showReport(JSONObject data)throws JSONException{PaperClient.validate(data);report=data;renderSelected();}
 private void renderSelected()throws JSONException{
  JSONArray all=report.getJSONArray("markets");StringBuilder bar=new StringBuilder();
  for(int i=0;i<all.length();i++){JSONObject m=all.getJSONObject(i);if(i>0)bar.append("   ");bar.append(MARKETS[i].replace("USDT","")).append(" ").append(money(m.getDouble("equity")));tabs[i].setTextColor(i==selected?MINT:INK);}
  summary.setText(bar.toString());JSONObject m=all.getJSONObject(selected);
  marketTitle.setText(MARKETS[selected].replace("USDT"," / USDT")+" • SANAL PORTFÖY");
  marketPrice.setText("Son kapanış: "+money(m.optDouble("price"))+" USDT");
  render(m);
 }
 private String money(double x){return String.format(Locale.US,"%.2f",x);}
 private String date(long t){if(t<=0)return "—";return new SimpleDateFormat("dd.MM HH:mm",Locale.getDefault()).format(new Date(t));}
 private void render(JSONObject j)throws JSONException{
  double equity=j.getDouble("equity"),pnl=j.getDouble("pnl");balance.setText(money(equity)+" USDT");balance.setTextColor(pnl>=0?MINT:RED);
  boolean stale=j.getBoolean("stale"),err=!j.isNull("last_error");
  state.setText(stale||err?"VERİ UYARISI • "+(err?j.optString("last_error"):"Gecikmiş veri"):"BULUT BAĞLI • Son kapanan mum: "+date(j.optLong("last_t")+300000));state.setTextColor(stale||err?RED:MINT);
  sub.setText("Net: "+(pnl>=0?"+":"")+money(pnl)+" USDT   •   Nakit: "+money(j.getDouble("cash")));chart.set(j.optJSONArray("curve"));
  details.removeAllViews();LinearLayout stats=box();add(details,stats);add(stats,text("Risk ve gözlem",18,INK));
  add(stats,text("Maks. düşüş: "+money(j.optDouble("max_drawdown")*100)+"%\nÜcretler: "+money(j.optDouble("fees"))+" USDT\nGözlenen mum: "+j.optInt("observed")+" • Gecikmeli: "+j.optInt("late")+"\nRisk kilidi: "+(j.optBoolean("halted")?"AKTİF":"Kapalı")+"\nSinyal filtresi: "+(j.optBoolean("consensus")?"Geçti":"Bekle"),14,DIM));
  LinearLayout reports=box();add(details,reports);add(reports,text("Performans • kayan dönem",18,INK));JSONArray periods=j.getJSONArray("periods");for(int i=0;i<periods.length();i++){JSONObject p=periods.getJSONObject(i);double ret=p.getDouble("return_pct");String period=p.getInt("days")==1?"Günlük":p.getInt("days")==7?"Haftalık":"Aylık";add(reports,text(period+"  "+String.format(Locale.US,"%+.2f",p.getDouble("pnl"))+" USDT  /  "+String.format(Locale.US,"%+.2f",ret)+"%"+(p.getBoolean("complete")?"":"  • Kısmi dönem")+"\n"+date(p.getLong("from_t"))+" – "+date(p.getLong("to_t"))+"  •  "+p.getInt("closed")+" kapanış",14,ret>=0?MINT:RED));}
  LinearLayout mods=box();add(details,mods);add(mods,text("12 analiz modülü",18,INK));JSONObject votes=j.getJSONObject("votes");String[] names={"trend","ema_alignment","momentum","rsi","breakout","macd","bollinger","volume","money_flow","stochastic","volatility","data_quality"};String[] labels={"Trend","EMA uyumu","Momentum","RSI","Kırılım","MACD","Bollinger","Hacim","Para akışı","Stokastik","Volatilite","Veri kalitesi"};
  for(int i=0;i<names.length;i++){int v=votes.optInt(names[i]);add(mods,text(labels[i]+"   "+(v>0?" +1":v<0?" -1":"  0"),14,v>0?MINT:v<0?RED:DIM));}
  LinearLayout history=box();add(details,history);add(history,text("Sanal işlemler • "+j.optInt("trade_count"),18,INK));JSONObject pos=j.optJSONObject("position");if(pos!=null)add(history,text("Açık pozisyon: "+money(pos.optDouble("entry"))+" giriş / "+money(pos.optDouble("stop"))+" stop / "+money(pos.optDouble("target"))+" hedef",14,MINT));
  JSONArray trades=j.optJSONArray("trades");if(trades==null||trades.length()==0)add(history,text("Henüz kapanmış işlem yok.",14,DIM));else for(int i=0;i<Math.min(20,trades.length());i++){JSONObject t=trades.getJSONObject(i);double p=t.getDouble("pnl");add(history,text(date(t.getLong("exit_t"))+" • "+t.getString("reason")+" • "+money(p)+" USDT",14,p>=0?MINT:RED));}
 }
 private final class Curve extends View{
  private final Paint paint=new Paint(3);private double[] vals=new double[0];
  Curve(){super(MainActivity.this);}void set(JSONArray data){vals=new double[data==null?0:data.length()];for(int i=0;i<vals.length;i++)vals[i]=data.optJSONObject(i).optDouble("equity",50);invalidate();}
  protected void onDraw(Canvas c){super.onDraw(c);float w=getWidth(),h=getHeight();paint.setColor(DIM);paint.setTextSize(dp(12));if(vals.length<2){c.drawText("Grafik için yeni gözlemler bekleniyor",dp(8),h/2,paint);return;}double min=Arrays.stream(vals).min().orElse(50),max=Arrays.stream(vals).max().orElse(50);if(max-min<.01){max+=.01;min-=.01;}float margin=dp(10);paint.setColor(DIM);paint.setTextSize(dp(10));c.drawText(money(max)+" USDT",margin,dp(12),paint);c.drawText(money(min)+" USDT",margin,h-dp(2),paint);Path p=new Path();for(int i=0;i<vals.length;i++){float x=margin+(w-2*margin)*i/(vals.length-1),y=(float)(h-dp(20)-(h-dp(38))*(vals[i]-min)/(max-min));if(i==0)p.moveTo(x,y);else p.lineTo(x,y);}paint.setColor(MINT);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(dp(2));c.drawPath(p,paint);paint.setStyle(Paint.Style.FILL);}
 }
}
