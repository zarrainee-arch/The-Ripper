
class_name TransitionModel # Class untuk mengatur probabilitas perpindahan state
extends RefCounted # Class ini tidak perlu menjadi node Godot

const UB = preload("res://scripts/bayes_belief/uncertainty_belief1.gd") # Memanggil modul UncertaintyBelief

const ERROR_INVALID_MAPPING := "INVALID_MAPPING" # Error jika pemetaan tidak valid
const ERROR_INVALID_TRANSITION := "INVALID_TRANSITION" # Error jika transisi tidak valid
const ERROR_EMPTY_ACTIONS := "EMPTY_ACTIONS" # Error jika daftar aksi kosong
const ERROR_INVALID_PROBABILITY := "INVALID_PROBABILITY" # Error jika probabilitas tidak valid
const ERROR_INVALID_PROBABILITY_SUM := "INVALID_PROBABILITY_SUM" # Error jika total probabilitas salah
const ERROR_INVALID_TOLERANCE := "INVALID_TOLERANCE" # Error jika toleransi tidak valid
const ERROR_INVALID_PARAMS := "INVALID_PARAMS" # Error jika parameter tidak valid
const ERROR_INVALID_STATE := "INVALID_STATE" # Error jika state tidak dikenal
const ERROR_INVALID_ACTION := "INVALID_ACTION" # Error jika aksi tidak dikenal
const ERROR_INVALID_BELIEF_RECORD := "INVALID_BELIEF_RECORD" # Error jika data belief tidak valid
const ERROR_UNKNOWN_HYPOTHESIS := "UNKNOWN_HYPOTHESIS" # Error jika hipotesis tidak dikenal

const PARAM_KEYS := [ # Daftar parameter yang wajib tersedia
	"initial_states", # Daftar state awal
	"state_ids", # Daftar seluruh state
	"actions_by_state", # Daftar aksi pada setiap state
	"terminal_states", # Daftar state akhir
	"transition_spec" # Aturan perpindahan state
] # Selesai daftar parameter


# RESULT HELPERS
static func _success(data: Dictionary) -> Dictionary: # Membuat hasil yang berhasil
	return { # Kembalikan data keberhasilan
		"valid": true, # Tandai hasil valid
		"errors": [], # Tidak ada error
		"data": data.duplicate(true) # Salin data hasil
	} # Selesai membuat hasil


static func _failure(error_code: String) -> Dictionary: # Membuat hasil yang gagal
	return { # Kembalikan data kegagalan
		"valid": false, # Tandai hasil tidak valid
		"errors": [error_code], # Simpan kode error
		"data": {} # Kosongkan data hasil
	} # Selesai membuat hasil


static func _is_numeric(value: Variant) -> bool: # Memeriksa apakah nilai berupa angka
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT # Terima integer atau float


static func _is_finite_number(value: Variant) -> bool: # Memeriksa angka yang valid
	return _is_numeric(value) and is_finite(float(value)) # Tolak NaN dan infinity


static func _valid_tolerance(value: Variant) -> bool: # Memeriksa nilai toleransi
	return _is_finite_number(value) and float(value) >= 0.0 # Toleransi tidak boleh negatif


static func _valid_id(value: Variant) -> bool: # Memeriksa ID berupa teks
	return typeof(value) == TYPE_STRING and not str(value).is_empty() # ID tidak boleh kosong


