package com.dnzalgo.paper;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;
import org.json.*;
import java.util.concurrent.atomic.AtomicReference;

public final class PaperSmoke extends Instrumentation {
 @Override public void onCreate(Bundle args){super.onCreate(args);start();}
 private static void check(boolean value,String message){if(!value)throw new AssertionError(message);}
 private static View find(View root,String label){
  if(root instanceof TextView && ((TextView)root).getText().toString().contains(label))return root;
  if(root instanceof ViewGroup){ViewGroup g=(ViewGroup)root;for(int i=0;i<g.getChildCount();i++){View v=find(g.getChildAt(i),label);if(v!=null)return v;}}
  return null;
 }
 private static JSONObject fixture()throws JSONException{
  JSONArray markets=new JSONArray();String[] symbols={"BTCUSDT","ETHUSDT","SOLUSDT","BNBUSDT"};
  String[] keys={"trend","ema_alignment","momentum","rsi","breakout","macd","bollinger","volume","money_flow","stochastic","volatility","data_quality"};
  for(int i=0;i<4;i++){long t=1798078800000L;JSONObject v=new JSONObject();for(String key:keys)v.put(key,1);
   JSONArray curve=new JSONArray().put(new JSONObject().put("t",t-300000).put("equity",50).put("drawdown",0)).put(new JSONObject().put("t",t).put("equity",49.97+i).put("drawdown",.0006));
   JSONArray periods=new JSONArray();for(int d:new int[]{1,7,30})periods.put(new JSONObject().put("days",d).put("from_t",t-300000).put("to_t",t).put("complete",false).put("pnl",i-.03).put("return_pct",(i-.03)*2).put("closed",0));
   JSONObject pos=new JSONObject().put("time",t).put("entry",47000).put("stop",46060).put("target",48880).put("qty",.00025);
   JSONObject m=new JSONObject().put("market",symbols[i]).put("equity",49.97+i).put("pnl",i-.03).put("cash",37.5).put("stale",false).put("last_error",JSONObject.NULL).put("last_t",t).put("price",47000).put("observed",2).put("late",0).put("fees",.01).put("max_drawdown",.0006).put("halted",false).put("consensus",true).put("trade_count",0).put("votes",v).put("curve",curve).put("periods",periods).put("trades",new JSONArray()).put("events",new JSONArray().put(new JSONObject().put("t",t).put("id","open:"+t).put("type","open"))).put("position",pos);
   markets.put(m);
  }return new JSONObject().put("version",5).put("markets",markets);
 }
 @Override public void onStart(){
  Bundle result=new Bundle();try{
   Context c=getTargetContext();SecureSession.clear(c);PaperAlerts.cancel(c);
   String fake=new String(new char[64]).replace('\0','a');
   SecureSession.save(c,fake);check(fake.equals(SecureSession.read(c)),"Keystore roundtrip");
   check(!c.getSharedPreferences("secure_session",0).getAll().toString().contains(fake),"Plaintext storage");
   SecureSession.clear(c);check(SecureSession.read(c).isEmpty(),"Logout");
   JSONObject data=fixture();PaperClient.validate(data);
   // Actual Android notification delivery and duplicate prevention, with a new event
   // strictly after the baseline. No historical notifications on first observation.
   check(PaperAlerts.allowed(c),"Notification permission");
   android.app.NotificationManager nm=c.getSystemService(android.app.NotificationManager.class);
   nm.cancelAll();
   PaperAlerts.observe(c,data);
   android.os.SystemClock.sleep(250);
   check(nm.getActiveNotifications().length==0,"Historical notification suppression");
   JSONObject newer=new JSONObject(data.toString());
   JSONObject btc=newer.getJSONArray("markets").getJSONObject(0);
   long next=btc.getLong("last_t")+300000;
   btc.put("last_t",next);
   btc.getJSONArray("events").put(new JSONObject().put("t",next).put("id","close:"+next).put("type","close").put("pnl",-.02));
   PaperAlerts.observe(c,newer);android.os.SystemClock.sleep(500);
   check(nm.getActiveNotifications().length==1,"New event notification");
   PaperAlerts.observe(c,newer);android.os.SystemClock.sleep(250);
   check(nm.getActiveNotifications().length==1,"Duplicate notification suppression");
   PaperAlerts.schedule(c);check(c.getSystemService(android.app.job.JobScheduler.class).getPendingJob(PaperAlerts.JOB)!=null,"Background job scheduled");
   nm.cancelAll();PaperAlerts.cancel(c);
   Intent intent=new Intent(c,MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);MainActivity a=(MainActivity)startActivitySync(intent);waitForIdleSync();
   AtomicReference<Throwable> err=new AtomicReference<>();
   runOnMainSync(()->{try{a.showReport(data);View root=a.getWindow().getDecorView();
     check(find(root,"49.97 USDT")!=null,"BTC balance");check(find(root,"12 analiz modülü")!=null,"Indicator list");check(find(root,"Performans • kayan dönem")!=null,"Period report");check(find(root,"Kısmi dönem")!=null,"Partial coverage");check(find(root,"Açık pozisyon")!=null,"Position");
     View eth=find(root,"ETH");check(eth!=null,"ETH control");
     // Find the exact button rather than the all-market summary.
     ViewGroup content=(ViewGroup)a.findViewById(android.R.id.content);check(clickExact(content,"ETH"),"ETH selection");
     check(find(root,"50.97 USDT")!=null,"ETH balance");a.finish();
   }catch(Throwable t){err.set(t);}});
   if(err.get()!=null)throw new AssertionError(err.get());
   result.putString("stream","DNZ_RENDER_PASS\n");finish(Activity.RESULT_OK,result);
  }catch(Throwable t){result.putString("stream","DNZ_RENDER_FAIL: "+t+"\n");finish(Activity.RESULT_CANCELED,result);}
 }
 private static boolean clickExact(View v,String name){if(v instanceof android.widget.Button&&((android.widget.Button)v).getText().toString().equals(name)){v.performClick();return true;}if(v instanceof ViewGroup){ViewGroup g=(ViewGroup)v;for(int i=0;i<g.getChildCount();i++)if(clickExact(g.getChildAt(i),name))return true;}return false;}
}
