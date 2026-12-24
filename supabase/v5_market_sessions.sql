
create schema if not exists dnz_eth;
revoke all on schema dnz_eth from public, anon, authenticated;
create table dnz_eth.wallet (
 id integer primary key check(id=1), cash double precision not null default 50 check(cash>=0), equity double precision not null default 50, peak double precision not null default 50, fees double precision not null default 0, max_drawdown double precision not null default 0, halted boolean not null default false, position jsonb, seed_t bigint, last_t bigint, observed integer not null default 0, late integer not null default 0, votes jsonb not null default '{}', consensus boolean not null default false, updated_at timestamptz, last_error text
);
insert into dnz_eth.wallet(id) values(1);
create table dnz_eth.candles(t bigint primary key check(t%300000=0),o double precision not null,h double precision not null,l double precision not null,c double precision not null,v double precision not null, observed_ms bigint not null, check(l>0 and l<=least(o,c) and h>=greatest(o,c) and v>=0));
create table dnz_eth.trades(entry_t bigint primary key, exit_t bigint not null, entry double precision not null, exit_price double precision not null, qty double precision not null, pnl double precision not null, reason text not null);
create table dnz_eth.curve(t bigint primary key, equity double precision not null, drawdown double precision not null);
alter table dnz_eth.wallet enable row level security;
alter table dnz_eth.candles enable row level security;
alter table dnz_eth.trades enable row level security;
alter table dnz_eth.curve enable row level security;
revoke all on all tables in schema dnz_eth from public, anon, authenticated;
create function dnz_eth.sgn(x double precision, threshold double precision) returns integer language sql immutable security invoker set search_path='' as $$select case when x>threshold then 1 when x< -threshold then -1 else 0 end$$;
create function dnz_eth.votes(until_t bigint) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare c float8[]; h float8[]; l float8[]; v float8[]; i int; fast float8; slow float8; m float8; sig float8; hist float8; gain float8:=0; loss float8:=0; d float8; rsi float8; mid float8; sd float8; z float8; hi float8; lo float8; k float8; flow float8; total float8; atr float8; base float8; valid boolean;
begin
 select array_agg(q.c order by q.t),array_agg(q.h order by q.t),array_agg(q.l order by q.t),array_agg(q.v order by q.t) into c,h,l,v from (select * from dnz_eth.candles where t<=until_t order by t desc limit 35) q;
 if coalesce(cardinality(c),0)<>35 then raise exception 'Need 35 closed bars'; end if;
 fast:=c[1]; slow:=c[1]; sig:=0;
 for i in 2..35 loop fast:=fast+2.0/13*(c[i]-fast); slow:=slow+2.0/27*(c[i]-slow); m:=fast-slow; sig:=sig+0.2*(m-sig); end loop;
 hist:=m-sig;
 for i in 22..35 loop d:=c[i]-c[i-1]; gain:=gain+greatest(0,d); loss:=loss+greatest(0,-d); end loop;
 rsi:=case when gain+loss=0 then 50 else 100*gain/(gain+loss) end;
 select avg(x),stddev_pop(x) into mid,sd from unnest(c[16:35]) x;
 z:=case when sd=0 then 0 else (c[35]-mid)/sd end;
 select max(x) into hi from unnest(h[22:35]) x; select min(x) into lo from unnest(l[22:35]) x;
 k:=case when hi>lo then (c[35]-lo)/(hi-lo) else .5 end;
 flow:=0; total:=0; for i in 16..35 loop total:=total+v[i]; if h[i]>l[i] then flow:=flow+v[i]*(2*c[i]-h[i]-l[i])/(h[i]-l[i]); end if; end loop;
 flow:=case when total>0 then flow/total else 0 end;
 atr:=0; for i in 22..35 loop atr:=atr+greatest(h[i]-l[i],abs(h[i]-c[i-1]),abs(l[i]-c[i-1])); end loop; atr:=atr/14/c[35];
 select avg(x) into base from unnest(v[15:34]) x; valid:=base>0 and v[35]>0;
 select max(x) into hi from unnest(h[15:34]) x; select min(x) into lo from unnest(l[15:34]) x;
 return jsonb_build_object('trend',dnz_eth.sgn(c[35]/mid-1,.001),'ema_alignment',dnz_eth.sgn(fast/slow-1,.001),'momentum',dnz_eth.sgn(c[35]/c[30]-1,.002),'rsi',case when rsi between 52 and 70 then 1 when rsi between 30 and 48 then -1 else 0 end,'breakout',case when c[35]>hi then 1 when c[35]<lo then -1 else 0 end,'macd',dnz_eth.sgn(hist/c[35],.0001),'bollinger',case when z>.25 and z<2 then 1 when z> -2 and z< -.25 then -1 else 0 end,'volume',case when valid and v[35]>=base*1.2 then dnz_eth.sgn(c[35]/c[34]-1,.0005) else 0 end,'money_flow',dnz_eth.sgn(flow,.10),'stochastic',case when k>.55 and k<.85 then 1 when k>.15 and k<.45 then -1 else 0 end,'volatility',case when atr between .0005 and .04 then 1 else -1 end,'data_quality',case when valid and not exists(select 1 from unnest(v[31:35]) x where x<=0) then 1 else -1 end);