# PARAMS VALIDATION
static func validate_params(params: Variant) -> Dictionary: # Memeriksa parameter model transisi
	if typeof(params) != TYPE_DICTIONARY: # Cek apakah parameter berupa Dictionary
		return _failure(ERROR_INVALID_PARAMS) # Tolak jika format salah

	var source: Dictionary = params # Simpan parameter

	if source.size() != PARAM_KEYS.size(): # Cek jumlah parameter
		return _failure(ERROR_INVALID_PARAMS) # Tolak jika jumlah tidak sesuai

	for key in PARAM_KEYS: # Periksa setiap parameter wajib
		if not source.has(key): # Cek apakah parameter tersedia
			return _failure(ERROR_INVALID_PARAMS) # Tolak jika ada yang hilang

	if typeof(source["initial_states"]) != TYPE_ARRAY: # Cek format state awal
		return _failure(ERROR_INVALID_PARAMS) # Tolak jika format salah

	if typeof(source["state_ids"]) != TYPE_ARRAY: # Cek format daftar state
		return _failure(ERROR_INVALID_PARAMS) # Tolak jika format salah

	if typeof(source["actions_by_state"]) != TYPE_DICTIONARY: # Cek format daftar aksi
		return _failure(ERROR_INVALID_PARAMS) # Tolak jika format salah

	if typeof(source["terminal_states"]) != TYPE_ARRAY: # Cek format state akhir
		return _failure(ERROR_INVALID_PARAMS) # Tolak jika format salah

	if typeof(source["transition_spec"]) != TYPE_DICTIONARY: # Cek format aturan transisi
		return _failure(ERROR_INVALID_PARAMS) # Tolak jika format salah

	var state_ids: Array = source["state_ids"] # Ambil daftar state
	var initial_states: Array = source["initial_states"] # Ambil daftar state awal
	var terminal_states: Array = source["terminal_states"] # Ambil daftar state akhir
	var actions_by_state: Dictionary = source["actions_by_state"] # Ambil daftar aksi
	var transition_spec: Dictionary = source["transition_spec"] # Ambil aturan transisi

	if state_ids.is_empty() or initial_states.is_empty(): # Cek daftar state kosong
		return _failure(ERROR_INVALID_PARAMS) # Tolak jika daftar kosong

	var state_set := {} # Menyimpan state yang sudah diperiksa

	for state in state_ids: # Periksa setiap state
		if not _valid_id(state) or state_set.has(state): # Cek ID kosong atau duplikat
			return _failure(ERROR_INVALID_PARAMS) # Tolak state yang salah
		state_set[state] = true # Tandai state sudah diperiksa

	for state in initial_states: # Periksa setiap state awal
		if not state_set.has(state): # Cek apakah state awal terdaftar
			return _failure(ERROR_INVALID_STATE) # Tolak state yang tidak dikenal

	var terminal_set := {} # Menyimpan state akhir yang sudah diperiksa

	for state in terminal_states: # Periksa setiap state akhir
		if not state_set.has(state) or terminal_set.has(state): # Cek state tidak dikenal atau duplikat
			return _failure(ERROR_INVALID_STATE) # Tolak state yang salah
		terminal_set[state] = true # Tandai state akhir sudah diperiksa

	if actions_by_state.size() != state_ids.size(): # Cek jumlah daftar aksi
		return _failure(ERROR_INVALID_PARAMS) # Tolak jumlah yang tidak sesuai

	for state in state_ids: # Periksa daftar aksi setiap state
		if not actions_by_state.has(state): # Cek apakah state memiliki daftar aksi
			return _failure(ERROR_INVALID_PARAMS) # Tolak jika tidak tersedia

		var actions = actions_by_state[state] # Ambil daftar aksi

		if typeof(actions) != TYPE_ARRAY: # Cek format daftar aksi
			return _failure(ERROR_INVALID_ACTION) # Tolak jika format salah

		var seen_actions := {} # Menyimpan aksi yang sudah diperiksa

		for action in actions: # Periksa setiap aksi
			if not _valid_id(action) or seen_actions.has(action): # Cek ID kosong atau duplikat
				return _failure(ERROR_INVALID_ACTION) # Tolak aksi yang salah
			seen_actions[action] = true # Tandai aksi sudah diperiksa

		if terminal_set.has(state) and not actions.is_empty(): # Cek aksi pada state akhir
			return _failure(ERROR_INVALID_ACTION) # State akhir tidak boleh punya aksi

	return _success({ # Kembalikan hasil validasi
		"params": source.duplicate(true) # Salin parameter yang sudah diperiksa
	}) # Selesai validasi parameter


