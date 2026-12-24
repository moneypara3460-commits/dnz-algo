package com.dnzalgo.paper;
import org.json.*;
import java.net.*;
import java.io.*;

final class PaperClient {
 static final String API="https://gpciemfrcmwjtnhipcrl.supabase.co/functions/v1/dnz-paper-report-v5";
 static JSONObject fetch(String token)throws Exception{
  if(token==null||!token.matches("[a-f0-9]{64}"))throw new IOException("Geçersiz erişim kodu");
  HttpURLConnection c=(HttpURLConnection)new URL(API).openConnection();
  try{c.setConnectTimeout(12000);c.setReadTimeout(15000);c.setInstanceFollowRedirects(false);c.setRequestProperty("x-dnz-access",token);int status=c.getResponseCode();if(status!=200)throw new IOException(status==401?"Erişim kodu geçersiz":"Sunucu yanıtı: "+status);
  ByteArrayOutputStream out=new ByteArrayOutputStream();try(InputStream in=c.getInputStream()){byte[] b=new byte[4096];int n;while((n=in.read(b))!=-1){out.write(b,0,n);if(out.size()>1000000)throw new IOException("Yanıt çok büyük");}}
  JSONObject data=new JSONObject(out.toString("UTF-8"));validate(data);return data;
  }finally{c.disconnect();}
 }
 static void validate(JSONObject data)throws JSONException{
  if(data.getInt("version")!=5)throw new JSONException("Unexpected report version");
  JSONArray a=data.getJSONArray("markets");if(a.length()!=4)throw new JSONException("Market count");
  String[] names={"BTCUSDT","ETHUSDT","SOLUSDT","BNBUSDT"};
  for(int i=0;i<a.length();i++){JSONObject m=a.getJSONObject(i);if(!names[i].equals(m.getString("market")))throw new JSONException("Market order");
   m.getDouble("equity");m.getDouble("cash");m.getDouble("pnl");m.getBoolean("stale");m.getLong("last_t");if(m.getJSONObject("votes").length()!=12)throw new JSONException("Votes");
   JSONArray periods=m.getJSONArray("periods");if(periods.length()!=3)throw new JSONException("Periods");
   for(int j=0;j<periods.length();j++){JSONObject p=periods.getJSONObject(j);p.getDouble("pnl");p.getBoolean("complete");p.getDouble("return_pct");}
   JSONArray curve=m.getJSONArray("curve");for(int j=0;j<curve.length();j++){curve.getJSONObject(j).getDouble("equity");}
   JSONArray events=m.getJSONArray("events");for(int j=0;j<events.length();j++){events.getJSONObject(j).getString("id");events.getJSONObject(j).getLong("t");}
   m.getJSONArray("trades");
  }
 }
}