end$$;
create function dnz_eth.decision(v jsonb) returns boolean language sql immutable security invoker set search_path='' as $$
select coalesce((v->>'volatility')::int=1 and (v->>'data_quality')::int=1 and least(a,b,c,d)>=0 and ((a>0)::int+(b>0)::int+(c>0)::int+(d>0)::int)>=3 and (a+b+c+d)/4>=.25,false) from (select ((v->>'trend')::float8+(v->>'ema_alignment')::float8+(v->>'macd')::float8)/3 a,((v->>'momentum')::float8+(v->>'rsi')::float8+(v->>'stochastic')::float8)/3 b,((v->>'breakout')::float8+(v->>'bollinger')::float8)/2 c,((v->>'volume')::float8+(v->>'money_flow')::float8)/2 d) s$$;
revoke all on all functions in schema dnz_eth from public, anon, authenticated;


create function dnz_eth.ingest(batch jsonb, now_ms bigint) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare w dnz_eth.wallet%rowtype; b jsonb; t0 bigint; o0 float8; h0 float8; l0 float8; c0 float8; v0 float8; prev bigint; prior dnz_eth.candles%rowtype; incoming dnz_eth.candles[]:='{}'; a dnz_eth.candles%rowtype; n int:=0; j int; entry float8; stop float8; target float8; unit_cost float8; loss_per_unit float8; qty float8; cost float8; raw_exit float8; price float8; proceeds float8; dd float8; reason text; p jsonb; added int:=0;
begin
 select * into strict w from dnz_eth.wallet where id=1 for update;
 if jsonb_typeof(batch)<>'array' or jsonb_array_length(batch)>1000 then raise exception 'Invalid market payload'; end if;
 for b in select value from jsonb_array_elements(batch) loop
   if jsonb_typeof(b)<>'array' or jsonb_array_length(b)<7 then raise exception 'Invalid candle shape'; end if;
   t0:=(b->>0)::bigint;
   if (b->>6)::bigint>=now_ms or t0+300000>now_ms then continue; end if;
   o0:=(b->>1)::float8; h0:=(b->>2)::float8; l0:=(b->>3)::float8; c0:=(b->>4)::float8; v0:=(b->>5)::float8;
   if t0<0 or t0%300000<>0 or (b->>6)::bigint<>t0+299999 or o0 is null or h0 is null or l0 is null or c0 is null or v0 is null or not (l0>0 and l0<=least(o0,c0) and h0>=greatest(o0,c0) and h0<'Infinity'::float8 and v0>=0 and v0<'Infinity'::float8) then raise exception 'Invalid candle'; end if;
   if prev is not null and t0-prev<>300000 then raise exception 'Incoming candle gap'; end if; prev:=t0;
   a:=row(t0,o0,h0,l0,c0,v0,now_ms)::dnz_eth.candles;
   incoming:=array_append(incoming,a); n:=n+1;
 end loop;
 if w.last_t is null then
   if n<35 or now_ms-(prev+300000)>=300000 then raise exception 'Stale or incomplete initial seed'; end if;
   for j in n-34..n loop a:=incoming[j]; insert into dnz_eth.candles values(a.*); end loop;
   w.seed_t:=prev; w.last_t:=prev; w.votes:=dnz_eth.votes(prev); w.consensus:=dnz_eth.decision(w.votes); added:=35;
 else
   if n=0 then raise exception 'No closed data'; end if;
   for j in 1..n loop
     a:=incoming[j];
     if a.t<=w.last_t then
       select * into prior from dnz_eth.candles where t=a.t;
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
         insert into dnz_eth.trades values((p->>'time')::bigint,a.t,(p->>'entry')::float8,price,qty,proceeds-(p->>'cost')::float8,reason); w.position:=null;
       end if;
     end if;
     w.equity:=w.cash+coalesce((w.position->>'qty')::float8*a.c*.999*.999,0);
     w.peak:=greatest(w.peak,w.equity); dd:=(w.peak-w.equity)/w.peak; w.max_drawdown:=greatest(w.max_drawdown,dd); w.halted:=w.halted or dd>=.10;
     insert into dnz_eth.candles values(a.*); insert into dnz_eth.curve values(a.t,w.equity,dd);
     w.last_t:=a.t; w.observed:=w.observed+1; w.late:=w.late+(case when now_ms-a.t>=600000 then 1 else 0 end); w.votes:=dnz_eth.votes(a.t); w.consensus:=dnz_eth.decision(w.votes); added:=added+1;
   end loop;
 end if;
 update dnz_eth.wallet set cash=w.cash,equity=w.equity,peak=w.peak,fees=w.fees,max_drawdown=w.max_drawdown,halted=w.halted,position=w.position,seed_t=w.seed_t,last_t=w.last_t,observed=w.observed,late=w.late,votes=w.votes,consensus=w.consensus,updated_at=clock_timestamp(),last_error=null where id=1;
 return jsonb_build_object('ok',true,'added',added,'equity',w.equity,'observed',w.observed,'last_t',w.last_t);
