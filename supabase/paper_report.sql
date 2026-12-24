
create table dnz_private.read_access(id integer primary key check(id=1), token_hash bytea not null);
alter table dnz_private.read_access enable row level security;
revoke all on dnz_private.read_access from public,anon,authenticated;
grant usage on schema dnz_private to service_role;
grant select on dnz_private.wallet,dnz_private.trades,dnz_private.curve,dnz_private.read_access to service_role;
create function public.dnz_paper_report(access_token text) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare w dnz_private.wallet%rowtype;
begin
 if access_token is null or length(access_token)<>64 or not exists(select 1 from dnz_private.read_access where id=1 and token_hash=sha256(convert_to(access_token,'UTF8'))) then return null; end if;
 select * into strict w from dnz_private.wallet where id=1;
 return jsonb_build_object('mode','paper-only delayed OHLC simulation','market','BTCUSDT','interval','5m','initial',50,'equity',w.equity,'cash',w.cash,'pnl',w.equity-50,'fees',w.fees,'max_drawdown',w.max_drawdown,'halted',w.halted,'position',w.position,'seed_t',w.seed_t,'last_t',w.last_t,'observed',w.observed,'late',w.late,'votes',w.votes,'consensus',w.consensus,'updated_at',w.updated_at,'stale',w.last_t is null or extract(epoch from statement_timestamp())*1000-w.last_t-300000>=600000,'last_error',w.last_error,'trade_count',(select count(*) from dnz_private.trades),'trades',(select coalesce(jsonb_agg(jsonb_build_object('entry_t',t.entry_t,'exit_t',t.exit_t,'entry',t.entry,'exit_price',t.exit_price,'qty',t.qty,'pnl',t.pnl,'reason',t.reason) order by t.exit_t desc),'[]') from (select * from dnz_private.trades order by exit_t desc limit 100) t),'curve',(select coalesce(jsonb_agg(jsonb_build_object('t',t.t,'equity',t.equity,'drawdown',t.drawdown) order by t.t),'[]') from (select * from dnz_private.curve order by t desc limit 288) t));
end$$;
revoke all on function public.dnz_paper_report(text) from public,anon,authenticated;
grant execute on function public.dnz_paper_report(text) to service_role;