# TRANSITION VALIDATION
static func validate_transitions(
	state: String, # State saat ini
	action: String, # Aksi yang dilakukan
	params: Dictionary, # Parameter model transisi
	probability_tolerance: float # Batas toleransi probabilitas
) -> Dictionary:
	if not _valid_tolerance(probability_tolerance): # Cek toleransi
		return _failure(ERROR_INVALID_TOLERANCE) # Tolak toleransi yang salah

	var params_result := validate_params(params) # Periksa parameter model

	if not params_result["valid"]: # Cek hasil validasi parameter
		return params_result # Kembalikan error jika gagal

	var clean_params: Dictionary = params_result["data"]["params"] # Ambil parameter yang sudah valid

	var state_ids: Array = clean_params["state_ids"] # Ambil daftar state
	var terminal_states: Array = clean_params["terminal_states"] # Ambil state akhir
	var actions_by_state: Dictionary = clean_params["actions_by_state"] # Ambil daftar aksi
	var transition_spec: Dictionary = clean_params["transition_spec"] # Ambil aturan transisi

	if not state_ids.has(state): # Cek apakah state dikenal
		return _failure(ERROR_INVALID_STATE) # Tolak state yang tidak dikenal

	if terminal_states.has(state): # Cek apakah state sudah terminal
		return _failure(ERROR_EMPTY_ACTIONS) # State terminal tidak memiliki aksi

	var available_actions: Array = actions_by_state[state] # Ambil aksi yang tersedia

	if not available_actions.has(action): # Cek apakah aksi tersedia
		return _failure(ERROR_INVALID_ACTION) # Tolak aksi yang tidak dikenal

	if not transition_spec.has(state): # Cek aturan transisi state
		return _failure(ERROR_INVALID_TRANSITION) # Tolak jika aturan tidak tersedia

	var state_spec = transition_spec[state] # Ambil aturan state

	if typeof(state_spec) != TYPE_DICTIONARY: # Cek format aturan state
		return _failure(ERROR_INVALID_TRANSITION) # Tolak format yang salah

	if not state_spec.has(action): # Cek aturan untuk aksi
		return _failure(ERROR_INVALID_TRANSITION) # Tolak jika aturan tidak tersedia

	var branches = state_spec[action] # Ambil daftar cabang transisi

	if typeof(branches) != TYPE_ARRAY or branches.is_empty(): # Cek daftar cabang kosong atau salah format
		return _failure(ERROR_EMPTY_ACTIONS) # Tolak daftar cabang

	var seen_branch_ids := {} # Menyimpan ID cabang yang sudah diperiksa
	var probability_sum := 0.0 # Menghitung total probabilitas cabang
	var validated_branches: Array[Dictionary] = [] # Menyimpan cabang yang valid

	for branch in branches: # Periksa setiap cabang
		if typeof(branch) != TYPE_DICTIONARY: # Cek format cabang
			return _failure(ERROR_INVALID_TRANSITION) # Tolak cabang yang salah

		if ( # Periksa field wajib cabang
			not branch.has("branch_id") # Cek ID cabang
			or not branch.has("next_state") # Cek state tujuan
			or not branch.has("probability") # Cek probabilitas
		): # Selesai memeriksa field
			return _failure(ERROR_INVALID_TRANSITION) # Tolak jika field tidak lengkap

		var branch_id = branch["branch_id"] # Ambil ID cabang
		var next_state = branch["next_state"] # Ambil state tujuan
		var probability = branch["probability"] # Ambil probabilitas cabang

		if not _valid_id(branch_id) or seen_branch_ids.has(branch_id): # Cek ID kosong atau duplikat
			return _failure(ERROR_INVALID_TRANSITION) # Tolak ID cabang

		seen_branch_ids[branch_id] = true # Tandai ID cabang sudah digunakan

		if not state_ids.has(next_state): # Cek apakah state tujuan dikenal
			return _failure(ERROR_INVALID_STATE) # Tolak state tujuan yang tidak dikenal

		if not _is_finite_number(probability): # Cek apakah probabilitas berupa angka valid
			return _failure(ERROR_INVALID_PROBABILITY) # Tolak probabilitas yang salah

		var p := float(probability) # Ubah probabilitas menjadi float

		if p < 0.0 or p > 1.0: # Cek batas probabilitas
			return _failure(ERROR_INVALID_PROBABILITY) # Probabilitas harus antara 0 dan 1

		probability_sum += p # Tambahkan probabilitas ke total

		validated_branches.append({ # Simpan cabang yang sudah valid
			"branch_id": str(branch_id), # Simpan ID cabang
			"next_state": str(next_state), # Simpan state tujuan
			"probability": p # Simpan probabilitas
		}) # Selesai menyimpan cabang

	if absf(probability_sum - 1.0) > probability_tolerance: # Cek total probabilitas
		return _failure(ERROR_INVALID_PROBABILITY_SUM) # Tolak jika total tidak mendekati 1

	return _success({ # Kembalikan hasil validasi transisi
		"state": state, # State saat ini
		"action": action, # Aksi yang dipilih
		"branches": validated_branches, # Daftar cabang yang valid
		"sum": probability_sum # Total probabilitas
	}) # Selesai validasi transisi