end$$;
create function dnz_eth.sync() returns jsonb language plpgsql security invoker set search_path='' as $$
declare last_t0 bigint; url text; response extensions.http_response; now_ms bigint; out0 jsonb;
begin
 if not pg_try_advisory_xact_lock(8420261225) then return jsonb_build_object('ok',false,'busy',true); end if;
 select last_t into last_t0 from dnz_eth.wallet where id=1;
 now_ms:=(extract(epoch from clock_timestamp())*1000)::bigint;
 url:='https://data-api.binance.vision/api/v3/klines?symbol=ETHUSDT&interval=5m&limit='||case when last_t0 is null then '36' else '1000&startTime='||last_t0::text end;
 begin
   select * into response from extensions.http_get(url);
   if response.status<>200 then raise exception 'Market HTTP %',response.status; end if;
   out0:=dnz_eth.ingest(response.content::jsonb,now_ms);
   return out0;
 exception when others then
   update dnz_eth.wallet set last_error=left(sqlerrm,200) where id=1;
   return jsonb_build_object('ok',false,'error',left(sqlerrm,200));
 end;
end$$;
revoke all on all functions in schema dnz_eth from public, anon, authenticated;


create schema if not exists dnz_sol;
revoke all on schema dnz_sol from public, anon, authenticated;
create table dnz_sol.wallet (
 id integer primary key check(id=1), cash double precision not null default 50 check(cash>=0), equity double precision not null default 50, peak double precision not null default 50, fees double precision not null default 0, max_drawdown double precision not null default 0, halted boolean not null default false, position jsonb, seed_t bigint, last_t bigint, observed integer not null default 0, late integer not null default 0, votes jsonb not null default '{}', consensus boolean not null default false, updated_at timestamptz, last_error text
);
insert into dnz_sol.wallet(id) values(1);
create table dnz_sol.candles(t bigint primary key check(t%300000=0),o double precision not null,h double precision not null,l double precision not null,c double precision not null,v double precision not null, observed_ms bigint not null, check(l>0 and l<=least(o,c) and h>=greatest(o,c) and v>=0));
create table dnz_sol.trades(entry_t bigint primary key, exit_t bigint not null, entry double precision not null, exit_price double precision not null, qty double precision not null, pnl double precision not null, reason text not null);
create table dnz_sol.curve(t bigint primary key, equity double precision not null, drawdown double precision not null);
alter table dnz_sol.wallet enable row level security;
alter table dnz_sol.candles enable row level security;
alter table dnz_sol.trades enable row level security;
alter table dnz_sol.curve enable row level security;
revoke all on all tables in schema dnz_sol from public, anon, authenticated;
create function dnz_sol.sgn(x double precision, threshold double precision) returns integer language sql immutable security invoker set search_path='' as $$select case when x>threshold then 1 when x< -threshold then -1 else 0 end$$;
create function dnz_sol.votes(until_t bigint) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare c float8[]; h float8[]; l float8[]; v float8[]; i int; fast float8; slow float8; m float8; sig float8; hist float8; gain float8:=0; loss float8:=0; d float8; rsi float8; mid float8; sd float8; z float8; hi float8; lo float8; k float8; flow float8; total float8; atr float8; base float8; valid boolean;
begin
 select array_agg(q.c order by q.t),array_agg(q.h order by q.t),array_agg(q.l order by q.t),array_agg(q.v order by q.t) into c,h,l,v from (select * from dnz_sol.candles where t<=until_t order by t desc limit 35) q;
 if coalesce(cardinality(c),0)<>35 then raise exception 'Need 35 closed bars'; end if;
 fast:=c[1]; slow:=c[1]; sig:=0;
 for i in 2..35 loop fast:=fast+2.0/13*(c[i]-fast); slow:=slow+2.0/27*(c[i]-slow); m:=fast-slow; sig:=sig+0.2*(m-sig); end loop;
 hist:=m-sig;
 for i in 22..35 loop d:=c[i]-c[i-1]; gain:=gain+greatest(0,d); loss:=loss+greatest(0,-d); end loop;
 rsi:=case when gain+loss=0 then 50 else 100*gain/(gain+loss) end;
 select avg(x),stddev_pop(x) into mid,sd from unnest(c[16:35]) x;
 z:=case when sd=0 then 0 else (c[35]-mid)/sd end;
 select max(x) into hi from unnest(h[22:35]) x; select min(x) into lo from unnest(l[22:35]) x;
 k:=case when hi>lo then (c[35]-lo)/(hi-lo) else .5 end;
 flow:=0; total:=0; for i in 16..35 loop total:=total+v[i]; if h[i]>l[i] then flow:=flow+v[i]*(2*c[i]-h[i]-l[i])/(h[i]-l[i]); end if; end loop;
 flow:=case when total>0 then flow/total else 0 end;
 atr:=0; for i in 22..35 loop atr:=atr+greatest(h[i]-l[i],abs(h[i]-c[i-1]),abs(l[i]-c[i-1])); end loop; atr:=atr/14/c[35];
 select avg(x) into base from unnest(v[15:34]) x; valid:=base>0 and v[35]>0;
 select max(x) into hi from unnest(h[15:34]) x; select min(x) into lo from unnest(l[15:34]) x;
 return jsonb_build_object('trend',dnz_sol.sgn(c[35]/mid-1,.001),'ema_alignment',dnz_sol.sgn(fast/slow-1,.001),'momentum',dnz_sol.sgn(c[35]/c[30]-1,.002),'rsi',case when rsi between 52 and 70 then 1 when rsi between 30 and 48 then -1 else 0 end,'breakout',case when c[35]>hi then 1 when c[35]<lo then -1 else 0 end,'macd',dnz_sol.sgn(hist/c[35],.0001),'bollinger',case when z>.25 and z<2 then 1 when z> -2 and z< -.25 then -1 else 0 end,'volume',case when valid and v[35]>=base*1.2 then dnz_sol.sgn(c[35]/c[34]-1,.0005) else 0 end,'money_flow',dnz_sol.sgn(flow,.10),'stochastic',case when k>.55 and k<.85 then 1 when k>.15 and k<.45 then -1 else 0 end,'volatility',case when atr between .0005 and .04 then 1 else -1 end,'data_quality',case when valid and not exists(select 1 from unnest(v[31:35]) x where x<=0) then 1 else -1 end);
