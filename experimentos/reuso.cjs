const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const root = path.resolve(__dirname, '../gamemaker');
const planBytes = fs.readFileSync(path.join(__dirname, '../dados/reuso/plano.json'));
const plan = JSON.parse(planBytes);
const hash = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const sources = {};

function extract(file, begin, end) {
    const payload = fs.readFileSync(path.join(root, file));
    sources[file] = hash(payload);
    const text = payload.toString('utf8').replace(/\r\n/g, '\n');
    const start = text.indexOf(begin);
    assert.ok(start >= 0 && text.lastIndexOf(begin) === start, begin);
    const stop = text.indexOf(end, start + begin.length);
    assert.ok(stop > start, end);
    return text.slice(start, stop + end.length);
}

const manager = 'objects/obj_gameplay_manager/Create_0.gml';
const calibration = 'scripts/scr_calibration_runtime/scr_calibration_runtime.gml';
const judgement = 'scripts/scr_judgement_runtime/scr_judgement_runtime.gml';
const helpers = 'scripts/scr_runtime_helpers/scr_runtime_helpers.gml';

function functionFrom(file, name) {
    return extract(file, '\nfunction ' + name + '(', '\n}').slice(1);
}

function methodFrom(name) {
    return extract(manager, name + ' = function(', '\n};');
}

const selectedGml = [
    functionFrom(helpers, 'median_array'),
    functionFrom(calibration, 'match_report_calculate_timing_stats'),
    functionFrom(calibration, 'calibration_wilson_interval'),
    functionFrom(judgement, 'judgement_create_config'),
    functionFrom(judgement, 'judgement_resolve_result'),
    'var ' + extract(manager, 'judgement_config = judgement_create_config(', ');'),
    'var ' + extract(manager, 'session_config = {\n    score_fade_speed:', '\n};'),
    ...['validation_driver_build_lane_stats', 'build_holdout_block_stats',
        'evaluate_auto_calibration_holdout'].map(name => 'var ' + methodFrom(name)),
].join('\n\n') + '\n';
const executable = selectedGml.replace('count div 2', 'Math.floor(count / 2)')
    .replace('count mod 2', 'count % 2');
const scope = {
    abs: Math.abs, sqrt: Math.sqrt, min: Math.min, max: Math.max,
    clamp: (n, lo, hi) => Math.min(hi, Math.max(lo, n)),
    is_array: Array.isArray, is_undefined: value => value === undefined,
    array_create: (length, value) => Array(length).fill(value),
    array_length: value => value.length,
    array_push: (value, entry) => value.push(entry),
    array_copy: (target, at, src, start, count) => {
        for (let i = 0; i < count; i++) target[at + i] = src[start + i];
    },
    array_sort: (value, asc) => value.sort((a, b) => asc ? a - b : b - a),
};
vm.runInNewContext(executable, scope, {filename: 'regras-extraidas.js'});

const noteCount = plan.holdout_layout.blocks * plan.holdout_layout.notes_per_block;
assert.equal(noteCount, scope.session_config.holdout_note_count);
assert.equal(plan.holdout_layout.blocks, scope.session_config.holdout_temporal_block_count);
assert.equal(plan.holdout_layout.lanes, plan.holdout_layout.notes_per_block);
assert.equal(scope.session_config.holdout_gate_max_abs_median_ms, 25,
    'The threshold cases require the planned 25 ms limit.');
assert.equal(scope.session_config.holdout_gate_max_miss_rate_percent, 25);
assert.equal(plan.candidate_ms, 140);
assert.equal(plan.previous_ms, 0);

function evaluate(holdoutBiasMs, noise, omitted, options = {}) {
    const byLane = Array.from({length: plan.holdout_layout.lanes}, () => []);
    const byBlock = Array.from({length: plan.holdout_layout.blocks}, () => []);
    const diffs = [];
    const counts = {Perfect: 0, Great: 0, Bad: 0, Miss: 0};
    let automaticMisses = 0;
    for (let index = 0; index < noteCount; index++) {
        const residual = plan.candidate_ms - (holdoutBiasMs + noise[index]);
        const outcome = scope.judgement_resolve_result(scope.judgement_config, residual);
        if (omitted.includes(index) || outcome === undefined) {
            automaticMisses++;
            continue;
        }
        counts[outcome]++;
        diffs.push(residual);
        byLane[index % plan.holdout_layout.lanes].push(residual);
        byBlock[Math.floor(index / plan.holdout_layout.notes_per_block)].push(residual);
    }

    const frames = options.stepMs ?? Array(120).fill(plan.cadence_ms);
    Object.assign(scope, {
        validation_driver_enabled: false,
        human_bot_enabled: false,
        experiment_mode_active: false,
        holdout_timing_error_samples: diffs,
        holdout_timing_error_samples_by_lane: byLane,
        holdout_timing_error_samples_by_block: byBlock,
        holdout_manual_judgement_counts: counts,
        holdout_step_frame_ratios: frames.map(ms => ms / plan.cadence_ms),
        holdout_step_durations_ms: frames,
        holdout_automatic_miss_count: automaticMisses,
        holdout_note_count: noteCount,
        holdout_boundary_valid: true,
        holdout_boundary_gap_ms: 1600,
        holdout_boundary_required_gap_ms: 1260,
        holdout_timeline_mismatch_count: 0,
        holdout_snapshot_initialized: true,
        holdout_snapshot_music_offset_ms: options.snapshotMs ?? plan.candidate_ms,
        holdout_snapshot_live_offset_ms: 0,
        calibration_state: {
            initial_music_offset: plan.previous_ms,
            pending_offset: plan.candidate_ms,
            pending_offset_ready: true,
            complete: true,
            density_context: {auto_viable_full_range: true, association_gate_max_correction_ms: 300},
        },
        calibration_context_persistence_eligible: true,
        calibration_has_declared_device_context: true,
        calibration_has_declared_presentation_context: true,
        calibration_context_snapshot: {
            context_identity_source: 'synthetic',
            context_hardware_verified: false,
            calibration_context_contract_id: 'synthetic',
            device_context_id: 'synthetic-output',
            presentation_context_id: 'synthetic-presentation',
            player_context_id: 'synthetic',
        },
        loaded_offset_revalidation_active: false,
    });
    const result = scope.evaluate_auto_calibration_holdout();
    assert.equal(result.holdout_outcome_count, noteCount);
    return result;
}