# TRANSITION LOOKUP
static func get_transitions(
	state: String, # State saat ini
	action: String, # Aksi yang dipilih
	params: Dictionary, # Parameter model transisi
	probability_tolerance: float = 0.000001 # Toleransi probabilitas default
) -> Dictionary:
	var validation := validate_transitions( # Periksa transisi terlebih dahulu
		state, # State yang diperiksa
		action, # Aksi yang diperiksa
		params, # Parameter model
		probability_tolerance # Toleransi probabilitas
	) # Selesai validasi

	if not validation["valid"]: # Cek hasil validasi
		return validation # Kembalikan error jika gagal

	var data: Dictionary = validation["data"] # Ambil hasil validasi

	return _success({ # Kembalikan data transisi
		"transitions": data["branches"], # Daftar cabang transisi
		"sum": data["sum"] # Total probabilitas cabang
	}) # Selesai mengambil transisi


# BUILD TRANSITION PARAMS FROM BELIEF
# p(branch) = SUM_h belief[h] * P(branch | h)
static func build_transition_params(
	base_params: Dictionary, # Parameter transisi awal
	belief: Dictionary, # Distribusi belief saat ini
	parameter_mapping: Dictionary, # Pemetaan likelihood berdasarkan hipotesis
	probability_tolerance: float # Toleransi probabilitas
) -> Dictionary:
	if not _valid_tolerance(probability_tolerance): # Cek toleransi
		return _failure(ERROR_INVALID_TOLERANCE) # Tolak toleransi yang salah

	var params_result := validate_params(base_params) # Periksa parameter awal

	if not params_result["valid"]: # Cek hasil validasi parameter
		return _failure(ERROR_INVALID_MAPPING) # Tolak parameter yang salah

	var distribution_result := _validate_belief(belief) # Periksa data belief

	if not distribution_result["valid"]: # Cek hasil validasi belief
		return distribution_result # Kembalikan error jika gagal

	if typeof(parameter_mapping) != TYPE_DICTIONARY: # Cek format pemetaan
		return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

	var params: Dictionary = params_result["data"]["params"] # Ambil parameter awal
	var distribution: Dictionary = distribution_result["data"]["distribution"] # Ambil distribusi belief
	var mapping: Dictionary = parameter_mapping # Simpan pemetaan likelihood

	var transition_spec: Dictionary = params["transition_spec"] # Ambil aturan transisi
	var state_ids: Array = params["state_ids"] # Ambil daftar state
	var actions_by_state: Dictionary = params["actions_by_state"] # Ambil daftar aksi

	var updated_spec: Dictionary = transition_spec.duplicate(true) # Salin aturan agar data awal aman

	for state in mapping: # Periksa setiap state dalam pemetaan
		if not state_ids.has(state): # Cek apakah state dikenal
			return _failure(ERROR_INVALID_MAPPING) # Tolak state yang tidak dikenal

		if typeof(mapping[state]) != TYPE_DICTIONARY: # Cek format pemetaan aksi
			return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

		var action_mapping: Dictionary = mapping[state] # Ambil pemetaan aksi

		for action in action_mapping: # Periksa setiap aksi
			if not actions_by_state[state].has(action): # Cek apakah aksi tersedia
				return _failure(ERROR_INVALID_MAPPING) # Tolak aksi yang tidak dikenal

			if typeof(action_mapping[action]) != TYPE_DICTIONARY: # Cek format pemetaan cabang
				return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

			var branch_mapping: Dictionary = action_mapping[action] # Ambil pemetaan cabang

			if ( # Periksa struktur aturan transisi
				not updated_spec.has(state) # Cek state pada aturan transisi
				or typeof(updated_spec[state]) != TYPE_DICTIONARY # Cek format aturan state
				or not updated_spec[state].has(action) # Cek aksi pada aturan state
			): # Selesai memeriksa struktur
				return _failure(ERROR_INVALID_MAPPING) # Tolak pemetaan yang tidak cocok

			var branches: Array = updated_spec[state][action] # Ambil cabang transisi
			var branch_indices := {} # Menyimpan indeks setiap cabang

			for index in range(branches.size()): # Periksa setiap cabang
				if typeof(branches[index]) != TYPE_DICTIONARY: # Cek format cabang
					return _failure(ERROR_INVALID_MAPPING) # Tolak cabang yang salah
				var branch_id = branches[index].get("branch_id", "") # Ambil ID cabang
				branch_indices[branch_id] = index # Simpan posisi cabang

			for branch_id in branch_mapping: # Periksa setiap pemetaan cabang
				if not branch_indices.has(branch_id): # Cek apakah cabang dikenal
					return _failure(ERROR_INVALID_MAPPING) # Tolak cabang yang tidak dikenal

				var conditional = branch_mapping[branch_id] # Ambil probabilitas bersyarat

				if typeof(conditional) != TYPE_DICTIONARY: # Cek format probabilitas bersyarat
					return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

				if conditional.size() != distribution.size(): # Cek jumlah hipotesis
					return _failure(ERROR_INVALID_MAPPING) # Tolak jumlah yang tidak sesuai

				var probability := 0.0 # Nilai awal probabilitas cabang

				for hypothesis in distribution: # Periksa setiap hipotesis
					if not conditional.has(hypothesis): # Cek hipotesis dalam pemetaan
						return _failure(ERROR_INVALID_MAPPING) # Tolak hipotesis yang hilang

					var conditional_probability = conditional[hypothesis] # Ambil probabilitas bersyarat

					if not _is_finite_number(conditional_probability): # Cek angka probabilitas
						return _failure(ERROR_INVALID_PROBABILITY) # Tolak nilai yang salah

					var conditional_value := float(conditional_probability) # Ubah menjadi float

					if conditional_value < 0.0 or conditional_value > 1.0: # Cek batas probabilitas
						return _failure(ERROR_INVALID_PROBABILITY) # Tolak probabilitas yang salah

					probability += ( # Hitung probabilitas cabang berdasarkan belief
						float(distribution[hypothesis]) # Ambil nilai belief
						* conditional_value # Kalikan dengan probabilitas bersyarat
					) # Selesai menghitung kontribusi

				var branch_index: int = branch_indices[branch_id] # Ambil indeks cabang
				branches[branch_index]["probability"] = probability # Perbarui probabilitas cabang

			updated_spec[state][action] = branches # Simpan cabang yang sudah diperbarui

	var updated_params := params.duplicate(true) # Salin parameter awal
	updated_params["transition_spec"] = updated_spec # Masukkan aturan transisi terbaru

	for state in updated_spec: # Periksa setiap state pada aturan transisi
		for action in updated_spec[state]: # Periksa setiap aksi pada state
			var validation := validate_transitions( # Validasi hasil transisi
				str(state), # State yang diperiksa
				str(action), # Aksi yang diperiksa
				updated_params, # Parameter terbaru
				probability_tolerance # Toleransi probabilitas
			) # Selesai validasi

			if not validation["valid"]: # Cek hasil validasi
				return _failure(ERROR_INVALID_MAPPING) # Tolak pemetaan jika transisi tidak valid

	return _success({ # Kembalikan parameter terbaru
		"params": updated_params # Parameter transisi hasil pembaruan
	}) # Selesai membuat hasil


