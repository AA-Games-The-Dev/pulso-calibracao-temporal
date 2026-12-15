const assert = require('node:assert/strict');
const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');
const {setTimeout: sleep} = require('node:timers/promises');
const {createHash} = require('node:crypto');

// As rodadas 06 e 08 seguem a ordem que o jogo atribui à sessão.
// A 07 força uma pausa depois do início do áudio.
const builds = new Map([
    ['teclado', 'rhythm-pilot-b49be0b1b9e3825e9ac4-schedule1'],
    ['06', 'rhythm-pilot-1680f4fb21f187b31207-schedule1'],
    ['07', 'rhythm-pilot-592546f4d28218afad02-schedule1'],
    ['08', 'rhythm-pilot-592546f4d28218afad02-schedule1'],
]);
const [trial, build, destination] = process.argv.slice(2);
if (!builds.has(trial) || !build || !destination || process.argv.length !== 5) {
    console.error('node entrada.cjs <teclado|06|07|08> <pasta-do-build> <pasta-nova>');
    process.exit(1);
}

const keyboard = trial === 'teclado';
const fullSession = trial === '06' || trial === '08';
const plan = {
    bias_ms: 55,
    key_held_ms: 25,
    lanes: ['d', 'f', 'j', 'k'],
    // Os três campos são simulados na cópia local, sem participantes.
    mock_attestations: [
        'Sou adulto.',
        'Quero participar voluntariamente da pesquisa.',
        'Já me sinto familiarizado com as teclas e o jogo.',
    ],
};

const studyRoot = fs.realpathSync(build);
const identity = JSON.parse(fs.readFileSync(path.join(studyRoot, 'research-build.json'), 'utf8'));
assert.equal(identity.build_id, builds.get(trial), 'A compilação não corresponde à rodada.');
assert.equal(identity.audio_sha256, keyboard
    ? 'fd81952dc08aab7812646b911b76dc6be4a0f8c35c8b7bb849c39d36a2c6a532'
    : '66a1db17cd5f6ba1a83d7c0f1ec023c72729f1c21db0606a66c02ac8b69ad500');
assert.equal(identity.chart_sha256, keyboard
    ? '7a3c81d17079857015998d40300043ce0b9aa90385b4dd7cdc00cefc20b39f83'
    : '0a1befcaf7d54bbd63acc5de15caccb64e530116581bfbc60b8642a7b367ef86');
const chart = fs.readFileSync(path.join(studyRoot, 'html5game/charts',
    keyboard ? 'pilot_musical_chart_v1.json' : 'library/swing-wave-easy.json'));
assert.equal(createHash('sha256').update(chart).digest('hex'), identity.chart_sha256);
const {notes} = JSON.parse(chart);
assert.equal(notes.length, keyboard ? 88 : 99);
assert.ok(fs.statSync(path.join(studyRoot, 'index.html')).isFile());

const results = path.join(fs.realpathSync(path.dirname(destination)), path.basename(destination));
assert.ok(!fs.existsSync(results), 'A pasta de saída já existe.');
assert.ok(!results.startsWith(studyRoot + path.sep), 'A saída precisa ficar fora do pacote do jogo.');
const {chromium} = require('playwright');
fs.mkdirSync(results);

function save(name, value) {
    fs.writeFileSync(path.join(results, name), JSON.stringify(value, null, 2) + '\n', {flag: 'wx'});
}
const mime = {
    '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8',
    '.json': 'application/json', '.ogg': 'audio/ogg', '.mp3': 'audio/mpeg',
    '.png': 'image/png', '.ini': 'text/plain', '.wasm': 'application/wasm',
};
const server = http.createServer((req, res) => {
    if (!['GET', 'HEAD'].includes(req.method)) return res.writeHead(405).end();
    let relative;
    try {
        const url = new URL(req.url, 'http://127.0.0.1');
        relative = url.pathname === '/' ? '/index.html' : decodeURIComponent(url.pathname);
        if (relative.includes('\0')) return res.writeHead(400).end();
    } catch {
        return res.writeHead(400).end();
    }
    const file = path.resolve(studyRoot, '.' + relative);
    if (!file.startsWith(studyRoot + path.sep)) {
        res.writeHead(403).end();
        return;
    }
    const stat = fs.statSync(file, {throwIfNoEntry: false});
    if (!stat?.isFile()) {
        res.writeHead(404).end();
        return;
    }
    if (!fs.realpathSync(file).startsWith(studyRoot + path.sep)) return res.writeHead(403).end();
    res.writeHead(200, {
        'Content-Type': mime[path.extname(file)] ?? 'application/octet-stream',
        'Content-Length': stat.size,
        'Cache-Control': 'no-store',
    });
    if (req.method === 'HEAD') res.end();
    else fs.createReadStream(file).pipe(res);
});

