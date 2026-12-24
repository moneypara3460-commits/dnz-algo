
grant usage on schema dnz_private to service_role;
grant select on dnz_private.wallet,dnz_private.trades,dnz_private.curve,dnz_private.candles to service_role;
create function dnz_private.report_v5() returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object('market','BTCUSDT','initial',50,'equity',w.equity,'cash',w.cash,'pnl',w.equity-50,'fees',w.fees,'max_drawdown',w.max_drawdown,'halted',w.halted,'position',w.position,'seed_t',w.seed_t,'last_t',w.last_t,'observed',w.observed,'late',w.late,'votes',w.votes,'consensus',w.consensus,'updated_at',w.updated_at,'stale',w.last_t is null or extract(epoch from statement_timestamp())*1000-w.last_t-300000>=600000,'last_error',w.last_error,'price',(select c from dnz_private.candles where t=w.last_t),'trade_count',(select count(*) from dnz_private.trades),
'trades',(select coalesce(jsonb_agg(jsonb_build_object('entry_t',q.entry_t,'exit_t',q.exit_t,'entry',q.entry,'exit_price',q.exit_price,'qty',q.qty,'pnl',q.pnl,'reason',q.reason) order by q.exit_t desc),'[]') from (select * from dnz_private.trades order by exit_t desc limit 100) q),
'curve',(select coalesce(jsonb_agg(jsonb_build_object('t',q.t,'equity',q.equity,'drawdown',q.drawdown) order by q.t),'[]') from (select * from dnz_private.curve order by t desc limit 288) q),
'periods',(select jsonb_agg(jsonb_build_object('days',p.days,'from_t',coalesce(b.t,w.seed_t),'to_t',w.last_t,'complete',w.seed_t<=p.cutoff,'start_equity',coalesce(b.equity,50),'end_equity',w.equity,'pnl',w.equity-coalesce(b.equity,50),'return_pct',(w.equity/coalesce(b.equity,50)-1)*100,'closed',(select count(*) from dnz_private.trades where exit_t>greatest(p.cutoff,w.seed_t))) order by p.days) from (select days,w.last_t-days::bigint*86400000 cutoff from (values(1),(7),(30)) x(days)) p left join lateral (select t,equity from dnz_private.curve where t<=p.cutoff order by t desc limit 1) b on true),
'events',(select coalesce(jsonb_agg(jsonb_build_object('t',e.t,'type',e.kind,'id',e.kind||':'||e.entry_t::text,'pnl',e.pnl) order by e.t,e.kind),'[]') from (select * from (select entry_t t,entry_t,'open'::text kind,null::float8 pnl from dnz_private.trades union all select exit_t,entry_t,'close',pnl from dnz_private.trades union all select (w.position->>'time')::bigint,(w.position->>'time')::bigint,'open',null::float8 where w.position is not null) z order by t desc,kind limit 200) e)
) from dnz_private.wallet w where id=1
$$;
revoke all on function dnz_private.report_v5() from public,anon,authenticated;
grant execute on function dnz_private.report_v5() to service_role;


