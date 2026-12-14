/// @description Repositório de leitura, escrita e manipulação de charts.

#region Conversão E Normalização
/// @function chart_convert_json_value(value)
/// @description Normaliza valores retornados por json_parse, inclusive projetos legados.
/// @param {Any} value Valor retornado pelo parse.
/// @return {Any} Valor convertido para arrays/structs nativos quando necessário.
function chart_convert_json_value(value) {
    if (is_struct(value) || is_array(value)) {
        return value;
    }

    if (is_real(value)) {
        if (ds_exists(value, ds_type_map)) {
            var map_id = value;
            var struct_value = {};
            var key = ds_map_find_first(map_id);

            while (!is_undefined(key)) {
                struct_set(struct_value, key, chart_convert_json_value(ds_map_find_value(map_id, key)));
                key = ds_map_find_next(map_id, key);
            }

            ds_map_destroy(map_id);
            return struct_value;
        }

        if (ds_exists(value, ds_type_list)) {
            var list_id = value;
            var arr_value = [];
            var count = ds_list_size(list_id);

            for (var i = 0; i < count; i++) {
                array_push(arr_value, chart_convert_json_value(ds_list_find_value(list_id, i)));
            }

            ds_list_destroy(list_id);
            return arr_value;
        }
    }

    return value;
}

/// @function chart_create_empty_data()
/// @description Cria a struct padrão de chart usada pelo runtime.
/// @return {Struct} Struct de chart vazia.
function chart_create_empty_data() {
    return {
        notes: [],
        note_speed: undefined,
        receptor_y: undefined,
        nota_inicio: undefined,
        lane_count: undefined,
        bpm: undefined,
        source_note_count: 0,
        invalid_note_shape_count: 0,
        notes_were_monotonic: true
    };
}

/// @function chart_normalize_notes(note_source)
/// @description Converte diferentes formatos de nota para o array padrão [tempo, lane].
/// @param {Any} note_source Fonte de notas.
/// @return {Array<Array<Real>>} Array normalizado de notas.
function chart_normalize_notes(note_source) {
    var normalized = [];

    if (!is_array(note_source)) {
        return normalized;
    }

    for (var i = 0; i < array_length(note_source); i++) {
        var note = note_source[i];

        if (
            is_array(note) &&
            array_length(note) >= 2 &&
            is_real(note[0]) &&
            is_real(note[1])
        ) {
            array_push(normalized, [note[0], note[1]]);
            continue;
        }

        if (
            is_struct(note) &&
            struct_exists(note, "time") &&
            struct_exists(note, "lane") &&
            is_real(note.time) &&
            is_real(note.lane)
        ) {
            array_push(normalized, [note.time, note.lane]);
        }
    }

    return normalized;
}

/// @function chart_notes_are_monotonic(notes)
/// @description Confirma ordem crescente por tempo antes de qualquer ordenacao defensiva.
function chart_notes_are_monotonic(notes) {
    for (var i = 1; i < array_length(notes); i++) {
        if (notes[i][0] < notes[i - 1][0]) {
            return false;
        }
    }
    return true;
}
#endregion

#region Manipulação De Notas
/// @function chart_sort_notes_copy(notes)
/// @description Retorna uma cópia ordenada das notas pelo tempo.
/// @param {Array<Array<Real>>} notes Array de notas.
/// @return {Array<Array<Real>>} Cópia ordenada.
function chart_sort_notes_copy(notes) {
    var count = array_length(notes);
    var sorted = array_create(count, 0);

    for (var i = 0; i < count; ++i) {
        sorted[i] = notes[i];
    }

    for (var left = 0; left < count - 1; ++left) {
        var min_index = left;

        for (var right = left + 1; right < count; ++right) {
            if (
                sorted[right][0] < sorted[min_index][0] ||
                (
                    sorted[right][0] == sorted[min_index][0] &&
                    sorted[right][1] < sorted[min_index][1]
                )
            ) {
                min_index = right;
            }
        }

        if (min_index != left) {
            var tmp = sorted[left];
            sorted[left] = sorted[min_index];
            sorted[min_index] = tmp;
        }
    }

    return sorted;
}

/// @function chart_notes_add(notes, time_ms, lane)
/// @description Adiciona uma nota ao array de notas.
/// @param {Array<Array<Real>>} notes Array de notas.
/// @param {Real} time_ms Tempo em milissegundos.
/// @param {Real} lane Índice da lane.
/// @return {Real} Índice da nota adicionada.
function chart_notes_add(notes, time_ms, lane) {
    array_push(notes, [max(0, time_ms), max(0, lane)]);
    return array_length(notes) - 1;
}

/// @function chart_notes_delete_at(notes, index)
/// @description Remove uma nota do array pelo índice.
/// @param {Array<Array<Real>>} notes Array de notas.
/// @param {Real} index Índice a remover.
/// @return {Array<Array<Real>>} Novo array sem a nota removida.
function chart_notes_delete_at(notes, index) {
    if (index < 0 || index >= array_length(notes)) {
        return notes;
    }

    array_delete(notes, index, 1);
    return notes;
}

