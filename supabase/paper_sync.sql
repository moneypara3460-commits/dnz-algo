
create function dnz_private.ingest(batch jsonb, now_ms bigint) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare w dnz_private.wallet%rowtype; b jsonb; t0 bigint; o0 float8; h0 float8; l0 float8; c0 float8; v0 float8; prev bigint; prior dnz_private.candles%rowtype; incoming dnz_private.candles[]:='{}'; a dnz_private.candles%rowtype; n int:=0; j int; entry float8; stop float8; target float8; unit_cost float8; loss_per_unit float8; qty float8; cost float8; raw_exit float8; price float8; proceeds float8; dd float8; reason text; p jsonb; added int:=0;
begin
 select * into strict w from dnz_private.wallet where id=1 for update;
 if jsonb_typeof(batch)<>'array' or jsonb_array_length(batch)>1000 then raise exception 'Invalid market payload'; end if;
 for b in select value from jsonb_array_elements(batch) loop
   if jsonb_typeof(b)<>'array' or jsonb_array_length(b)<7 then raise exception 'Invalid candle shape'; end if;
   t0:=(b->>0)::bigint;
   if (b->>6)::bigint>=now_ms or t0+300000>now_ms then continue; end if;
   o0:=(b->>1)::float8; h0:=(b->>2)::float8; l0:=(b->>3)::float8; c0:=(b->>4)::float8; v0:=(b->>5)::float8;
   if t0<0 or t0%300000<>0 or (b->>6)::bigint<>t0+299999 or o0 is null or h0 is null or l0 is null or c0 is null or v0 is null or not (l0>0 and l0<=least(o0,c0) and h0>=greatest(o0,c0) and h0<'Infinity'::float8 and v0>=0 and v0<'Infinity'::float8) then raise exception 'Invalid candle'; end if;
   if prev is not null and t0-prev<>300000 then raise exception 'Incoming candle gap'; end if; prev:=t0;
   a:=row(t0,o0,h0,l0,c0,v0,now_ms)::dnz_private.candles;
   incoming:=array_append(incoming,a); n:=n+1;
 end loop;
 if w.last_t is null then
   if n<35 or now_ms-(prev+300000)>=300000 then raise exception 'Stale or incomplete initial seed'; end if;
   for j in n-34..n loop a:=incoming[j]; insert into dnz_private.candles values(a.*); end loop;
   w.seed_t:=prev; w.last_t:=prev; w.votes:=dnz_private.votes(prev); w.consensus:=dnz_private.decision(w.votes); added:=35;
 else
   if n=0 then raise exception 'No closed data'; end if;
   for j in 1..n loop
     a:=incoming[j];
     if a.t<=w.last_t then
       select * into prior from dnz_private.candles where t=a.t;
       if not found or (prior.o,prior.h,prior.l,prior.c,prior.v) is distinct from (a.o,a.h,a.l,a.c,a.v) then raise exception 'Historical candle changed or missing'; end if;
       continue;
     end if;
     if a.t<>w.last_t+300000 then raise exception 'Missing candle; recover history'; end if;
     if w.position is null and not w.halted and w.consensus then
       entry:=a.o*1.001; stop:=entry*.98; target:=entry*1.04; unit_cost:=entry*1.001; loss_per_unit:=unit_cost-stop*.999*.999;
       qty:=least(w.cash*.01/loss_per_unit,w.cash*.25/unit_cost,w.cash/unit_cost); cost:=qty*unit_cost;
       if qty>0 then w.cash:=w.cash-cost; w.fees:=w.fees+qty*entry*.001; w.position:=jsonb_build_object('time',a.t,'entry',entry,'stop',stop,'target',target,'qty',qty,'cost',cost); end if;
     end if;
     if w.position is not null then
       p:=w.position; stop:=(p->>'stop')::float8; target:=(p->>'target')::float8; qty:=(p->>'qty')::float8; raw_exit:=null; reason:=null;
       if a.o<=stop then raw_exit:=a.o; reason:='stop_gap'; elsif a.o>=target then raw_exit:=target; reason:='target'; elsif a.l<=stop then raw_exit:=stop; reason:='stop'; elsif a.h>=target then raw_exit:=target; reason:='target'; end if;
       if raw_exit is not null then
         price:=raw_exit*.999; proceeds:=qty*price*.999; w.cash:=w.cash+proceeds; w.fees:=w.fees+qty*price*.001;
         insert into dnz_private.trades values((p->>'time')::bigint,a.t,(p->>'entry')::float8,price,qty,proceeds-(p->>'cost')::float8,reason); w.position:=null;
       end if;
     end if;
     w.equity:=w.cash+coalesce((w.position->>'qty')::float8*a.c*.999*.999,0);
     w.peak:=greatest(w.peak,w.equity); dd:=(w.peak-w.equity)/w.peak; w.max_drawdown:=greatest(w.max_drawdown,dd); w.halted:=w.halted or dd>=.10;
     insert into dnz_private.candles values(a.*); insert into dnz_private.curve values(a.t,w.equity,dd);
     w.last_t:=a.t; w.observed:=w.observed+1; w.late:=w.late+(case when now_ms-a.t>=600000 then 1 else 0 end); w.votes:=dnz_private.votes(a.t); w.consensus:=dnz_private.decision(w.votes); added:=added+1;
   end loop;
 end if;
 update dnz_private.wallet set cash=w.cash,equity=w.equity,peak=w.peak,fees=w.fees,max_drawdown=w.max_drawdown,halted=w.halted,position=w.position,seed_t=w.seed_t,last_t=w.last_t,observed=w.observed,late=w.late,votes=w.votes,consensus=w.consensus,updated_at=clock_timestamp(),last_error=null where id=1;
 return jsonb_build_object('ok',true,'added',added,'equity',w.equity,'observed',w.observed,'last_t',w.last_t);
end$$;
create function dnz_private.sync() returns jsonb language plpgsql security invoker set search_path='' as $$
declare last_t0 bigint; url text; response extensions.http_response; now_ms bigint; out0 jsonb;
begin
 if not pg_try_advisory_xact_lock(8420261224) then return jsonb_build_object('ok',false,'busy',true); end if;
 select last_t into last_t0 from dnz_private.wallet where id=1;
 now_ms:=(extract(epoch from clock_timestamp())*1000)::bigint;
 url:='https://data-api.binance.vision/api/v3/klines?symbol=BTCUSDT&interval=5m&limit='||case when last_t0 is null then '36' else '1000&startTime='||last_t0::text end;
 begin
   select * into response from extensions.http_get(url);
   if response.status<>200 then raise exception 'Market HTTP %',response.status; end if;
   out0:=dnz_private.ingest(response.content::jsonb,now_ms);
   return out0;
 exception when others then
   update dnz_private.wallet set last_error=left(sqlerrm,200) where id=1;
   return jsonb_build_object('ok',false,'error',left(sqlerrm,200));
 end;
end$$;
revoke all on all functions in schema dnz_private from public, anon, authenticated;