const zeros = Array(noteCount).fill(0);
assert.equal(evaluate(140, zeros, []).passed, true);
assert.equal(evaluate(115, zeros, []).passed, true);
assert.equal(evaluate(114.9, zeros, []).reason, 'mediana_residual_acima_do_limite');
assert.equal(evaluate(140, zeros, [], {snapshotMs: 139}).reason,
    'holdout_nao_testou_o_candidato_persistente');
assert.equal(evaluate(140, zeros, [], {stepMs: [...Array(120).fill(plan.cadence_ms), 201]}).reason,
    'step_individual_acima_da_janela_de_julgamento');
assert.equal(evaluate(140, zeros, [0, 3, 6, 9, 12]).errors.includes('taxa_de_miss_acima_do_limite'), true);

let state = plan.seed;
function random() {
    state = (Math.imul(1664525, state) + 1013904223) >>> 0;
    return state / 2 ** 32;
}
const [low, high] = plan.noise_uniform_ms;
const summaries = plan.cases.map(scenario => ({
    case_id: scenario.id, holdout_bias_ms: scenario.holdout_bias_ms,
    followup_bias_ms: scenario.followup_bias_ms, passed: 0, refused: 0,
    better: 0, tied: 0, worse: 0, primary_reasons: {},
    followup_absolute_error_gate_ms: 0,
    followup_absolute_error_always_use_ms: 0,
}));
const rows = [];
for (let index = 0; index < plan.replications_per_case; index++) {
    const noise = Array.from({length: noteCount}, () => low + (high - low) * random());
    plan.cases.forEach((scenario, scenarioIndex) => {
        const gate = evaluate(scenario.holdout_bias_ms, noise, scenario.miss_indices);
        const result = summaries[scenarioIndex];
        const selectedMs = gate.passed ? plan.candidate_ms : plan.previous_ms;
        const gateError = Math.abs(selectedMs - scenario.followup_bias_ms);
        const unconditionalError = Math.abs(plan.candidate_ms - scenario.followup_bias_ms);
        result[gate.passed ? 'passed' : 'refused']++;
        result[gateError < unconditionalError ? 'better' : gateError > unconditionalError ? 'worse' : 'tied']++;
        result.primary_reasons[gate.reason] = (result.primary_reasons[gate.reason] ?? 0) + 1;
        result.followup_absolute_error_gate_ms += gateError / plan.replications_per_case;
        result.followup_absolute_error_always_use_ms += unconditionalError / plan.replications_per_case;
        rows.push({
            replication: index + 1, case_id: scenario.id, accepted: gate.passed,
            held_offset_ms: selectedMs, gate_error_ms: gateError, comparator_error_ms: unconditionalError,
            holdout_signed_median_ms: gate.signed_median_ms, counts: {
                numeric: gate.numeric_sample_count, input_miss: gate.input_miss_count,
                auto_miss: gate.automatic_miss_count,
            }, reasons: gate.errors,
        });
    });
}
for (const summary of summaries) {
    assert.equal(summary.better + summary.tied + summary.worse, plan.replications_per_case);
    for (const key of ['followup_absolute_error_gate_ms', 'followup_absolute_error_always_use_ms']) {
        summary[key] = Number(summary[key].toFixed(3));
    }
}
const raw = rows.map(row => JSON.stringify(row)).join('\n') + '\n';
const report = {
    schema: plan.schema, node_version: process.version, plan_sha256: hash(planBytes),
    gml_sha256: sources, selected_gml_sha256: hash(selectedGml), executable_sha256: hash(executable),
    checks: 6, selection: 'current normal-play holdout functions in Node with engine array primitives adapted',
    raw_rows: rows.length, raw_rows_sha256: hash(raw), cases: summaries,
};
// A cópia de distribuição precisa preservar as funções efetivamente usadas no ensaio.
const reference = JSON.parse(fs.readFileSync(path.join(__dirname, '../dados/reuso/resultados.json')));
for (const key of ['plan_sha256', 'selected_gml_sha256', 'executable_sha256', 'raw_rows_sha256', 'cases']) {
    assert.deepStrictEqual(report[key], reference[key], key);
}
const summaryJson = JSON.stringify(report, null, 2) + '\n';
const files = {
    'regras-extraidas.gml': selectedGml, 'regras-extraidas.js': executable,
    'repeticoes.jsonl': raw, 'resultados.json': summaryJson,
};
for (const [name, payload] of Object.entries(files)) {
    const dir = path.resolve(process.argv.slice(2).find(x => x !== '--verify') || 'saida/reuso');
    fs.mkdirSync(dir, {recursive: true});
    const output = path.join(dir, name);
    if (process.argv.includes('--verify')) {
        assert.equal(hash(fs.readFileSync(output)), hash(payload), name);
    } else {
        fs.writeFileSync(output, payload, {flag: 'wx'});
    }
}
console.table(summaries.map(({primary_reasons, ...summary}) => summary));

