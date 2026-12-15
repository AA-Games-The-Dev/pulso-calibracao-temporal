"""Confere os pedidos e as partidas da série de 99 notas."""
import configparser
import json
import math
from pathlib import Path
import sys
from zipfile import ZipFile

OUT = Path(__file__).resolve().parent


def check_case(result, request, rows, settings, before=None, after=None):
    errors = []
    def need(condition, name):
        if not condition:
            errors.append(name)
    def near(a, b, tolerance=0.001):
        return isinstance(a, (int, float)) and isinstance(b, (int, float)) and math.isfinite(a) and abs(a-b) <= tolerance
    need(not result.get('diagnostic_failure'), 'diagnostic_failure')
    need(result.get('not_human_data') is True, 'technical_fixture_not_identified')
    need(result.get('full_chart_completed') is True, 'full_chart_not_completed')
    context = result.get('context', {})
    auto = context.get('auto_calibration', {})
    partition = context.get('transition_probe_partition', {})
    spawns = result.get('spawns', [])
    need(context.get('total_notes') == 99, 'wrong_total_notes')
    need(sum(context.get('judgement', {}).values()) == 99, 'judgement_count_not_conserved')
    need(sorted(s.get('note_index', -1) for s in spawns) == list(range(99)), 'spawn_indices_not_conserved')
    need(partition.get('holdout_start_note_index') == 83, 'holdout_start_changed')
    need(partition.get('physical_gap_ms') == 707, 'physical_chart_gap_changed')
    need(partition.get('acquisition_end_note_index') == (80 if request['variant_enabled'] else 83), 'acquisition_partition_wrong')
    accepted = [r for r in rows if r.get('event') == 'auto_calibration_sample' and r.get('accepted') is True]
    if request['variant_enabled']:
        need(auto.get('preflight_passed') is True, 'variant_preflight_failed')
        for sample in accepted:
            need(sample.get('density_anchor_time_ms', math.inf) <= partition.get('last_acquisition_chart_ms', -1), 'transition_or_holdout_used_for_estimation')
            need(sample.get('song_time_ms', math.inf) < partition.get('freeze_deadline_ms', -1), 'late_estimation_sample')
    else:
        need(auto.get('preflight_passed') is False, 'baseline_preflight_unexpected')
        need(auto.get('preflight_reason') == 'fronteira_holdout_sem_intervalo_suficiente', 'baseline_rejection_reason_changed')
        need(not accepted, 'baseline_accepted_estimation_sample')
    counts = {name: sum(r.get('event') == name for r in rows) for name in ['match_start', 'match_end', 'match_abort', 'holdout_frozen']}
    need(counts == {'match_start':1,'match_end':1,'match_abort':0,'holdout_frozen':1}, 'log_boundaries_wrong')
    need(all(r.get('schema_version') == 4 and r.get('run_id') == request['run_id'] and r.get('case_id') == request['case_id'] for r in rows), 'log_identity_mismatch')
    need(len({r.get('match_runtime_id') for r in rows}) == 1, 'runtime_identity_mismatch')
    model_prefix = 'model_v8_transition_probe_v' + str(request.get('prototype_revision', 1)) + '|'
    need(all(r.get('experiment', {}).get('calibration_context_contract_id', '').startswith(model_prefix) for r in rows), 'wrong_context_model')
    judgements = [r for r in rows if r.get('event') == 'judgement']
    need(sorted(r.get('note_index', -1) for r in judgements) == list(range(99)), 'terminal_judgements_not_unique')
    for row in judgements:
        need(near(row.get('input_event_lateness_ms'), row.get('runtime_song_time_ms', math.inf)-row.get('input_event_time_ms', -math.inf)), 'input_clock_domains_not_reconciled')
    driver = context.get('validation_driver', {})
    need(driver.get('wrong_note_mismatch_count') == 0 and driver.get('association_mismatch_count') == 0, 'wrong_note_association')
    need(driver.get('maximum_unforced_step_duration_ms', math.inf) <= 200, 'unprespecified_step_over_200ms')
    need(driver.get('maximum_input_event_lateness_ms', math.inf) <= 200, 'unprespecified_lateness_over_200ms')
    frozen = next((r for r in rows if r.get('event') == 'holdout_frozen'), {})
    validation_spawns = [s for s in spawns if s.get('holdout')]
    need(len(validation_spawns) == 16, 'wrong_holdout_size')
    for spawn in validation_spawns:
        need(spawn.get('timeline_version') == frozen.get('timeline_version'), 'snapshot_timeline_changed')
        need(near(spawn.get('offset_ms'), frozen.get('total_offset_ms')), 'snapshot_offset_changed')
    if request.get('forced_holdout_hitch_frames', 0):
        need(driver.get('forced_holdout_hitches_applied') == 1 and driver.get('forced_step_count') == 1, 'forced_hitch_not_observed_once')
        need(240 <= driver.get('maximum_forced_step_duration_ms', 0) <= 310, 'forced_hitch_outside_declared_range')
    else:
        need(driver.get('forced_step_count') == 0, 'unexpected_forced_hitch')
        need(all(s.get('actual_lead_ms', -1) >= s.get('requested_lead_ms', math.inf)-225 for s in validation_spawns), 'holdout_lost_reading_time_beyond_step_budget')
    holdout = auto.get('holdout_validation', {})
    expected_persist = request['expected_outcome'] == 'persist'
    need(auto.get('result_saved') is expected_persist, 'persistence_decision_wrong')
    if expected_persist:
        need(auto.get('complete') is True and auto.get('sample_count', 0) >= 32, 'fine_candidate_incomplete')
        need(holdout.get('passed') is True and holdout.get('errors') == [], 'holdout_gate_failed')
        need(near(holdout.get('holdout_tested_music_component_ms'), holdout.get('candidate_offset_ms'), 0.5), 'candidate_not_tested_exactly')
        need(near(auto.get('last_applied_offset_ms'), request['expected_correction_ms'], request['truth_tolerance_ms']), 'correction_wrong_sign_or_value')
        section = 'chart_' + context.get('chart_id', '')
        need(settings.has_section(section), 'saved_chart_section_missing')
        if settings.has_section(section):
            stored = float(settings[section]['offset_auto_musica'].strip('"'))
            need(near(stored, auto.get('last_applied_offset_ms'), 0.001), 'ini_does_not_match_applied_candidate')
    else:
        need(holdout.get('passed') is (request['expected_outcome'] == 'reject_persistence'), 'rejected_case_gate_decision_wrong')
        need(near(context.get('final_state', {}).get('offset_auto_musica_ms'), 0), 'rejected_candidate_leaked')
        if request['expected_outcome'] == 'reject_persistence':
            need(auto.get('persistence_error') == 'ini_write_verification_failed_rollback_ok', 'persistence_rollback_not_confirmed')
            section = 'chart_' + context.get('chart_id', '')
            if settings.has_section(section):
                need(near(float(settings[section]['offset_auto_musica'].strip('"')), 0), 'rollback_not_written_to_ini')
    if 'expected_errors_exact' in request:
        need(sorted(holdout.get('errors', [])) == sorted(request['expected_errors_exact']), 'holdout_error_set_not_exact')
        need(holdout.get('reason') == request['expected_error'], 'holdout_primary_reason_not_exact')
    if request.get('acquisition_miss_phase') == 79:
        need(driver.get('planned_miss_count') == 1 and context.get('judgement', {}).get('Miss') == 1, 'last_acquisition_miss_not_observed_once')
    log_status = context.get('experiment_log', {})
    need(log_status.get('match_start_flush_ok') is True and log_status.get('match_end_flush_ok') is True and log_status.get('boundary_flush_ok') is True, 'log_flush_not_confirmed')
    if before is not None and after is not None:
        need(before.get('sources_sha256') == after.get('sources_sha256'), 'sources_changed_during_run')
        need(before.get('toolchain') == after.get('toolchain'), 'toolchain_changed_during_run')
        need(bool(after.get('compiled_payloads')), 'compiled_payload_identity_missing')
    return {'case_id':request['case_id'], 'passed':not errors, 'errors':sorted(set(errors)),
        'accepted_estimation_samples':len(accepted), 'persisted':auto.get('result_saved'),
        'applied_offset_ms':auto.get('last_applied_offset_ms'),
        'min_holdout_lead_ms':min((s['actual_lead_ms'] for s in validation_spawns), default=None),
        'max_unforced_step_ms':driver.get('maximum_unforced_step_duration_ms'),
        'max_lateness_ms':driver.get('maximum_input_event_lateness_ms'),
        'full_source_snapshots_present':before is not None and after is not None}