async function instrumentAudio(page) {
    await page.addInitScript(observeTap => {
        const state = {track: null, starts: [], keys: []};
        window.qaBrowserKeys = state;
        if (observeTap) new MutationObserver(() => {
            const title = document.getElementById('rr-screen-title')?.textContent;
            if (title === 'Siga a marca visual' && state.tapStartWallMs === undefined) {
                state.tapStartWallMs = performance.now();
            }
        }).observe(document, {subtree: true, childList: true, characterData: true});
        const start = AudioBufferSourceNode.prototype.start;
        AudioBufferSourceNode.prototype.start = function(when = 0, offset = 0) {
            const result = start.apply(this, arguments);
            const duration = this.buffer?.duration ?? 0;
            if (duration >= 60 && duration <= 80) {
                const context = this.context;
                const origin = Math.max(context.currentTime, when) - offset;
                state.track = {context, origin};
                state.starts.push({
                    audio_duration_s: duration, context_origin_s: origin,
                    requested_start_s: when, source_offset_s: offset, wall_ms: performance.now(),
                });
            }
            return result;
        };
        document.addEventListener('keydown', event => {
            if (!state.track || !['KeyD', 'KeyF', 'KeyJ', 'KeyK'].includes(event.code)) return;
            state.keys.push({
                code: event.code, is_trusted: event.isTrusted, repeat: event.repeat,
                wall_ms: performance.now(), dom_event_timestamp_ms: event.timeStamp,
                audio_position_ms: (state.track.context.currentTime - state.track.origin) * 1000,
            });
        }, true);
    }, fullSession);
}

async function button(page, name) {
    await page.getByRole('button', {name, exact: true}).click();
}

async function enableStudy(page) {
    await button(page, 'Opções');
    await page.getByText('Pesquisa (opcional)', {exact: true}).click();
    await button(page, 'Iniciar pesquisa');
    for (const label of plan.mock_attestations) {
        await page.getByRole('checkbox', {name: label, exact: true}).check();
    }
    await button(page, 'Iniciar pesquisa');
    const first = page.getByRole('button', {name: 'Jogar', exact: true});
    await first.waitFor({state: 'visible'});
}

const labelsToMethods = new Map([
    ['Controle sem correção', 'control'],
    ['Ajuste manual', 'manual'],
    ['Toques visuais', 'tap_test'],
    ['Ajuste após a partida', 'fix_offset'],
    ['Auto durante a partida', 'auto'],
]);

async function assignedOrder(page) {
    await button(page, 'Opções');
    await page.getByText('Pesquisa (opcional)', {exact: true}).click();
    await button(page, 'Dados da sessão');
    await page.locator('.rr-plan li').first().waitFor();
    const assigned = (await page.locator('.rr-plan li').allTextContents()).map(label => labelsToMethods.get(label));
    assert.equal(assigned.length, 5);
    assert.deepEqual(new Set(assigned), new Set(labelsToMethods.values()));
    await button(page, 'Voltar ao menu');
    return assigned;
}

async function prepareMethod(page, method) {
    await button(page, 'Opções');
    await button(page, 'Zerar ajustes');
    await button(page, 'Opções');
    await page.getByLabel('Método de ajuste', {exact: true}).selectOption(method);
    if (method === 'manual') {
        await page.evaluate(() => { window.qaBrowserKeys.track = null; window.qaBrowserKeys.keys = []; });
        await button(page, 'Ouvir e ajustar');
        const slider = page.getByRole('slider', {name: 'Ajuste em milissegundos', exact: true});
        await page.waitForFunction(() => window.qaBrowserKeys.track !== null, {timeout: 15000});
        await slider.focus();
        await page.keyboard.press('PageUp');
        await page.keyboard.press('PageUp');
        await page.keyboard.press('ArrowRight');
        const selected = Number(await slider.inputValue());
        assert.equal(selected, 55);
        await page.waitForFunction(() => window.qaBrowserKeys.track !== null, {timeout: 15000});
        const preview = await sendNotes(page, notes.slice(0, 4));
        await page.screenshot({path: path.join(results, 'manual-preview.png')});
        await button(page, 'Aplicar e voltar ao menu');
        save('manual-preview.json', {selected_ms: selected, ...preview});
        console.log('Prévia e ajuste manual confirmados');
    } else if (method === 'tap_test') {
        await button(page, 'Calibrar por toques');
        await page.waitForFunction(() => Number.isFinite(window.qaBrowserKeys.tapStartWallMs));
        const hits = [];
        for (let index = 0; index < 30; index++) {
            const phase = 2500 + 500 * index + plan.bias_ms;
            const time = await page.evaluate(async dueMs => {
                const target = window.qaBrowserKeys.tapStartWallMs + dueMs;
                while (performance.now() < target) {
                    await new Promise(resolve => setTimeout(resolve, Math.min(30, Math.max(1, target - performance.now() - 3))));
                }
                return performance.now() - window.qaBrowserKeys.tapStartWallMs;
            }, phase);
            await page.keyboard.down('k');
            await sleep(plan.key_held_ms);
            await page.keyboard.up('k');
            hits.push({index, intended_ms: phase, before_dispatch_ms: time});
        }
        await page.screenshot({path: path.join(results, 'tap-preview.png')});
        await page.keyboard.down('Enter');
        await sleep(35);
        await page.keyboard.up('Enter');
        await page.getByRole('button', {name: 'Jogar', exact: true}).waitFor();
        save('tap-test.json', {hits, synthetic_reference: 'browser timestamp of visual prompt'});
        console.log('30 toques visuais confirmados com Enter');
    } else {
        await button(page, 'Salvar e voltar');
    }
}