/// @function chart_build_note_list(notes, bpm, [division])
/// @description Gera a lista de notas em formato serializável com quantização opcional.
/// @param {Array<Array<Real>>} notes Array de notas.
/// @param {Real} bpm BPM usado para quantização.
/// @param {Real} [division] Divisão do beat para a grade.
/// @return {Array<Struct>} Lista de notas pronta para JSON.
function chart_build_note_list(notes, bpm, division = 8) {
    var result = [];
    var sorted_notes = chart_sort_notes_copy(notes);
    var beat_length = (bpm > 0) ? (60000 / bpm) : 0;
    var quant_step = (beat_length > 0 && division > 0) ? (beat_length / division) : 0;

    for (var i = 0; i < array_length(sorted_notes); ++i) {
        var note_data = sorted_notes[i];
        var quantized_time = note_data[0];

        if (quant_step > 0) {
            quantized_time = round(note_data[0] / quant_step) * quant_step;
            quantized_time = max(0, quantized_time);
        }

        array_push(result, {
            time: quantized_time,
            lane: note_data[1]
        });
    }

    return result;
}

/// @function chart_build_save_payload(notes, note_speed, receptor_y, nota_inicio, lane_count, bpm)
/// @description Cria a struct padrão de salvamento de chart.
/// @param {Array<Array<Real>>} notes Notas do chart.
/// @param {Real} note_speed Velocidade da nota.
/// @param {Real} receptor_y Posição Y do receptor.
/// @param {Real} nota_inicio Posição inicial da nota.
/// @param {Real} lane_count Quantidade de lanes.
/// @param {Real} bpm BPM do chart.
/// @return {Struct} Struct pronta para json_stringify.
function chart_build_save_payload(notes, note_speed, receptor_y, nota_inicio, lane_count, bpm) {
    return {
        note_speed: note_speed,
        receptor_y: receptor_y,
        nota_inicio: nota_inicio,
        lane_count: lane_count,
        bpm: bpm,
        notes: chart_build_note_list(notes, bpm, 8)
    };
}
#endregion

#region Leitura E Escrita
/// @function load_chart_from_json(chart_path)
/// @description Carrega um chart de um arquivo JSON.
/// @param {String} chart_path Caminho do arquivo.
/// @return {Struct|Undefined} Struct do chart ou undefined em falha.
function load_chart_from_json(chart_path) {
    if (!file_exists(chart_path)) {
        show_debug_message("[chart] Arquivo não encontrado: " + string(chart_path));
        return undefined;
    }

    var file = file_text_open_read(chart_path);
    if (file < 0) {
        show_debug_message("[chart] Não foi possível abrir: " + string(chart_path));
        return undefined;
    }

    var json_string = "";
    while (!file_text_eof(file)) {
        json_string += file_text_readln(file);
        if (!file_text_eof(file)) {
            json_string += "\n";
        }
    }
    file_text_close(file);

    var parsed = undefined;
    try {
        parsed = chart_convert_json_value(json_parse(json_string));
    } catch (exception) {
        show_debug_message("[chart] JSON invalido em " + string(chart_path) + ": " + string(exception.message));
        return undefined;
    }

    if (!is_struct(parsed)) {
        show_debug_message("[chart] Conteúdo inválido em " + string(chart_path));
        return undefined;
    }

    var result = chart_create_empty_data();

    if (struct_exists(parsed, "notes")) {
        result.source_note_count = is_array(parsed.notes) ? array_length(parsed.notes) : 0;
        result.notes = chart_normalize_notes(parsed.notes);
        result.invalid_note_shape_count = max(
            0,
            result.source_note_count - array_length(result.notes)
        );
        result.notes_were_monotonic = chart_notes_are_monotonic(result.notes);
        // O runtime recebe uma ordem deterministica, mas a coleta ainda bloqueia
        // fontes fora de ordem para que a particao aquisicao/holdout seja auditavel.
        result.notes = chart_sort_notes_copy(result.notes);
    }
    if (struct_exists(parsed, "note_speed")) {
        result.note_speed = parsed.note_speed;
    }
    if (struct_exists(parsed, "receptor_y")) {
        result.receptor_y = parsed.receptor_y;
    }
    if (struct_exists(parsed, "nota_inicio")) {
        result.nota_inicio = parsed.nota_inicio;
    }
    if (struct_exists(parsed, "lane_count")) {
        result.lane_count = parsed.lane_count;
    }
    if (struct_exists(parsed, "bpm")) {
        result.bpm = parsed.bpm;
    }

    return result;
}

/// @function chart_save_to_json(chart_path, chart_payload)
/// @description Salva uma struct de chart em um arquivo JSON.
/// @param {String} chart_path Caminho de destino.
/// @param {Struct} chart_payload Struct de chart.
/// @return {Bool} true em sucesso.
function chart_save_to_json(chart_path, chart_payload) {
    var dir_path = filename_path(chart_path);
    if (string_length(dir_path) > 0 && !directory_exists(dir_path)) {
        directory_create(dir_path);
    }

    var file = file_text_open_write(chart_path);
    if (file < 0) {
        show_debug_message("[chart] Falha ao salvar em " + string(chart_path));
        return false;
    }

    var json_string = json_stringify(chart_payload);
    file_text_write_string(file, json_string);
    file_text_writeln(file);
    file_text_close(file);

    show_debug_message("[chart] Chart salvo em " + string(chart_path));
    return true;
}
#endregion