end$$;
create function dnz_sol.decision(v jsonb) returns boolean language sql immutable security invoker set search_path='' as $$
select coalesce((v->>'volatility')::int=1 and (v->>'data_quality')::int=1 and least(a,b,c,d)>=0 and ((a>0)::int+(b>0)::int+(c>0)::int+(d>0)::int)>=3 and (a+b+c+d)/4>=.25,false) from (select ((v->>'trend')::float8+(v->>'ema_alignment')::float8+(v->>'macd')::float8)/3 a,((v->>'momentum')::float8+(v->>'rsi')::float8+(v->>'stochastic')::float8)/3 b,((v->>'breakout')::float8+(v->>'bollinger')::float8)/2 c,((v->>'volume')::float8+(v->>'money_flow')::float8)/2 d) s$$;
revoke all on all functions in schema dnz_sol from public, anon, authenticated;


create function dnz_sol.ingest(batch jsonb, now_ms bigint) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare w dnz_sol.wallet%rowtype; b jsonb; t0 bigint; o0 float8; h0 float8; l0 float8; c0 float8; v0 float8; prev bigint; prior dnz_sol.candles%rowtype; incoming dnz_sol.candles[]:='{}'; a dnz_sol.candles%rowtype; n int:=0; j int; entry float8; stop float8; target float8; unit_cost float8; loss_per_unit float8; qty float8; cost float8; raw_exit float8; price float8; proceeds float8; dd float8; reason text; p jsonb; added int:=0;
begin
 select * into strict w from dnz_sol.wallet where id=1 for update;
 if jsonb_typeof(batch)<>'array' or jsonb_array_length(batch)>1000 then raise exception 'Invalid market payload'; end if;
 for b in select value from jsonb_array_elements(batch) loop
   if jsonb_typeof(b)<>'array' or jsonb_array_length(b)<7 then raise exception 'Invalid candle shape'; end if;
   t0:=(b->>0)::bigint;
   if (b->>6)::bigint>=now_ms or t0+300000>now_ms then continue; end if;
   o0:=(b->>1)::float8; h0:=(b->>2)::float8; l0:=(b->>3)::float8; c0:=(b->>4)::float8; v0:=(b->>5)::float8;
   if t0<0 or t0%300000<>0 or (b->>6)::bigint<>t0+299999 or o0 is null or h0 is null or l0 is null or c0 is null or v0 is null or not (l0>0 and l0<=least(o0,c0) and h0>=greatest(o0,c0) and h0<'Infinity'::float8 and v0>=0 and v0<'Infinity'::float8) then raise exception 'Invalid candle'; end if;
   if prev is not null and t0-prev<>300000 then raise exception 'Incoming candle gap'; end if; prev:=t0;
   a:=row(t0,o0,h0,l0,c0,v0,now_ms)::dnz_sol.candles;
   incoming:=array_append(incoming,a); n:=n+1;
 end loop;
 if w.last_t is null then
   if n<35 or now_ms-(prev+300000)>=300000 then raise exception 'Stale or incomplete initial seed'; end if;
   for j in n-34..n loop a:=incoming[j]; insert into dnz_sol.candles values(a.*); end loop;
   w.seed_t:=prev; w.last_t:=prev; w.votes:=dnz_sol.votes(prev); w.consensus:=dnz_sol.decision(w.votes); added:=35;
 else
   if n=0 then raise exception 'No closed data'; end if;
   for j in 1..n loop
     a:=incoming[j];
     if a.t<=w.last_t then
       select * into prior from dnz_sol.candles where t=a.t;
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
         insert into dnz_sol.trades values((p->>'time')::bigint,a.t,(p->>'entry')::float8,price,qty,proceeds-(p->>'cost')::float8,reason); w.position:=null;
       end if;
     end if;
     w.equity:=w.cash+coalesce((w.position->>'qty')::float8*a.c*.999*.999,0);
     w.peak:=greatest(w.peak,w.equity); dd:=(w.peak-w.equity)/w.peak; w.max_drawdown:=greatest(w.max_drawdown,dd); w.halted:=w.halted or dd>=.10;
     insert into dnz_sol.candles values(a.*); insert into dnz_sol.curve values(a.t,w.equity,dd);
     w.last_t:=a.t; w.observed:=w.observed+1; w.late:=w.late+(case when now_ms-a.t>=600000 then 1 else 0 end); w.votes:=dnz_sol.votes(a.t); w.consensus:=dnz_sol.decision(w.votes); added:=added+1;
   end loop;
 end if;
 update dnz_sol.wallet set cash=w.cash,equity=w.equity,peak=w.peak,fees=w.fees,max_drawdown=w.max_drawdown,halted=w.halted,position=w.position,seed_t=w.seed_t,last_t=w.last_t,observed=w.observed,late=w.late,votes=w.votes,consensus=w.consensus,updated_at=clock_timestamp(),last_error=null where id=1;
 return jsonb_build_object('ok',true,'added',added,'equity',w.equity,'observed',w.observed,'last_t',w.last_t);