grant usage on schema dnz_eth to service_role;
grant select on dnz_eth.wallet,dnz_eth.trades,dnz_eth.curve,dnz_eth.candles to service_role;
create function dnz_eth.report_v5() returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object('market','ETHUSDT','initial',50,'equity',w.equity,'cash',w.cash,'pnl',w.equity-50,'fees',w.fees,'max_drawdown',w.max_drawdown,'halted',w.halted,'position',w.position,'seed_t',w.seed_t,'last_t',w.last_t,'observed',w.observed,'late',w.late,'votes',w.votes,'consensus',w.consensus,'updated_at',w.updated_at,'stale',w.last_t is null or extract(epoch from statement_timestamp())*1000-w.last_t-300000>=600000,'last_error',w.last_error,'price',(select c from dnz_eth.candles where t=w.last_t),'trade_count',(select count(*) from dnz_eth.trades),
'trades',(select coalesce(jsonb_agg(jsonb_build_object('entry_t',q.entry_t,'exit_t',q.exit_t,'entry',q.entry,'exit_price',q.exit_price,'qty',q.qty,'pnl',q.pnl,'reason',q.reason) order by q.exit_t desc),'[]') from (select * from dnz_eth.trades order by exit_t desc limit 100) q),
'curve',(select coalesce(jsonb_agg(jsonb_build_object('t',q.t,'equity',q.equity,'drawdown',q.drawdown) order by q.t),'[]') from (select * from dnz_eth.curve order by t desc limit 288) q),
'periods',(select jsonb_agg(jsonb_build_object('days',p.days,'from_t',coalesce(b.t,w.seed_t),'to_t',w.last_t,'complete',w.seed_t<=p.cutoff,'start_equity',coalesce(b.equity,50),'end_equity',w.equity,'pnl',w.equity-coalesce(b.equity,50),'return_pct',(w.equity/coalesce(b.equity,50)-1)*100,'closed',(select count(*) from dnz_eth.trades where exit_t>greatest(p.cutoff,w.seed_t))) order by p.days) from (select days,w.last_t-days::bigint*86400000 cutoff from (values(1),(7),(30)) x(days)) p left join lateral (select t,equity from dnz_eth.curve where t<=p.cutoff order by t desc limit 1) b on true),
'events',(select coalesce(jsonb_agg(jsonb_build_object('t',e.t,'type',e.kind,'id',e.kind||':'||e.entry_t::text,'pnl',e.pnl) order by e.t,e.kind),'[]') from (select * from (select entry_t t,entry_t,'open'::text kind,null::float8 pnl from dnz_eth.trades union all select exit_t,entry_t,'close',pnl from dnz_eth.trades union all select (w.position->>'time')::bigint,(w.position->>'time')::bigint,'open',null::float8 where w.position is not null) z order by t desc,kind limit 200) e)
) from dnz_eth.wallet w where id=1
$$;
revoke all on function dnz_eth.report_v5() from public,anon,authenticated;
grant execute on function dnz_eth.report_v5() to service_role;


grant usage on schema dnz_sol to service_role;
grant select on dnz_sol.wallet,dnz_sol.trades,dnz_sol.curve,dnz_sol.candles to service_role;
create function dnz_sol.report_v5() returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object('market','SOLUSDT','initial',50,'equity',w.equity,'cash',w.cash,'pnl',w.equity-50,'fees',w.fees,'max_drawdown',w.max_drawdown,'halted',w.halted,'position',w.position,'seed_t',w.seed_t,'last_t',w.last_t,'observed',w.observed,'late',w.late,'votes',w.votes,'consensus',w.consensus,'updated_at',w.updated_at,'stale',w.last_t is null or extract(epoch from statement_timestamp())*1000-w.last_t-300000>=600000,'last_error',w.last_error,'price',(select c from dnz_sol.candles where t=w.last_t),'trade_count',(select count(*) from dnz_sol.trades),
'trades',(select coalesce(jsonb_agg(jsonb_build_object('entry_t',q.entry_t,'exit_t',q.exit_t,'entry',q.entry,'exit_price',q.exit_price,'qty',q.qty,'pnl',q.pnl,'reason',q.reason) order by q.exit_t desc),'[]') from (select * from dnz_sol.trades order by exit_t desc limit 100) q),
'curve',(select coalesce(jsonb_agg(jsonb_build_object('t',q.t,'equity',q.equity,'drawdown',q.drawdown) order by q.t),'[]') from (select * from dnz_sol.curve order by t desc limit 288) q),
'periods',(select jsonb_agg(jsonb_build_object('days',p.days,'from_t',coalesce(b.t,w.seed_t),'to_t',w.last_t,'complete',w.seed_t<=p.cutoff,'start_equity',coalesce(b.equity,50),'end_equity',w.equity,'pnl',w.equity-coalesce(b.equity,50),'return_pct',(w.equity/coalesce(b.equity,50)-1)*100,'closed',(select count(*) from dnz_sol.trades where exit_t>greatest(p.cutoff,w.seed_t))) order by p.days) from (select days,w.last_t-days::bigint*86400000 cutoff from (values(1),(7),(30)) x(days)) p left join lateral (select t,equity from dnz_sol.curve where t<=p.cutoff order by t desc limit 1) b on true),
'events',(select coalesce(jsonb_agg(jsonb_build_object('t',e.t,'type',e.kind,'id',e.kind||':'||e.entry_t::text,'pnl',e.pnl) order by e.t,e.kind),'[]') from (select * from (select entry_t t,entry_t,'open'::text kind,null::float8 pnl from dnz_sol.trades union all select exit_t,entry_t,'close',pnl from dnz_sol.trades union all select (w.position->>'time')::bigint,(w.position->>'time')::bigint,'open',null::float8 where w.position is not null) z order by t desc,kind limit 200) e)
) from dnz_sol.wallet w where id=1
$$;
revoke all on function dnz_sol.report_v5() from public,anon,authenticated;
grant execute on function dnz_sol.report_v5() to service_role;


