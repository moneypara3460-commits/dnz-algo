package com.dnzalgo.paper;
import android.app.job.*;
import java.util.concurrent.*;
import org.json.JSONObject;
public final class PaperPollJob extends JobService{
 private final ExecutorService worker=Executors.newSingleThreadExecutor();
 private volatile Future<?> task;
 @Override public boolean onStartJob(JobParameters p){
  task=worker.submit(()->{boolean retry=false;try{String token=SecureSession.read(this);if(!token.isEmpty()&&PaperAlerts.allowed(this)){JSONObject data=PaperClient.fetch(token);if(!Thread.currentThread().isInterrupted()&&token.equals(SecureSession.read(this)))PaperAlerts.observe(this,data);}}catch(Exception e){retry=true;}finally{jobFinished(p,retry);}});return true;
 }
 @Override public boolean onStopJob(JobParameters p){if(task!=null)task.cancel(true);return true;}
 @Override public void onDestroy(){worker.shutdownNow();super.onDestroy();}
}
