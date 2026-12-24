package com.dnzalgo.paper;
import android.content.*;
import android.security.keystore.*;
import android.util.Base64;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import java.security.*;
import java.nio.charset.StandardCharsets;

final class SecureSession{
 private static final String ALIAS="dnz-paper-session-v5";
 private static KeyStore store()throws Exception{KeyStore k=KeyStore.getInstance("AndroidKeyStore");k.load(null);return k;}
 private static SecretKey key()throws Exception{
  KeyStore s=store();if(s.containsAlias(ALIAS))return (SecretKey)s.getKey(ALIAS,null);
  KeyGenerator g=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");
  g.init(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());
  return g.generateKey();
 }
 static synchronized void save(Context c,String token)throws Exception{
  Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");cipher.init(Cipher.ENCRYPT_MODE,key());
  byte[] enc=cipher.doFinal(token.getBytes(StandardCharsets.UTF_8));
  if(!c.getSharedPreferences("secure_session",0).edit().putString("iv",Base64.encodeToString(cipher.getIV(),Base64.NO_WRAP)).putString("cipher",Base64.encodeToString(enc,Base64.NO_WRAP)).commit())throw new IllegalStateException("Storage");
 }
 static synchronized String read(Context c){
  try{SharedPreferences p=c.getSharedPreferences("secure_session",0);String iv=p.getString("iv",null),enc=p.getString("cipher",null);if(iv==null||enc==null)return "";
   Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");cipher.init(Cipher.DECRYPT_MODE,key(),new GCMParameterSpec(128,Base64.decode(iv,Base64.DEFAULT)));
   String token=new String(cipher.doFinal(Base64.decode(enc,Base64.DEFAULT)),StandardCharsets.UTF_8);return token.matches("[a-f0-9]{64}")?token:"";
  }catch(Exception e){return "";}
 }
 static synchronized void clear(Context c){
  c.getSharedPreferences("secure_session",0).edit().clear().apply();try{store().deleteEntry(ALIAS);}catch(Exception ignored){}
 }
}
