package com.dnzalgo.paper;
import android.app.*;
import android.app.job.*;
import android.content.*;
import android.os.Build;
import android.content.pm.PackageManager;
import org.json.*;
import java.util.Locale;
final class PaperAlerts {
 static final int JOB=4015;
 static boolean allowed(Context c){return (Build.VERSION.SDK_INT<33||c.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS)==PackageManager.PERMISSION_GRANTED)&&c.getSystemService(NotificationManager.class).areNotificationsEnabled();}
 static void schedule(Context c){
  JobScheduler s=c.getSystemService(JobScheduler.class);if(s.getPendingJob(JOB)!=null)return;
  s.schedule(new JobInfo.Builder(JOB,new ComponentName(c,PaperPollJob.class)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPeriodic(15*60*1000L).setPersisted(true).build());
 }
 static void cancel(Context c){c.getSystemService(JobScheduler.class).cancel(JOB);c.getSharedPreferences("paper_events",0).edit().clear().apply();}
 static synchronized void observe(Context c,JSONObject report){
  if(!allowed(c))return;
  NotificationManager n=c.getSystemService(NotificationManager.class);
  n.createNotificationChannel(new NotificationChannel("paper-trades","Sanal işlem bildirimleri",NotificationManager.IMPORTANCE_DEFAULT));
  SharedPreferences p=c.getSharedPreferences("paper_events",0);
  JSONArray markets=report.optJSONArray("markets");if(markets==null)return;
  for(int i=0;i<markets.length();i++){
   JSONObject m=markets.optJSONObject(i);if(m==null||m.optBoolean("stale",true)||!m.isNull("last_error"))continue;
   String market=m.optString("market");long last=m.optLong("last_t",0),prev=p.getLong(market,-1);if(last<=0||last<=prev)continue;
   JSONArray events=m.optJSONArray("events");
   if(prev>=0&&events!=null)for(int j=0;j<events.length();j++){
    JSONObject e=events.optJSONObject(j);if(e==null||e.optLong("t")<=prev||e.optLong("t")>last)continue;
    boolean open="open".equals(e.optString("type"));String title=market+(open?" • Sanal pozisyon açıldı":" • Sanal pozisyon kapandı");
    String msg=open?"Sanal işlem motoru yeni pozisyon kaydetti.":String.format(Locale.US,"Sanal net sonuç: %+.2f USDT",e.optDouble("pnl",0));
    PendingIntent launch=PendingIntent.getActivity(c,0,new Intent(c,MainActivity.class),PendingIntent.FLAG_IMMUTABLE|PendingIntent.FLAG_UPDATE_CURRENT);
    Notification note=new Notification.Builder(c,"paper-trades").setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle(title).setContentText(msg).setContentIntent(launch).setAutoCancel(true).build();
    try{n.notify((market+":"+e.optString("id")).hashCode(),note);}catch(SecurityException ignored){}
   }
   p.edit().putLong(market,last).commit();
  }
 }
}