end$$;
create function dnz_sol.sync() returns jsonb language plpgsql security invoker set search_path='' as $$
declare last_t0 bigint; url text; response extensions.http_response; now_ms bigint; out0 jsonb;
begin
 if not pg_try_advisory_xact_lock(8420261226) then return jsonb_build_object('ok',false,'busy',true); end if;
 select last_t into last_t0 from dnz_sol.wallet where id=1;
 now_ms:=(extract(epoch from clock_timestamp())*1000)::bigint;
 url:='https://data-api.binance.vision/api/v3/klines?symbol=SOLUSDT&interval=5m&limit='||case when last_t0 is null then '36' else '1000&startTime='||last_t0::text end;
 begin
   select * into response from extensions.http_get(url);
   if response.status<>200 then raise exception 'Market HTTP %',response.status; end if;
   out0:=dnz_sol.ingest(response.content::jsonb,now_ms);
   return out0;
 exception when others then
   update dnz_sol.wallet set last_error=left(sqlerrm,200) where id=1;
   return jsonb_build_object('ok',false,'error',left(sqlerrm,200));
 end;
end$$;
revoke all on all functions in schema dnz_sol from public, anon, authenticated;


create schema if not exists dnz_bnb;
revoke all on schema dnz_bnb from public, anon, authenticated;
create table dnz_bnb.wallet (
 id integer primary key check(id=1), cash double precision not null default 50 check(cash>=0), equity double precision not null default 50, peak double precision not null default 50, fees double precision not null default 0, max_drawdown double precision not null default 0, halted boolean not null default false, position jsonb, seed_t bigint, last_t bigint, observed integer not null default 0, late integer not null default 0, votes jsonb not null default '{}', consensus boolean not null default false, updated_at timestamptz, last_error text
);
insert into dnz_bnb.wallet(id) values(1);
create table dnz_bnb.candles(t bigint primary key check(t%300000=0),o double precision not null,h double precision not null,l double precision not null,c double precision not null,v double precision not null, observed_ms bigint not null, check(l>0 and l<=least(o,c) and h>=greatest(o,c) and v>=0));
create table dnz_bnb.trades(entry_t bigint primary key, exit_t bigint not null, entry double precision not null, exit_price double precision not null, qty double precision not null, pnl double precision not null, reason text not null);
create table dnz_bnb.curve(t bigint primary key, equity double precision not null, drawdown double precision not null);
alter table dnz_bnb.wallet enable row level security;
alter table dnz_bnb.candles enable row level security;
alter table dnz_bnb.trades enable row level security;
alter table dnz_bnb.curve enable row level security;
revoke all on all tables in schema dnz_bnb from public, anon, authenticated;
create function dnz_bnb.sgn(x double precision, threshold double precision) returns integer language sql immutable security invoker set search_path='' as $$select case when x>threshold then 1 when x< -threshold then -1 else 0 end$$;
create function dnz_bnb.votes(until_t bigint) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare c float8[]; h float8[]; l float8[]; v float8[]; i int; fast float8; slow float8; m float8; sig float8; hist float8; gain float8:=0; loss float8:=0; d float8; rsi float8; mid float8; sd float8; z float8; hi float8; lo float8; k float8; flow float8; total float8; atr float8; base float8; valid boolean;
begin
 select array_agg(q.c order by q.t),array_agg(q.h order by q.t),array_agg(q.l order by q.t),array_agg(q.v order by q.t) into c,h,l,v from (select * from dnz_bnb.candles where t<=until_t order by t desc limit 35) q;
 if coalesce(cardinality(c),0)<>35 then raise exception 'Need 35 closed bars'; end if;
 fast:=c[1]; slow:=c[1]; sig:=0;
 for i in 2..35 loop fast:=fast+2.0/13*(c[i]-fast); slow:=slow+2.0/27*(c[i]-slow); m:=fast-slow; sig:=sig+0.2*(m-sig); end loop;
 hist:=m-sig;
 for i in 22..35 loop d:=c[i]-c[i-1]; gain:=gain+greatest(0,d); loss:=loss+greatest(0,-d); end loop;
 rsi:=case when gain+loss=0 then 50 else 100*gain/(gain+loss) end;
 select avg(x),stddev_pop(x) into mid,sd from unnest(c[16:35]) x;
 z:=case when sd=0 then 0 else (c[35]-mid)/sd end;
 select max(x) into hi from unnest(h[22:35]) x; select min(x) into lo from unnest(l[22:35]) x;
 k:=case when hi>lo then (c[35]-lo)/(hi-lo) else .5 end;
 flow:=0; total:=0; for i in 16..35 loop total:=total+v[i]; if h[i]>l[i] then flow:=flow+v[i]*(2*c[i]-h[i]-l[i])/(h[i]-l[i]); end if; end loop;
 flow:=case when total>0 then flow/total else 0 end;
 atr:=0; for i in 22..35 loop atr:=atr+greatest(h[i]-l[i],abs(h[i]-c[i-1]),abs(l[i]-c[i-1])); end loop; atr:=atr/14/c[35];
 select avg(x) into base from unnest(v[15:34]) x; valid:=base>0 and v[35]>0;
 select max(x) into hi from unnest(h[15:34]) x; select min(x) into lo from unnest(l[15:34]) x;
 return jsonb_build_object('trend',dnz_bnb.sgn(c[35]/mid-1,.001),'ema_alignment',dnz_bnb.sgn(fast/slow-1,.001),'momentum',dnz_bnb.sgn(c[35]/c[30]-1,.002),'rsi',case when rsi between 52 and 70 then 1 when rsi between 30 and 48 then -1 else 0 end,'breakout',case when c[35]>hi then 1 when c[35]<lo then -1 else 0 end,'macd',dnz_bnb.sgn(hist/c[35],.0001),'bollinger',case when z>.25 and z<2 then 1 when z> -2 and z< -.25 then -1 else 0 end,'volume',case when valid and v[35]>=base*1.2 then dnz_bnb.sgn(c[35]/c[34]-1,.0005) else 0 end,'money_flow',dnz_bnb.sgn(flow,.10),'stochastic',case when k>.55 and k<.85 then 1 when k>.15 and k<.45 then -1 else 0 end,'volatility',case when atr between .0005 and .04 then 1 else -1 end,'data_quality',case when valid and not exists(select 1 from unnest(v[31:35]) x where x<=0) then 1 else -1 end);
