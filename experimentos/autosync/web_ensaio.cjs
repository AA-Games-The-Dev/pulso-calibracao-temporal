/* One reset, isolated normal PULSO v13 session. Adapted from the archived v12 ensaio.cjs. */
const assert = require("node:assert/strict");
const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const {createHash} = require("node:crypto");
const {gzipSync} = require("node:zlib");
const {setTimeout: sleep} = require("node:timers/promises");

const [studyArg, outputArg, method, delay] = process.argv.slice(2);
const bias = Number(delay);
assert.ok(["auto", "control"].includes(method) && [40,55,100].includes(bias));
const project = path.resolve(studyArg);
const dist = project;
const publicAudit = require("../../dados/autosync/web_publicacao.json");
const settings = require("./web_browser_plan.json");
const chart = require(path.join(dist, "html5game/charts/library/swing-wave-easy.json")).notes;
assert.equal(chart.length, 99);
const {chromium} = require("playwright");
const out = path.resolve(outputArg);
fs.mkdirSync(out, {recursive:false});
const sha = value => createHash("sha256").update(value).digest("hex");
for (const [name, hashes] of Object.entries(publicAudit.assets)) {
    assert.equal(sha(fs.readFileSync(path.join(dist, name))), hashes.v13, name);
}
assert.equal(sha(publicAudit.snapshot.content), publicAudit.snapshot.sha256);
const types = {".html":"text/html; charset=utf-8", ".js":"text/javascript", ".json":"application/json",
    ".ogg":"audio/ogg", ".mp3":"audio/mpeg", ".png":"image/png", ".ini":"text/plain",
    ".wasm":"application/wasm", ".pdf":"application/pdf"};
const witness = {method, bias, build:publicAudit.build, purpose:"software_qa_no_participants",
    started_utc:new Date().toISOString(), sent:[], keys:[], issues:[], blocked:[], snapshot_requests:0};