grant usage on schema dnz_bnb to service_role;
grant select on dnz_bnb.wallet,dnz_bnb.trades,dnz_bnb.curve,dnz_bnb.candles to service_role;
create function dnz_bnb.report_v5() returns jsonb language sql stable security invoker set search_path='' as $$
select jsonb_build_object('market','BNBUSDT','initial',50,'equity',w.equity,'cash',w.cash,'pnl',w.equity-50,'fees',w.fees,'max_drawdown',w.max_drawdown,'halted',w.halted,'position',w.position,'seed_t',w.seed_t,'last_t',w.last_t,'observed',w.observed,'late',w.late,'votes',w.votes,'consensus',w.consensus,'updated_at',w.updated_at,'stale',w.last_t is null or extract(epoch from statement_timestamp())*1000-w.last_t-300000>=600000,'last_error',w.last_error,'price',(select c from dnz_bnb.candles where t=w.last_t),'trade_count',(select count(*) from dnz_bnb.trades),
'trades',(select coalesce(jsonb_agg(jsonb_build_object('entry_t',q.entry_t,'exit_t',q.exit_t,'entry',q.entry,'exit_price',q.exit_price,'qty',q.qty,'pnl',q.pnl,'reason',q.reason) order by q.exit_t desc),'[]') from (select * from dnz_bnb.trades order by exit_t desc limit 100) q),
'curve',(select coalesce(jsonb_agg(jsonb_build_object('t',q.t,'equity',q.equity,'drawdown',q.drawdown) order by q.t),'[]') from (select * from dnz_bnb.curve order by t desc limit 288) q),
'periods',(select jsonb_agg(jsonb_build_object('days',p.days,'from_t',coalesce(b.t,w.seed_t),'to_t',w.last_t,'complete',w.seed_t<=p.cutoff,'start_equity',coalesce(b.equity,50),'end_equity',w.equity,'pnl',w.equity-coalesce(b.equity,50),'return_pct',(w.equity/coalesce(b.equity,50)-1)*100,'closed',(select count(*) from dnz_bnb.trades where exit_t>greatest(p.cutoff,w.seed_t))) order by p.days) from (select days,w.last_t-days::bigint*86400000 cutoff from (values(1),(7),(30)) x(days)) p left join lateral (select t,equity from dnz_bnb.curve where t<=p.cutoff order by t desc limit 1) b on true),
'events',(select coalesce(jsonb_agg(jsonb_build_object('t',e.t,'type',e.kind,'id',e.kind||':'||e.entry_t::text,'pnl',e.pnl) order by e.t,e.kind),'[]') from (select * from (select entry_t t,entry_t,'open'::text kind,null::float8 pnl from dnz_bnb.trades union all select exit_t,entry_t,'close',pnl from dnz_bnb.trades union all select (w.position->>'time')::bigint,(w.position->>'time')::bigint,'open',null::float8 where w.position is not null) z order by t desc,kind limit 200) e)
) from dnz_bnb.wallet w where id=1
$$;
revoke all on function dnz_bnb.report_v5() from public,anon,authenticated;
grant execute on function dnz_bnb.report_v5() to service_role;

create function public.dnz_paper_report_v5(access_token text) returns jsonb language plpgsql stable security invoker set search_path='' as $$
begin
if access_token is null or length(access_token)<>64 or not exists(select 1 from dnz_private.read_access where id=1 and token_hash=sha256(convert_to(access_token,'UTF8'))) then return null; end if;
return jsonb_build_object('version',5,'mode','independent paper portfolios; no real trades','markets',jsonb_build_array(dnz_private.report_v5(),dnz_eth.report_v5(),dnz_sol.report_v5(),dnz_bnb.report_v5()));
end$$;
revoke all on function public.dnz_paper_report_v5(text) from public,anon,authenticated;
grant execute on function public.dnz_paper_report_v5(text) to service_role;