async function play(page, method, label, last = false) {
    if (!fullSession) {
        await button(page, 'Opções');
        await page.getByLabel('Método de ajuste', {exact: true}).selectOption(method);
        await button(page, 'Salvar e voltar');
    }
    await page.evaluate(() => { window.qaBrowserKeys.track = null; window.qaBrowserKeys.keys = []; });
    await button(page, 'Jogar');
    await page.getByRole('heading', {name: keyboard ? 'Faixa 01' : 'Swing Wave', exact: true}).waitFor({state: 'visible'});
    await button(page, 'Jogar');
    await page.waitForFunction(() => window.qaBrowserKeys.track !== null, {timeout: 15000});
    if (trial === '07') return forceDelay(page);
    const trackBefore = await page.evaluate(() => window.qaBrowserKeys.starts.at(-1));
    console.log(method, 'duração do áudio em segundos', trackBefore.audio_duration_s);

    const performed = await sendNotes(page, notes);
    save(label + '-input.json', {track: trackBefore, ...performed});
    if (label === 'fix_collection') {
        await page.getByRole('button', {name: 'Aplicar sugestão', exact: true}).waitFor({timeout: 20000});
        await page.screenshot({path: path.join(results, label + '-resultado.png')});
        await button(page, 'Aplicar sugestão');
        console.log('Sugestão do Fix aceita após a partida de coleta');
        return;
    }
    await page.getByRole('heading', {name: 'Resultado da partida', exact: true}).waitFor({state: 'visible', timeout: 20000});
    await page.screenshot({path: path.join(results, label + '-resultado.png')});
    console.log(label, 'resultado');
    if (!last) await button(page, 'Voltar ao menu');
}

async function forceDelay(page) {
    await page.waitForFunction(() => {
        const {context, origin} = window.qaBrowserKeys.track;
        return context.currentTime - origin >= 1.6;
    }, {timeout: 8000});
    const timing = await page.evaluate(() => {
        const {context, origin} = window.qaBrowserKeys.track;
        const positionBefore = (context.currentTime - origin) * 1000;
        const start = performance.now();
        while (performance.now() - start < 275) { /* Pausa na aba do jogo. */ }
        return {wall_elapsed_ms: performance.now() - start, audio_before_ms: positionBefore,
                audio_after_ms: (context.currentTime - origin) * 1000};
    });
    save('forced-delay.json', timing);
    await page.getByRole('status').filter({hasText: 'O navegador ficou tempo demais'}).waitFor();
    await button(page, 'Opções');
    await page.getByText('Pesquisa (opcional)', {exact: true}).click();
}

async function sendNotes(page, sequence) {
    const scheduled = [];
    for (const [noteIndex, note] of sequence.entries()) {
        const target = note.time + plan.bias_ms;
        const beforeKeyMs = await page.evaluate(async ({targetMs, checkTrack}) => {
            const current = () => {
                if (checkTrack && !document.querySelector('.rr-playing,.rr-preview')) {
                    throw new Error('A partida saiu da pista antes do próximo toque.');
                }
                const {context, origin} = window.qaBrowserKeys.track;
                return (context.currentTime - origin) * 1000;
            };
            const deadline = performance.now() + 5000;
            let position = current();
            while (position < targetMs) {
                if (performance.now() > deadline) throw new Error('Relógio de áudio parou antes do toque');
                await new Promise(resolve => setTimeout(resolve, Math.min(30, Math.max(1, targetMs - position - 3))));
                position = current();
            }
            return position;
        }, {targetMs: target, checkTrack: fullSession});
        await page.keyboard.down(plan.lanes[note.lane]);
        await sleep(plan.key_held_ms);
        await page.keyboard.up(plan.lanes[note.lane]);
        scheduled.push({note_index: noteIndex, lane: note.lane, chart_ms: note.time, target_ms: target,
            audio_before_dispatch_ms: beforeKeyMs});
        if ((noteIndex + 1) % 24 === 0) console.log(noteIndex + 1, 'toques enviados');
    }
    const observed = await page.evaluate(() => ({
        keys: window.qaBrowserKeys.keys,
        starts: window.qaBrowserKeys.starts,
        audio_runtime: {
            sample_rate: window.qaBrowserKeys.track.context.sampleRate,
            state: window.qaBrowserKeys.track.context.state,
        },
    }));
    return {scheduled, ...observed};
}

