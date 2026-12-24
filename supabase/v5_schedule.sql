select cron.schedule('dnz-paper-eth-5m','2-57/5 * * * *','select dnz_eth.sync();');
select cron.schedule('dnz-paper-sol-5m','3-58/5 * * * *','select dnz_sol.sync();');
select cron.schedule('dnz-paper-bnb-5m','4-59/5 * * * *','select dnz_bnb.sync();');