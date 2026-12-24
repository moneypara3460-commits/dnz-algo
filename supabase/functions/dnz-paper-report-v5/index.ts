Deno.serve(async (req: Request) => {
  const headers = {"content-type":"application/json; charset=utf-8","cache-control":"no-store","x-content-type-options":"nosniff"};
  const reply = (data: unknown, status=200) => new Response(JSON.stringify(data), {status,headers});
  if (req.method !== "GET") return reply({error:"Method not allowed"},405);
  const token=req.headers.get("x-dnz-access")??"";
  if (!/^[0-9a-f]{64}$/.test(token)) return reply({error:"Unauthorized"},401);
  try {
    const secret=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const url=Deno.env.get("SUPABASE_URL");
    if (!secret || !url) return reply({error:"Backend unavailable"},503);
    const r=await fetch(url+"/rest/v1/rpc/dnz_paper_report_v5",{method:"POST",headers:{apikey:secret,Authorization:"Bearer "+secret,"content-type":"application/json"},body:JSON.stringify({access_token:token}),signal:AbortSignal.timeout(10000)});
    if (!r.ok) return reply({error:"Report unavailable"},503);
    const data=await r.json();
    if (!data) return reply({error:"Unauthorized"},401);
    return reply(data);
  } catch { return reply({error:"Report unavailable"},503); }
});