end$$;
create function dnz_bnb.decision(v jsonb) returns boolean language sql immutable security invoker set search_path='' as $$
select coalesce((v->>'volatility')::int=1 and (v->>'data_quality')::int=1 and least(a,b,c,d)>=0 and ((a>0)::int+(b>0)::int+(c>0)::int+(d>0)::int)>=3 and (a+b+c+d)/4>=.25,false) from (select ((v->>'trend')::float8+(v->>'ema_alignment')::float8+(v->>'macd')::float8)/3 a,((v->>'momentum')::float8+(v->>'rsi')::float8+(v->>'stochastic')::float8)/3 b,((v->>'breakout')::float8+(v->>'bollinger')::float8)/2 c,((v->>'volume')::float8+(v->>'money_flow')::float8)/2 d) s$$;
revoke all on all functions in schema dnz_bnb from public, anon, authenticated;


create function dnz_bnb.ingest(batch jsonb, now_ms bigint) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare w dnz_bnb.wallet%rowtype; b jsonb; t0 bigint; o0 float8; h0 float8; l0 float8; c0 float8; v0 float8; prev bigint; prior dnz_bnb.candles%rowtype; incoming dnz_bnb.candles[]:='{}'; a dnz_bnb.candles%rowtype; n int:=0; j int; entry float8; stop float8; target float8; unit_cost float8; loss_per_unit float8; qty float8; cost float8; raw_exit float8; price float8; proceeds float8; dd float8; reason text; p jsonb; added int:=0;
begin
 select * into strict w from dnz_bnb.wallet where id=1 for update;
 if jsonb_typeof(batch)<>'array' or jsonb_array_length(batch)>1000 then raise exception 'Invalid market payload'; end if;
 for b in select value from jsonb_array_elements(batch) loop
   if jsonb_typeof(b)<>'array' or jsonb_array_length(b)<7 then raise exception 'Invalid candle shape'; end if;
   t0:=(b->>0)::bigint;
   if (b->>6)::bigint>=now_ms or t0+300000>now_ms then continue; end if;
   o0:=(b->>1)::float8; h0:=(b->>2)::float8; l0:=(b->>3)::float8; c0:=(b->>4)::float8; v0:=(b->>5)::float8;
   if t0<0 or t0%300000<>0 or (b->>6)::bigint<>t0+299999 or o0 is null or h0 is null or l0 is null or c0 is null or v0 is null or not (l0>0 and l0<=least(o0,c0) and h0>=greatest(o0,c0) and h0<'Infinity'::float8 and v0>=0 and v0<'Infinity'::float8) then raise exception 'Invalid candle'; end if;
   if prev is not null and t0-prev<>300000 then raise exception 'Incoming candle gap'; end if; prev:=t0;
   a:=row(t0,o0,h0,l0,c0,v0,now_ms)::dnz_bnb.candles;
   incoming:=array_append(incoming,a); n:=n+1;
 end loop;
 if w.last_t is null then
   if n<35 or now_ms-(prev+300000)>=300000 then raise exception 'Stale or incomplete initial seed'; end if;
   for j in n-34..n loop a:=incoming[j]; insert into dnz_bnb.candles values(a.*); end loop;
   w.seed_t:=prev; w.last_t:=prev; w.votes:=dnz_bnb.votes(prev); w.consensus:=dnz_bnb.decision(w.votes); added:=35;
 else
   if n=0 then raise exception 'No closed data'; end if;
   for j in 1..n loop
     a:=incoming[j];
     if a.t<=w.last_t then
       select * into prior from dnz_bnb.candles where t=a.t;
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
         insert into dnz_bnb.trades values((p->>'time')::bigint,a.t,(p->>'entry')::float8,price,qty,proceeds-(p->>'cost')::float8,reason); w.position:=null;
       end if;
     end if;
     w.equity:=w.cash+coalesce((w.position->>'qty')::float8*a.c*.999*.999,0);
     w.peak:=greatest(w.peak,w.equity); dd:=(w.peak-w.equity)/w.peak; w.max_drawdown:=greatest(w.max_drawdown,dd); w.halted:=w.halted or dd>=.10;
     insert into dnz_bnb.candles values(a.*); insert into dnz_bnb.curve values(a.t,w.equity,dd);
     w.last_t:=a.t; w.observed:=w.observed+1; w.late:=w.late+(case when now_ms-a.t>=600000 then 1 else 0 end); w.votes:=dnz_bnb.votes(a.t); w.consensus:=dnz_bnb.decision(w.votes); added:=added+1;
   end loop;
 end if;
 update dnz_bnb.wallet set cash=w.cash,equity=w.equity,peak=w.peak,fees=w.fees,max_drawdown=w.max_drawdown,halted=w.halted,position=w.position,seed_t=w.seed_t,last_t=w.last_t,observed=w.observed,late=w.late,votes=w.votes,consensus=w.consensus,updated_at=clock_timestamp(),last_error=null where id=1;
 return jsonb_build_object('ok',true,'added',added,'equity',w.equity,'observed',w.observed,'last_t',w.last_t);
end$$;
create function dnz_bnb.sync() returns jsonb language plpgsql security invoker set search_path='' as $$
declare last_t0 bigint; url text; response extensions.http_response; now_ms bigint; out0 jsonb;
begin
 if not pg_try_advisory_xact_lock(8420261227) then return jsonb_build_object('ok',false,'busy',true); end if;
 select last_t into last_t0 from dnz_bnb.wallet where id=1;
 now_ms:=(extract(epoch from clock_timestamp())*1000)::bigint;
 url:='https://data-api.binance.vision/api/v3/klines?symbol=BNBUSDT&interval=5m&limit='||case when last_t0 is null then '36' else '1000&startTime='||last_t0::text end;
 begin
   select * into response from extensions.http_get(url);
   if response.status<>200 then raise exception 'Market HTTP %',response.status; end if;
   out0:=dnz_bnb.ingest(response.content::jsonb,now_ms);
   return out0;
 exception when others then
   update dnz_bnb.wallet set last_error=left(sqlerrm,200) where id=1;
   return jsonb_build_object('ok',false,'error',left(sqlerrm,200));
 end;
end$$;
revoke all on all functions in schema dnz_bnb from public, anon, authenticated;
