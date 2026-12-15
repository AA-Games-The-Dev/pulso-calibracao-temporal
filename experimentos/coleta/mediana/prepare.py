"""Prepara a variante de 99 notas em uma pasta nova, a partir do projeto da defesa."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import sys
import uuid
from zipfile import ZipFile

OUT = Path(__file__).resolve().parent
ROOT = OUT.parents[2]
NAME = "PulsoMediana"
MAPA = "html5game/charts/library/swing-wave-easy.json"
MAPA_SHA256 = "0a1befcaf7d54bbd63acc5de15caccb64e530116581bfbc60b8642a7b367ef86"

# O arquivo distribuído para os ensaios do navegador tem os mesmos bytes do mapa de novembro.
if not sys.stdout.isatty():
    sys.stdout.reconfigure(encoding="utf-8")
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("destino", type=Path, help="pasta nova para o projeto da variante")
PROJECT = parser.parse_args().destino.resolve()
source = ROOT / "gamemaker"
if PROJECT.is_relative_to(source) or PROJECT.is_relative_to(ROOT / "dados"):
    parser.error("A cópia deve ficar fora de gamemaker e dados.")
with ZipFile(ROOT / "dados/autosync/web_inputs.zip") as entradas:
    mapa = entradas.read(MAPA)
if hashlib.sha256(mapa).hexdigest() != MAPA_SHA256:
    parser.error("O mapa difere do que foi usado nas 12 partidas.")
notas = json.loads(mapa)["notes"]
if len(notas) != 99:
    parser.error("A partida requer 99 notas.")
PROJECT.mkdir(parents=True, exist_ok=False)
for pasta in ("datafiles", "fonts", "objects", "options", "rooms", "scripts", "sounds", "sprites"):
    shutil.copytree(source / pasta, PROJECT / pasta, ignore=shutil.ignore_patterns("*.wav"))
(PROJECT / "datafiles/charts/probe_easy.json").write_bytes(mapa)

# O metrônomo segue as 99 notas. A identificação do áudio é a do WAV gerado nesta execução.
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "experimentos"))
import gerar_audio as som

som.PROJETO = PROJECT
som.gravar("snd_song", round(69.12 * som.TAXA), [n["time"] for n in notas], som.pulso(880, 45))
som.gravar("snd_hit", som.AMOSTRAS_ACERTO, [0], som.pulso(1320, 80))
audio_hash = hashlib.sha256((PROJECT / "sounds/snd_song/snd_song.wav").read_bytes()).hexdigest()


def yy(path):
    return json.loads(re.sub(r',(\s*[}\]])', r'\1', path.read_text(encoding='utf-8-sig')))


def change(path, old, new):
    text = path.read_text(encoding='utf-8-sig')
    if text.count(old) != 1:
        raise ValueError(f'Marcador ausente ou repetido em {path.name}: {old[:65]}')
    path.write_text(text.replace(old, new, 1), encoding='utf-8')


yyp = yy(source / 'TCC auto calibration.yyp')
yyp['name'] = yyp['%Name'] = NAME
yyp['IncludedFiles'].append({'$GMIncludedFile': '', '%Name': 'probe_easy.json', 'CopyToMask': -1,
    'filePath': 'datafiles/charts', 'name': 'probe_easy.json', 'resourceType': 'GMIncludedFile', 'resourceVersion': '2.0'})
project_file = PROJECT / (NAME + '.yyp')
project_file.write_text(json.dumps(yyp, indent=2)+'\n', encoding='utf-8')
for name, changes in [('main', {'option_gameguid': str(uuid.uuid4())}),
                      ('windows', {'option_windows_display_name': NAME, 'option_windows_product_info': NAME})]:
    path = PROJECT / f'options/{name}/options_{name}.yy'
    value = yy(path); value.update(changes)
    path.write_text(json.dumps(value, indent=2)+'\n', encoding='utf-8')

path = PROJECT / 'sounds/snd_song/snd_song.yy'
value = yy(path); value.update(duration=69.12, sampleRate=44100)
path.write_text(json.dumps(value, indent=2)+'\n', encoding='utf-8')

runtime = PROJECT / 'scripts/scr_calibration_runtime/scr_calibration_runtime.gml'
with runtime.open('a', encoding='utf-8') as stream:
    stream.write('\n'+(OUT / 'transition_probe.gml').read_text(encoding='utf-8'))
text = runtime.read_text(encoding='utf-8')
text = text.replace('model_v8', 'model_v8_transition_probe_v2')
text = text.replace('snd_song_asset_2026_07_30', 'metronomo_99:'+audio_hash)
runtime.write_text(text, encoding='utf-8')

manager = PROJECT / 'objects/obj_gameplay_manager/Create_0.gml'
marker = 'calibration_acquisition_map = [];'
partition = '''// As notas da transição entram na pontuação, mas não na estimativa.
transition_partition = calibration_transition_partition_create(map, holdout_start_note_index,
    holdout_spawn_lead_ms, session_config.note_miss_timeout_ms,
    calibration_get_milestone_config().max_total_offset_ms, 200,
    holdout_onset_tolerance_ms, global.transition_probe_config.variant_enabled);
acquisition_end_note_index = transition_partition.acquisition_end_note_index;
if (transition_partition.enabled) {
    holdout_boundary_gap_ms = transition_partition.evidence_gap_ms;
    holdout_boundary_required_gap_ms = transition_partition.required_gap_ms;
    holdout_boundary_valid = transition_partition.valid;
}
calibration_acquisition_map = [];'''
change(manager, marker, partition)
change(manager, 'acquisition_i < holdout_start_note_index;', 'acquisition_i < acquisition_end_note_index;')
change(manager, '''            // Espera a ultima nota de aquisicao sair do runtime antes de congelar o holdout.
            holdout_acquisition_note_pending = false;
            with (obj_note) {
                if (manager_id == other.id && note_index < other.holdout_start_note_index && !has_judged) {
                    other.holdout_acquisition_note_pending = true;
                }
            }
''', '''            // Pesquisa, Auto viavel, revalidacao e perfis adaptativos fecham a aquisicao.
            // No jogo livre com offset fixo (inclusive Auto recusado pelo preflight),
            // esperar o acerto anterior encurtaria o tempo de leitura das notas finais.
            var holdout_requires_closed_acquisition = experiment_mode_active ||
                (auto_calibration_enabled &&
                    (calibration_state.preflight_passed || loaded_offset_revalidation_active ||
                        session_config.enable_legacy_unfingerprinted_profiles));
            holdout_acquisition_note_pending = false;
            if (holdout_requires_closed_acquisition) {
                with (obj_note) {
                    if (manager_id == other.id && note_index < other.acquisition_end_note_index && !has_judged) {
                        other.holdout_acquisition_note_pending = true;
                    }
                }
            }
''')
change(manager, '''    if (!calibration_state.preflight_passed) {
        calibration_state.last_update_text =
            "Auto bloqueado pelo preflight: "''', '''    // Uma nota de transicao nunca alimenta Coarse/Fine, mesmo se a lane parecer segura.
    if (!calibration_transition_accept_sample(transition_partition, sample_chart_time_ms, current_time_ms, song_time)) {
        calibration_experiment_log_write("transition_sample_rejected", {
            chart_id: chart_id, chart_time_ms: sample_chart_time_ms,
            song_time_ms: current_time_ms, freeze_deadline_ms: transition_partition.freeze_deadline_ms
        });
        return false;
    }
    if (!calibration_state.preflight_passed) {
        calibration_state.last_update_text =
            "Auto bloqueado pelo preflight: "''')
text = manager.read_text(encoding='utf-8')
context_start = text.index('build_match_report_context = function(')
insert_at = text.index('return {', context_start) + len('return {')
text = text[:insert_at] + '\n        transition_probe_partition: transition_partition,' + text[insert_at:]
manager.write_text(text, encoding='utf-8')
with manager.open('a', encoding='utf-8') as stream:
    stream.write('''
global.transition_probe_boot_us = get_timer();
matrix_debug_tools_write_json("transition_probe_preflight.json", {
    audio_default_group_id: audiogroup_default,
    audio_default_group_loaded: audio_group_is_loaded(audiogroup_default),
    audio_asset_playable: audio_sound_is_playable(song_state.sound_asset),
    audio_system_available: audio_system_is_available(),
    partition: transition_partition, chart_contract_valid: chart_contract_valid,
    preflight_passed: calibration_state.preflight_passed, preflight_reason: calibration_state.preflight_reason,
    density: calibration_density_context, total_notes: total_notes,
    holdout_lane_potential: holdout_potential_numeric_samples_by_lane,
    holdout_block_potential: holdout_potential_numeric_samples_by_block
});
''')
step = PROJECT / 'objects/obj_gameplay_manager/Step_0.gml'
change(step, 'sync_song_time();\njudgement_step_feedback', '''sync_song_time();
// Watchdog diagnostico: encerra uma falha de infraestrutura, sem aceitar evidencia.
if (get_timer() - global.transition_probe_boot_us > 15000000 && song_time < 1) {
    matrix_debug_tools_write_json("transition_probe_result.json", {
        diagnostic_failure: "song_clock_not_started", full_chart_completed: false,
        context: {auto_calibration: {preflight_passed: calibration_state.preflight_passed,
            complete: false, result_saved: false},
            diagnostics: {song_state: song_state, song_time_ms: song_time,
                default_group: audiogroup_default, default_loaded: audio_group_is_loaded(audiogroup_default),
                system_available: audio_system_is_available(), playable: audio_sound_is_playable(song_state.sound_asset)}},
        spawns: global.transition_probe_spawns
    });
    game_end();
    exit;
}
judgement_step_feedback''')

debug = PROJECT / 'scripts/scr_matrix_debug_tools/scr_matrix_debug_tools.gml'
text = debug.read_text(encoding='utf-8-sig')
start = text.index('    if (sequence_name == "gameplay_runtime_smoke") {')
end = text.index('\n    if (\n        sequence_name == "auto_calibration_known_bias_validation"', start)
text = text[:start]+'''    if (sequence_name == "gameplay_runtime_smoke") {
        // A partida recebe os tempos programados para o cenário.
        global.transition_probe_config = request_payload;
        global.transition_probe_spawns = [];
        global.chart_file = "charts/probe_easy.json";
        global.chart_mode = false;
        global.experiment_enabled = false;
        global.experiment_log_enabled = true;
        global.calibration_device_context_id = "transition_probe_output";
        global.calibration_presentation_context_id = "transition_probe_display";
        global.calibration_player_context_id = "transition_probe_fixture";
        global.calibration_input_context_id = "transition_probe_injected_trace";
        global.calibration_timing_context_id = "transition_probe_60fps";
        global.auto_offset_persistence_allowed = true;
        global.debug_info_enabled = false;
        global.human_bot_enabled = false;
        global.match_report_enabled = false;
        global.music_volume = 0;
        global.effects_volume = 0;
        global.offset_auto = 0;
        global.offset_auto_musica = 0;
        global.player_offset = 0;
        global.matrix_debug_gameplay_smoke = true;
        request_payload.enabled = true;
        global.matrix_debug_auto_validation_driver = request_payload;
        game_set_speed(60, gamespeed_fps);
        options_apply_calibration_method_flags("auto");
        room_goto(rm_music);
        return true;
    }
'''+text[end:]
start = text.index('function matrix_debug_tools_finish_gameplay_smoke(context) {')
end = text.index('/// @function matrix_debug_tools_array_contains_text', start)
text = text[:start]+'''function matrix_debug_tools_finish_gameplay_smoke(context) {
    var counts = context.judgement;
    var terminal_count = counts.Perfect + counts.Great + counts.Bad + counts.Miss;
    var full = context.total_notes == 99 && terminal_count == 99 && !context.result.failed;
    matrix_debug_tools_write_json("transition_probe_result.json", {
        schema: "transition-probe/1", case_id: global.transition_probe_config.case_id,
        request: global.transition_probe_config, full_chart_completed: full,
        not_human_data: true, context: context, spawns: global.transition_probe_spawns
    });
    global.matrix_debug_gameplay_smoke = false;
    global.matrix_debug_auto_validation_driver = {enabled: false};
    game_end();
}

'''+text[end:]
debug.write_text(text, encoding='utf-8')

note = PROJECT / 'objects/obj_note/Create_0.gml'
with note.open('a', encoding='utf-8') as stream:
    stream.write('''
// Coleta em memoria: serializacao e escrita somente depois do fim da partida.
if (variable_global_exists("transition_probe_spawns") && manager_id != noone) {
    array_push(global.transition_probe_spawns, {
        note_index: note_index, lane: target_lane, chart_time_ms: chart_time,
        target_time_ms: hit_time, spawn_song_time_ms: manager_id.song_time,
        actual_lead_ms: hit_time - manager_id.song_time, requested_lead_ms: manager_id.spawn_lead,
        offset_ms: applied_total_offset_ms, timeline_version: calibration_timeline_version,
        holdout: is_holdout_note
    });
}
''')

print(f"Projeto da série de 99 notas em {project_file}")
