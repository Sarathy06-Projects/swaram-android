import { it, expect } from "vitest";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { buildDeepgramUploadConfig, grantDeepgramTemporaryToken } from "@/lib/deepgram/service";

// Explicit opt-in. Only use this with the public test corpus.
const dir = process.env.SWARAM_PUBLIC_SPEECH_DIR;
it.runIf(dir && process.env.SWARAM_RUN_LIVE === "yes")("records public corpus ASR results once", async () => {
  if (!dir) return;
  if (!process.env.DEEPGRAM_API_KEY) process.loadEnvFile(".env.local");
  const cases: { id:string; language:string }[] = JSON.parse(readFileSync(join(dir,"cases.json"),"utf8"));
  let seconds = 0;
  const inputs = cases.map(({id, language}) => {
    if (!/^[a-z-]+$/.test(id)) throw Error("Invalid case name");
    const path = join(dir,id+".json");
    if (existsSync(path)) throw Error("Use a fresh run directory. Never silently repeat paid work.");
    const audio = readFileSync(join(dir,id+".wav"));
    if (audio.toString("ascii",0,4)!=="RIFF" || audio.readUInt32LE(24)!==16000 ||
        audio.readUInt16LE(22)!==1 || audio.readUInt16LE(34)!==16 || audio.readUInt32LE(40)!==audio.length-44)
      throw Error("Expected canonical PCM16 mono WAV");
    seconds += Math.ceil((audio.length-44)/32000);
    const fixed = language === "ml";
    const config = buildDeepgramUploadConfig({recognitionMode:fixed?"fixed":"auto",
      language:fixed?language:"multi",preferredLanguageHints:fixed?[]:[language,"en"],autoPunctuation:true});
    return {audio,path,config,id};
  });
  expect(seconds).toBeLessThanOrEqual(180);
  for (const {audio,path,config,id} of inputs) {
    const grant = await grantDeepgramTemporaryToken();
    const start = Date.now();
    const res = await fetch(config.uploadUrl,{method:"POST",redirect:"error",
      headers:{Authorization:"Bearer "+grant.accessToken,"Content-Type":"audio/wav"},
      body:new Uint8Array(audio),signal:AbortSignal.timeout(60000)});
    const data = res.ok ? await res.json() : null;
    const ms = Date.now()-start;
    writeFileSync(path,JSON.stringify({data,ms,status:res.status,hints:config.languageHints}),{flag:"wx"});
    console.log(id,res.status,ms);
    if ([401,403,429].includes(res.status)) throw Error("Stopped on provider authorization or quota error");
  }
}, 300000);
