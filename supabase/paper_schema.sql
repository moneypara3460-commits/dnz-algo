
create schema if not exists dnz_private;
revoke all on schema dnz_private from public, anon, authenticated;
create table dnz_private.wallet (
 id integer primary key check(id=1), cash double precision not null default 50 check(cash>=0), equity double precision not null default 50, peak double precision not null default 50, fees double precision not null default 0, max_drawdown double precision not null default 0, halted boolean not null default false, position jsonb, seed_t bigint, last_t bigint, observed integer not null default 0, late integer not null default 0, votes jsonb not null default '{}', consensus boolean not null default false, updated_at timestamptz, last_error text
);
insert into dnz_private.wallet(id) values(1);
create table dnz_private.candles(t bigint primary key check(t%300000=0),o double precision not null,h double precision not null,l double precision not null,c double precision not null,v double precision not null, observed_ms bigint not null, check(l>0 and l<=least(o,c) and h>=greatest(o,c) and v>=0));
create table dnz_private.trades(entry_t bigint primary key, exit_t bigint not null, entry double precision not null, exit_price double precision not null, qty double precision not null, pnl double precision not null, reason text not null);
create table dnz_private.curve(t bigint primary key, equity double precision not null, drawdown double precision not null);
alter table dnz_private.wallet enable row level security;
alter table dnz_private.candles enable row level security;
alter table dnz_private.trades enable row level security;
alter table dnz_private.curve enable row level security;
revoke all on all tables in schema dnz_private from public, anon, authenticated;
create function dnz_private.sgn(x double precision, threshold double precision) returns integer language sql immutable security invoker set search_path='' as $$select case when x>threshold then 1 when x< -threshold then -1 else 0 end$$;
create function dnz_private.votes(until_t bigint) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare c float8[]; h float8[]; l float8[]; v float8[]; i int; fast float8; slow float8; m float8; sig float8; hist float8; gain float8:=0; loss float8:=0; d float8; rsi float8; mid float8; sd float8; z float8; hi float8; lo float8; k float8; flow float8; total float8; atr float8; base float8; valid boolean;
begin
 select array_agg(q.c order by q.t),array_agg(q.h order by q.t),array_agg(q.l order by q.t),array_agg(q.v order by q.t) into c,h,l,v from (select * from dnz_private.candles where t<=until_t order by t desc limit 35) q;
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
 return jsonb_build_object('trend',dnz_private.sgn(c[35]/mid-1,.001),'ema_alignment',dnz_private.sgn(fast/slow-1,.001),'momentum',dnz_private.sgn(c[35]/c[30]-1,.002),'rsi',case when rsi between 52 and 70 then 1 when rsi between 30 and 48 then -1 else 0 end,'breakout',case when c[35]>hi then 1 when c[35]<lo then -1 else 0 end,'macd',dnz_private.sgn(hist/c[35],.0001),'bollinger',case when z>.25 and z<2 then 1 when z> -2 and z< -.25 then -1 else 0 end,'volume',case when valid and v[35]>=base*1.2 then dnz_private.sgn(c[35]/c[34]-1,.0005) else 0 end,'money_flow',dnz_private.sgn(flow,.10),'stochastic',case when k>.55 and k<.85 then 1 when k>.15 and k<.45 then -1 else 0 end,'volatility',case when atr between .0005 and .04 then 1 else -1 end,'data_quality',case when valid and not exists(select 1 from unnest(v[31:35]) x where x<=0) then 1 else -1 end);
end$$;
create function dnz_private.decision(v jsonb) returns boolean language sql immutable security invoker set search_path='' as $$
select coalesce((v->>'volatility')::int=1 and (v->>'data_quality')::int=1 and least(a,b,c,d)>=0 and ((a>0)::int+(b>0)::int+(c>0)::int+(d>0)::int)>=3 and (a+b+c+d)/4>=.25,false) from (select ((v->>'trend')::float8+(v->>'ema_alignment')::float8+(v->>'macd')::float8)/3 a,((v->>'momentum')::float8+(v->>'rsi')::float8+(v->>'stochastic')::float8)/3 b,((v->>'breakout')::float8+(v->>'bollinger')::float8)/2 c,((v->>'volume')::float8+(v->>'money_flow')::float8)/2 d) s$$;
revoke all on all functions in schema dnz_private from public, anon, authenticated;