const server = http.createServer((req,res) => {
    if (!["GET","HEAD"].includes(req.method)) return res.writeHead(405).end();
    const pathname = decodeURIComponent(new URL(req.url,"http://localhost").pathname);
    if (pathname === "/chart-snapshot.js") {
        witness.snapshot_requests++;
        return res.writeHead(200, {"Content-Type":"text/javascript", "Cache-Control":"no-store"}).end(publicAudit.snapshot.content);
    }
    const file = path.resolve(dist, "." + (pathname === "/" ? "/index.html" : pathname));
    const stat = file.startsWith(dist+path.sep) && fs.statSync(file,{throwIfNoEntry:false});
    if (!stat?.isFile()) return res.writeHead(404).end();
    res.writeHead(200, {"Content-Type":types[path.extname(file)] ?? "application/octet-stream",
        "Content-Length":stat.size, "Cache-Control":"no-store"});
    if (req.method === "HEAD") return res.end();
    fs.createReadStream(file).pipe(res);
});
let browser, page;
const click = name => page.getByRole("button", {name, exact:true}).click();
const screen = state => page.locator(".rr-state-"+state).waitFor({state:"visible"});
async function instrumentation() {
    await page.addInitScript(() => {
        const qa = window.swQA = {keys:[], voice:null};
        const start = AudioBufferSourceNode.prototype.start;
        AudioBufferSourceNode.prototype.start = function(when=0, offset=0) {
            const result = start.apply(this,arguments);
            if (this.buffer?.duration >= 60) {
                qa.voice = {context:this.context, origin:Math.max(this.context.currentTime,when)-offset};
            }
            return result;
        };
        document.addEventListener("keydown", e => {
            if (qa.voice && ["KeyD","KeyF","KeyJ","KeyK"].includes(e.code)) {
                qa.keys.push({code:e.code, trusted:e.isTrusted, timestamp_ms:e.timeStamp,
                    audio_ms:(qa.voice.context.currentTime-qa.voice.origin)*1000});
            }
        },true);
    });
}
async function transfer() {
    const link = page.getByRole("link", {name:"Baixar dados da sessão",exact:true});
    await link.waitFor();
    const [record] = await Promise.all([page.waitForEvent("download"),link.click()]);
    const bytes = fs.readFileSync(await record.path());
    JSON.parse(bytes.toString("utf8"));
    fs.writeFileSync(path.join(out,"export.json.gz"),gzipSync(bytes));
    witness.original_export_sha256 = sha(bytes);
}
async function run() {
    await new Promise(resolve => server.listen(0,"127.0.0.1",resolve));
    const url = "http://127.0.0.1:"+server.address().port;
    browser = await chromium.launch({channel:"chrome",headless:true});
    witness.chrome = browser.version();
    const ctx = await browser.newContext({viewport:{width:1366,height:768},reducedMotion:"reduce",
        acceptDownloads:true, serviceWorkers:"block"});
    await ctx.route("**/*", route => {
        const req = route.request();
        const u = new URL(req.url());
        if ((u.origin===url || ["blob:","data:"].includes(u.protocol)) && ["HEAD","GET"].includes(req.method())) {
            return route.continue();
        }
        witness.blocked.push({method:req.method(),origin:u.origin, pathname:u.pathname});
        return route.abort();
    });
    page = await ctx.newPage();
    page.setDefaultTimeout(15000);
    page.on("pageerror",error=>witness.issues.push({type:"pageerror",message:error.message}));
    page.on("console",msg=> { if (["error","warning"].includes(msg.type())) witness.issues.push({type:msg.type(), message:msg.text()}); });
    page.on("response",r=> { if (r.status()>=400) witness.issues.push({type:"http",path:new URL(r.url()).pathname,status:r.status()}); });
    await instrumentation();
    assert.equal((await page.goto(url)).status(),200);
    await screen("menu");
    await click("Opções");
    await page.getByText("Pesquisa (opcional)",{exact:true}).click();
    await click("Iniciar pesquisa");
    for (const name of settings.mock_attestations) await page.getByRole("checkbox",{name,exact:true}).check();
    await click("Iniciar pesquisa");
    await screen("menu");
    await click("Opções");
    await page.getByLabel("Método de ajuste",{exact:true}).selectOption(method);
    await click("Salvar e voltar");
    await screen("menu");
    await click("Jogar");
    await screen("songs");
    await page.getByRole("heading",{name:"Swing Wave",exact:true}).waitFor();
    await page.evaluate(()=>{window.swQA.voice=null;window.swQA.keys=[];});
    await click("Jogar");
    await screen("playing");
    await page.waitForFunction(()=>!!window.swQA.voice);
    for (const [i, note] of chart.entries()) {
        const target = note.time+bias;
        const at = await page.evaluate(async targetMs => {
            const stop=performance.now()+7000;
            for (;;) {
                if (!document.querySelector(".rr-playing")) throw new Error("Pista fechada antes do último toque.");
                const {context,origin}=window.swQA.voice;
                const current=(context.currentTime-origin)*1000;
                if (current>=targetMs) return current;
                if (performance.now()>stop) throw new Error("Relógio de áudio interrompido.");
                await new Promise(r=>setTimeout(r,Math.min(25,Math.max(1,targetMs-current-3))));
            }
        },target);
        const key=settings.lanes[note.lane];
        await page.keyboard.down(key);
        witness.sent.push({i,lane:note.lane,t:note.time,requested:target,before:at});
        await sleep(settings.key_held_ms);
        await page.keyboard.up(key);
    }
    await page.getByRole("heading",{name:"Resultado da partida",exact:true}).waitFor({timeout:20000});
    await click("Dados da sessão");
    await screen("data");
    await transfer();
}
run().catch(async error => {
    witness.error=String(error.stack ?? error);
    process.exitCode=1;
    if (page) {
        witness.last_screen=await page.locator("body").innerText({timeout:1500}).catch(()=>"");
        try {
            if (await page.locator(".rr-playing").isVisible()) {await click("Voltar ao menu"); await screen("menu");}
            const data = page.getByRole("button",{name:"Dados da sessão",exact:true});
            if (!await data.isVisible()) {
                await click("Opções");
                await page.getByText("Pesquisa (opcional)",{exact:true}).click();
            }
            await data.click({timeout:2000});
            await transfer();
        } catch(failure) { witness.partial_export_error=String(failure); }
    }
}).finally(async()=>{
    if (page) witness.keys=await page.evaluate(()=>window.swQA?.keys ?? []).catch(()=>[]);
    witness.ended_utc=new Date().toISOString();
    fs.writeFileSync(path.join(out,"browser.json"),JSON.stringify(witness,null,2)+"\n");
    console.log(method,bias,witness.sent.length,witness.keys.length,witness.error ?? "Export saved");
    await browser?.close();
    server.close();
});