def load_case(directory):
    def read(name):
        return json.loads((directory/name).read_text(encoding='utf-8-sig'))
    settings = configparser.ConfigParser(interpolation=None, strict=False)
    settings.read(directory/'settings.ini', encoding='utf-8-sig')
    args = [read('transition_probe_result.json'), read('request.json'),
            [json.loads(s) for s in (directory/'experiment_log.jsonl').read_text(encoding='utf-8-sig').splitlines() if s.strip()], settings]
    args += [read(name) if (directory/name).exists() else None for name in ['sources-before.json','sources-after.json']]
    return args


def conferir_pedidos(pedidos):
    dados = OUT.parents[2] / 'dados/mediana'
    matriz = json.loads((dados / 'frozen_matrix_r2.json').read_bytes())
    ordem = [nome + '-' + matriz['tag'] for nome in matriz['cases']]
    if len(ordem) != 12 or [p['case_id'] for p in pedidos] != ordem:
        raise ValueError('A ordem dos cenários mudou.')
    with ZipFile(dados / 'logs.zip') as logs:
        for pedido in pedidos:
            nome = pedido['case_id']
            if pedido != json.loads(logs.read(nome + '/request.json')):
                raise ValueError(f'Parâmetros diferentes em {nome}.')
    print('Os 12 pedidos coincidem com os da coleta de novembro.')


if __name__ == '__main__':
    if sys.argv[1:] == ['--conferir']:
        conferir_pedidos(json.load(sys.stdin))
        raise SystemExit(0)
    directory = Path(sys.argv[1]).resolve(strict=True)
    result = check_case(*load_case(directory))
    target = directory/'audit.json'
    with target.open('x', encoding='utf-8') as stream:
        json.dump(result, stream, indent=2)
        stream.write('\n')
    print(json.dumps(result))
    raise SystemExit(0 if result['passed'] else 1)