async function savePartial(page) {
    try {
        await page.getByRole('button', {name: 'Opções', exact: true}).click({timeout: 1500});
        await page.getByText('Pesquisa (opcional)', {exact: true}).click({timeout: 1500});
        await page.getByRole('button', {name: 'Dados da sessão', exact: true}).click({timeout: 1500});
        const partialLink = page.getByRole('link', {name: 'Baixar dados da sessão', exact: true});
        await partialLink.waitFor({timeout: 2500});
        const transfer = page.waitForEvent('download', {timeout: 4000});
        await partialLink.click({timeout: 2500});
        await (await transfer).saveAs(path.join(results, 'export-parcial.json'));
    } catch (captureError) {
        save('falha-export-parcial.json', {message: captureError.message});
    }
}

async function run() {
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    const url = 'http://127.0.0.1:' + server.address().port + '/';
    const browser = await chromium.launch({channel: 'chrome', headless: true});
    let page;
    const browserLog = [];
    const audioRequests = [];
    try {
        page = await browser.newPage({acceptDownloads: true, viewport: {width: 1280, height: 720}});
        page.setDefaultTimeout(12000);
        page.on('pageerror', error => browserLog.push({type: 'pageerror', text: error.message}));
        page.on('console', msg => {
            if (['warning', 'error'].includes(msg.type())) browserLog.push({type: msg.type(), text: msg.text()});
        });
        if (!keyboard) page.on('response', response => {
            const urlPath = new URL(response.url()).pathname;
            if (urlPath.includes('/snd_library_swing_wave.') || urlPath.includes('/snd_song.')) {
                audioRequests.push({path: urlPath, status: response.status()});
            }
        });
        await instrumentAudio(page);
        save('ambiente.json', {chrome_version: browser.version(), playwright_version: require('playwright/package.json').version,
            node: process.version, platform: process.platform, build_identity: identity.build_id, origin: url, trial});
        await page.goto(url);
        await enableStudy(page);
        if (keyboard) {
            await play(page, 'control', 'control');
            await play(page, 'auto', 'auto', true);
        } else if (trial === '07') {
            await play(page, 'control');
        } else {
            const assigned = await assignedOrder(page);
            save('ordem_atribuida.json', assigned);
            console.log('Ordem', assigned.join(', '));
            for (const method of assigned) {
                await prepareMethod(page, method);
                if (method === 'fix_offset') await play(page, method, 'fix_collection');
                await play(page, method, method, method === assigned.at(-1));
            }
        }
        await button(page, 'Dados da sessão');
        const link = page.getByRole('link', {name: 'Baixar dados da sessão', exact: true});
        if (fullSession) {
            const firstURL = await link.getAttribute('href');
            await button(page, 'Encerrar participação e atualizar arquivo');
            await page.waitForFunction(previous => Array.from(document.querySelectorAll('a')).some(
                link => link.textContent.trim() === 'Baixar dados da sessão' && link.getAttribute('href') !== previous
            ), firstURL);
            await page.screenshot({path: path.join(results, 'dados.png'), fullPage: true});
        }
        const download = page.waitForEvent('download');
        await link.click();
        await (await download).saveAs(path.join(results, 'export-qa-local.json'));
        console.log('Arquivo da sessão salvo em', results);
    } catch (error) {
        if (page) {
            await page.screenshot({path: path.join(results, 'ultimo-estado.png')}).catch(() => {});
            fs.writeFileSync(path.join(results, 'ultimo-estado.txt'), await page.locator('body').innerText({timeout: 2000}).catch(() => ''));
            if (fullSession) await savePartial(page);
        }
        throw error;
    } finally {
        save('browser-log.json', browserLog);
        if (!keyboard) save('audio-requests.json', audioRequests);
        await browser.close();
    }
}

run().catch(error => { console.error(error); process.exitCode = 1; })
    .finally(() => server.close());