# BELIEF VALIDATION
static func _validate_belief(belief: Variant) -> Dictionary: # Memeriksa record belief
	if typeof(belief) != TYPE_DICTIONARY: # Cek format belief
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak format yang salah

	var record: Dictionary = belief # Simpan record belief

	if ( # Periksa field wajib
		not record.has("distribution") # Cek distribusi
		or not record.has("source") # Cek sumber belief
		or not record.has("source_turn") # Cek nomor turn
	): # Selesai memeriksa field
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak jika field tidak lengkap

	if typeof(record["distribution"]) != TYPE_DICTIONARY: # Cek format distribusi
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak format yang salah

	if typeof(record["source"]) != TYPE_STRING: # Cek format sumber
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak format yang salah

	if typeof(record["source_turn"]) != TYPE_INT: # Cek format nomor turn
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak jika bukan integer

	if int(record["source_turn"]) < 0: # Cek nomor turn negatif
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak nomor turn yang salah

	var source := str(record["source"]) # Ambil sumber belief

	if ( # Periksa sumber belief yang diizinkan
		source != UB.SOURCE_INITIAL_PRIOR # Sumber prior awal
		and source != UB.SOURCE_BAYES_UPDATE # Sumber hasil update Bayes
	): # Selesai memeriksa sumber
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak sumber yang tidak dikenal

	var distribution: Dictionary = record["distribution"] # Ambil distribusi probabilitas

	var validation := UB.validate_distribution( # Periksa distribusi belief
		distribution, # Distribusi yang diperiksa
		0.000001 # Toleransi probabilitas
	) # Selesai validasi distribusi

	if not validation["valid"]: # Cek hasil validasi
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak distribusi yang salah

	return _success({ # Kembalikan data belief
		"distribution": distribution.duplicate(true) # Salin distribusi
	}) # Selesai validasi belief


# BUILD BOUND TRANSITION PROVIDER
static func build_transition_provider(params: Dictionary) -> Dictionary: # Membuat penyedia transisi
	var validation := validate_params(params) # Periksa parameter model

	if not validation["valid"]: # Cek hasil validasi
		return validation # Kembalikan error jika gagal

	var bound_params: Dictionary = validation["data"]["params"] # Ambil parameter yang sudah valid

	var provider := Callable( # Buat fungsi penyedia transisi
		TransitionModel, # Gunakan class ini sebagai pemilik fungsi
		"_provider_get_transitions" # Gunakan fungsi pengambil transisi
	).bind(bound_params) # Ikat parameter model ke fungsi

	return _success({ # Kembalikan penyedia transisi
		"provider": { # Data penyedia transisi
			"get_transitions": provider, # Fungsi untuk mengambil transisi
			"actions_by_state": bound_params["actions_by_state"].duplicate(true), # Salin daftar aksi
			"terminal_states": bound_params["terminal_states"].duplicate(true), # Salin state akhir
			"state_ids": bound_params["state_ids"].duplicate(true), # Salin daftar state
			"initial_states": bound_params["initial_states"].duplicate(true) # Salin state awal
		} # Selesai membuat penyedia
	}) # Selesai mengembalikan hasil


static func _provider_get_transitions(
	state: Variant, # State yang diminta
	action: Variant, # Aksi yang diminta
	params: Dictionary # Parameter model yang sudah diikat
) -> Dictionary:
	if not _valid_id(state): # Cek ID state
		return _failure(ERROR_INVALID_STATE) # Tolak state yang salah

	if not _valid_id(action): # Cek ID aksi
		return _failure(ERROR_INVALID_ACTION) # Tolak aksi yang salah

	return get_transitions( # Ambil data transisi
		str(state), # Gunakan state sebagai teks
		str(action), # Gunakan aksi sebagai teks
		params # Gunakan parameter model
	) # Selesai mengambil transisi
