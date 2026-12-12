
class_name BayesianUpdater # Class utama untuk perhitungan Bayes
extends RefCounted # Class ini tidak perlu menjadi node Godot

const UB = preload("res://scripts/bayes_belief/uncertainty_belief1.gd") # Memanggil modul UncertaintyBelief

const ERROR_EMPTY_DISTRIBUTION := "EMPTY_DISTRIBUTION" # Error jika distribusi kosong
const ERROR_EMPTY_ACTIONS := "EMPTY_ACTIONS" # Error jika daftar aksi kosong
const ERROR_EMPTY_OUTCOMES := "EMPTY_OUTCOMES" # Error jika daftar outcome kosong
const ERROR_INVALID_PROBABILITY := "INVALID_PROBABILITY" # Error jika probabilitas tidak valid
const ERROR_INVALID_PROBABILITY_SUM := "INVALID_PROBABILITY_SUM" # Error jika total probabilitas tidak sesuai
const ERROR_INVALID_TOLERANCE := "INVALID_TOLERANCE" # Error jika toleransi tidak valid
const ERROR_INVALID_LIKELIHOOD := "INVALID_LIKELIHOOD" # Error jika likelihood tidak valid
const ERROR_UNKNOWN_EVIDENCE := "UNKNOWN_EVIDENCE" # Error jika evidence tidak dikenal
const ERROR_ZERO_EVIDENCE_PROBABILITY := "ZERO_EVIDENCE_PROBABILITY" # Error jika probabilitas evidence nol
const ERROR_INVALID_BELIEF_RECORD := "INVALID_BELIEF_RECORD" # Error jika data belief tidak valid
const ERROR_INVALID_SOURCE_TURN := "INVALID_SOURCE_TURN" # Error jika nomor turn tidak valid
const ERROR_INVALID_UTILITY := "INVALID_UTILITY" # Error jika utility tidak valid
const ERROR_INVALID_MAPPING := "INVALID_MAPPING" # Error jika pemetaan data tidak valid


# RESULT HELPERS
static func _success(data: Dictionary) -> Dictionary: # Membuat hasil proses yang berhasil
	return { # Kembalikan data keberhasilan
		"valid": true, # Tandai hasil valid
		"errors": [], # Tidak ada error
		"data": data.duplicate(true) # Salin data hasil
	} # Selesai membuat hasil


static func _failure(error_code: String) -> Dictionary: # Membuat hasil proses yang gagal
	return { # Kembalikan data kegagalan
		"valid": false, # Tandai hasil tidak valid
		"errors": [error_code], # Simpan kode error
		"data": {} # Data hasil dikosongkan
	} # Selesai membuat hasil


static func _is_numeric(value: Variant) -> bool: # Memeriksa apakah nilai berupa angka
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT # Terima integer atau float


static func _is_finite_number(value: Variant) -> bool: # Memeriksa angka yang valid
	return _is_numeric(value) and is_finite(float(value)) # Tolak NaN dan infinity


static func _valid_tolerance(value: Variant) -> bool: # Memeriksa nilai toleransi
	return _is_finite_number(value) and float(value) >= 0.0 # Toleransi harus angka dan tidak negatif


static func _valid_id(value: Variant) -> bool: # Memeriksa ID berupa teks
	return typeof(value) == TYPE_STRING and not str(value).is_empty() # ID tidak boleh kosong


static func _validate_belief(belief: Variant) -> Dictionary: # Memeriksa struktur belief
	if typeof(belief) != TYPE_DICTIONARY: # Cek apakah belief berupa Dictionary
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak jika format salah

	var record: Dictionary = belief # Simpan data belief

	if ( # Mulai pemeriksaan field wajib
		not record.has("distribution") # Cek distribusi
		or not record.has("source") # Cek sumber belief
		or not record.has("source_turn") # Cek nomor turn
	): # Akhiri pemeriksaan field wajib
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak jika ada field yang hilang

	if typeof(record["distribution"]) != TYPE_DICTIONARY: # Cek format distribusi
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak jika distribusi salah

	if typeof(record["source"]) != TYPE_STRING: # Cek format sumber
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak jika sumber salah

	var source := str(record["source"]) # Ambil sumber belief
	if ( # Periksa sumber yang diizinkan
		source != UB.SOURCE_INITIAL_PRIOR # Sumber prior awal
		and source != UB.SOURCE_BAYES_UPDATE # Sumber hasil update Bayes
	): # Akhiri pemeriksaan sumber
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak sumber yang tidak dikenal

	if typeof(record["source_turn"]) != TYPE_INT: # Cek format nomor turn
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak jika bukan integer

	if int(record["source_turn"]) < 0: # Cek nomor turn negatif
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak nomor turn yang tidak valid

	var distribution: Dictionary = record["distribution"] # Ambil distribusi probabilitas
	var validation: Dictionary = UB.validate_distribution( # Validasi isi distribusi
		distribution, # Distribusi yang diperiksa
		0.000001 # Toleransi perhitungan
	) # Selesai validasi distribusi

	if not validation["valid"]: # Periksa hasil validasi
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak distribusi yang tidak valid

	return _success({ # Kembalikan hasil validasi
		"belief": record.duplicate(true) # Salin data belief
	}) # Selesai mengembalikan hasil


# LIKELIHOOD VALIDATION
# likelihood[hypothesis][evidence] = P(evidence | hypothesis)
static func validate_likelihood(
	likelihood: Variant, # Matriks likelihood
	hypotheses: Variant, # Daftar hipotesis
	evidence_ids: Variant, # Daftar evidence
	probability_tolerance: Variant # Batas toleransi probabilitas
) -> Dictionary:
	if not _valid_tolerance(probability_tolerance): # Cek toleransi
		return _failure(ERROR_INVALID_TOLERANCE) # Tolak toleransi yang salah

	if typeof(likelihood) != TYPE_DICTIONARY: # Cek format likelihood
		return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak format yang salah

	if typeof(hypotheses) != TYPE_ARRAY or typeof(evidence_ids) != TYPE_ARRAY: # Cek format daftar
		return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak jika bukan Array

	var matrix: Dictionary = likelihood # Simpan matriks likelihood
	var hypothesis_list: Array = hypotheses # Simpan daftar hipotesis
	var evidence_list: Array = evidence_ids # Simpan daftar evidence

	if hypothesis_list.is_empty() or evidence_list.is_empty(): # Cek daftar kosong
		return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak daftar kosong

	if matrix.size() != hypothesis_list.size(): # Cek jumlah hipotesis
		return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak jumlah yang tidak sesuai

	var seen_hypotheses := {} # Menyimpan hipotesis yang sudah diperiksa
	var seen_evidence := {} # Menyimpan evidence yang sudah diperiksa

	for hypothesis in hypothesis_list: # Periksa setiap hipotesis
		if not _valid_id(hypothesis) or seen_hypotheses.has(hypothesis): # Cek ID kosong atau duplikat
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak hipotesis yang salah
		seen_hypotheses[hypothesis] = true # Tandai hipotesis sudah diperiksa

	for evidence in evidence_list: # Periksa setiap evidence
		if not _valid_id(evidence) or seen_evidence.has(evidence): # Cek ID kosong atau duplikat
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak evidence yang salah
		seen_evidence[evidence] = true # Tandai evidence sudah diperiksa

	for hypothesis in hypothesis_list: # Periksa setiap baris hipotesis
		if not matrix.has(hypothesis): # Cek apakah hipotesis tersedia
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak jika tidak tersedia

		var row = matrix[hypothesis] # Ambil baris likelihood
		if typeof(row) != TYPE_DICTIONARY: # Cek format baris
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak format yang salah

		if row.size() != evidence_list.size(): # Cek jumlah evidence pada baris
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak jumlah yang tidak sesuai

		var row_sum := 0.0 # Hitung total probabilitas baris

		for evidence in evidence_list: # Periksa setiap evidence pada baris
			if not row.has(evidence): # Cek apakah evidence tersedia
				return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak jika tidak tersedia

			var probability = row[evidence] # Ambil nilai probabilitas

			if not _is_finite_number(probability): # Cek apakah nilainya angka valid
				return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak nilai yang salah

			var p := float(probability) # Ubah nilai menjadi float

			if p < 0.0 or p > 1.0: # Cek batas probabilitas
				return _failure(ERROR_INVALID_LIKELIHOOD) # Probabilitas harus antara 0 dan 1

			row_sum += p # Tambahkan ke total probabilitas

		if absf(row_sum - 1.0) > float(probability_tolerance): # Cek total probabilitas
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak jika total tidak mendekati 1

	return _success({ # Kembalikan hasil validasi
		"hypotheses": hypothesis_list.duplicate(true), # Salin daftar hipotesis
		"evidence_ids": evidence_list.duplicate(true) # Salin daftar evidence
	}) # Selesai mengembalikan hasil


# MARGINAL PROBABILITY
# P(E) = SUM_h P(h) * P(E | h)
static func compute_marginal(
	prior: Variant, # Distribusi prior
	likelihood: Variant, # Matriks likelihood
	evidence: Variant # Evidence yang diamati
) -> Dictionary:
	var belief_result := _validate_belief(prior) # Validasi prior
	if not belief_result["valid"]: # Cek hasil validasi
		return belief_result # Hentikan jika prior tidak valid

	if not _valid_id(evidence): # Cek ID evidence
		return _failure(ERROR_UNKNOWN_EVIDENCE) # Tolak evidence kosong

	if typeof(likelihood) != TYPE_DICTIONARY: # Cek format likelihood
		return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak format yang salah

	var record: Dictionary = belief_result["data"]["belief"] # Ambil data belief
	var distribution: Dictionary = record["distribution"] # Ambil distribusi prior
	var matrix: Dictionary = likelihood # Simpan matriks likelihood

	var marginal := 0.0 # Nilai awal probabilitas marginal
	var terms: Array[Dictionary] = [] # Menyimpan rincian perhitungan

	for hypothesis in distribution: # Hitung setiap hipotesis
		if not matrix.has(hypothesis): # Cek hipotesis dalam likelihood
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak jika tidak tersedia

		var row = matrix[hypothesis] # Ambil baris likelihood
		if typeof(row) != TYPE_DICTIONARY or not row.has(evidence): # Cek evidence pada baris
			return _failure(ERROR_UNKNOWN_EVIDENCE) # Tolak evidence yang tidak tersedia

		var likelihood_value = row[evidence] # Ambil nilai likelihood

		if not _is_finite_number(likelihood_value): # Cek angka likelihood
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak nilai yang salah

		var likelihood_probability := float(likelihood_value) # Ubah likelihood menjadi float

		if likelihood_probability < 0.0 or likelihood_probability > 1.0: # Cek batas likelihood
			return _failure(ERROR_INVALID_LIKELIHOOD) # Tolak probabilitas yang salah

		var prior_probability := float(distribution[hypothesis]) # Ambil probabilitas prior
		var contribution := prior_probability * likelihood_probability # Hitung kontribusi hipotesis

		marginal += contribution # Tambahkan kontribusi ke marginal

		terms.append({ # Simpan rincian perhitungan
			"hypothesis": str(hypothesis), # Nama hipotesis
			"prior": prior_probability, # Nilai prior
			"likelihood": likelihood_probability, # Nilai likelihood
			"contribution": contribution # Kontribusi terhadap marginal
		}) # Selesai menyimpan rincian

	if marginal <= 0.0: # Cek probabilitas marginal nol
		return _failure(ERROR_ZERO_EVIDENCE_PROBABILITY) # Tolak evidence dengan probabilitas nol

	return _success({ # Kembalikan hasil marginal
		"marginal": marginal, # Probabilitas evidence
		"evidence": str(evidence), # Evidence yang digunakan
		"terms": terms # Rincian perhitungan
	}) # Selesai mengembalikan hasil


# BAYESIAN UPDATE
# P(H | E) = P(E | H) * P(H) / P(E)
static func update_belief(
	prior: Variant, # Distribusi belief sebelumnya
	likelihood: Variant, # Matriks likelihood
	evidence: Variant, # Evidence yang diamati
	source_turn: Variant, # Nomor turn saat evidence diperoleh
	probability_tolerance: Variant # Batas toleransi probabilitas
) -> Dictionary:
	if not _valid_tolerance(probability_tolerance): # Cek toleransi
		return _failure(ERROR_INVALID_TOLERANCE) # Tolak toleransi yang salah

	if typeof(source_turn) != TYPE_INT or int(source_turn) < 0: # Cek nomor turn
		return _failure(ERROR_INVALID_SOURCE_TURN) # Tolak nomor turn yang salah

	var belief_result := _validate_belief(prior) # Validasi belief sebelumnya
	if not belief_result["valid"]: # Cek hasil validasi
		return belief_result # Hentikan jika belief tidak valid

	var prior_record: Dictionary = belief_result["data"]["belief"] # Ambil record prior
	var prior_distribution: Dictionary = prior_record["distribution"] # Ambil distribusi prior

	var hypotheses: Array = [] # Menyimpan daftar hipotesis
	for hypothesis in prior_distribution: # Periksa setiap hipotesis
		hypotheses.append(str(hypothesis)) # Tambahkan hipotesis ke daftar

	var evidence_ids: Array = [] # Menyimpan daftar evidence
	if typeof(likelihood) == TYPE_DICTIONARY: # Cek format likelihood
		var first_row = likelihood.get(hypotheses[0], {}) # Ambil baris likelihood pertama
		if typeof(first_row) == TYPE_DICTIONARY: # Cek format baris pertama
			for evidence_id in first_row: # Periksa setiap evidence
				evidence_ids.append(str(evidence_id)) # Tambahkan ID evidence

	var likelihood_validation := validate_likelihood( # Validasi seluruh matriks likelihood
		likelihood, # Matriks yang diperiksa
		hypotheses, # Daftar hipotesis
		evidence_ids, # Daftar evidence
		probability_tolerance # Toleransi probabilitas
	) # Selesai validasi likelihood

	if not likelihood_validation["valid"]: # Cek hasil validasi
		return likelihood_validation # Hentikan jika likelihood salah

	if not _valid_id(evidence) or not evidence_ids.has(evidence): # Cek evidence yang diminta
		return _failure(ERROR_UNKNOWN_EVIDENCE) # Tolak evidence yang tidak dikenal

	var marginal_result := compute_marginal( # Hitung probabilitas marginal
		prior_record, # Gunakan prior sebelumnya
		likelihood, # Gunakan matriks likelihood
		evidence # Gunakan evidence yang diamati
	) # Selesai menghitung marginal

	if not marginal_result["valid"]: # Cek hasil marginal
		return marginal_result # Hentikan jika perhitungan gagal

	var marginal_data: Dictionary = marginal_result["data"] # Ambil data marginal
	var marginal := float(marginal_data["marginal"]) # Ambil nilai marginal
	var posterior_distribution := {} # Siapkan distribusi posterior

	for hypothesis in prior_distribution: # Hitung posterior setiap hipotesis
		var prior_probability := float(prior_distribution[hypothesis]) # Ambil probabilitas prior
		var likelihood_probability := float(likelihood[hypothesis][evidence]) # Ambil likelihood evidence

		posterior_distribution[str(hypothesis)] = ( # Simpan hasil posterior
			prior_probability * likelihood_probability / marginal # Rumus Bayes
		) # Selesai menghitung posterior

	var posterior_result := UB.create_belief( # Buat record belief baru
		posterior_distribution, # Gunakan distribusi posterior
		probability_tolerance, # Gunakan toleransi probabilitas
		UB.SOURCE_BAYES_UPDATE, # Tandai sumber sebagai update Bayes
		int(source_turn) # Simpan nomor turn evidence
	) # Selesai membuat belief

	if not posterior_result["valid"]: # Cek hasil pembuatan belief
		return posterior_result # Kembalikan error jika gagal

	var posterior: Dictionary = posterior_result["data"]["belief"] # Ambil record posterior

	return _success({ # Kembalikan hasil update Bayes
		"posterior": posterior, # Distribusi belief terbaru
		"prior": prior_record.duplicate(true), # Distribusi belief sebelumnya
		"evidence": str(evidence), # Evidence yang digunakan
		"marginal": marginal, # Probabilitas marginal
		"terms": marginal_data["terms"] # Rincian perhitungan Bayes
	}) # Selesai mengembalikan hasil


# OUTCOME LIST BUILDER
# Outcome probability = SUM_h belief[h] * likelihood[action][outcome][h]
# Utility is looked up using the outcome ID.
static func build_outcome_list(
	belief: Variant, # Distribusi belief yang digunakan
	outcome_likelihood: Variant, # Likelihood setiap outcome
	utilities: Variant, # Nilai utility setiap outcome
	outcomes_by_action: Variant, # Daftar outcome untuk setiap aksi
	probability_tolerance: Variant # Batas toleransi probabilitas
) -> Dictionary:
	if not _valid_tolerance(probability_tolerance): # Cek toleransi
		return _failure(ERROR_INVALID_TOLERANCE) # Tolak toleransi yang salah

	var belief_result := _validate_belief(belief) # Validasi belief
	if not belief_result["valid"]: # Cek hasil validasi
		return belief_result # Hentikan jika belief tidak valid

	if typeof(outcome_likelihood) != TYPE_DICTIONARY: # Cek format outcome likelihood
		return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

	if typeof(utilities) != TYPE_DICTIONARY: # Cek format utility
		return _failure(ERROR_INVALID_UTILITY) # Tolak format yang salah

	if typeof(outcomes_by_action) != TYPE_DICTIONARY: # Cek format daftar outcome
		return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

	var actions: Dictionary = outcomes_by_action # Simpan daftar aksi
	var likelihoods: Dictionary = outcome_likelihood # Simpan likelihood outcome
	var utility_map: Dictionary = utilities # Simpan daftar utility
	var distribution: Dictionary = belief_result["data"]["belief"]["distribution"] # Ambil distribusi belief

	if actions.is_empty(): # Cek apakah daftar aksi kosong
		return _failure(ERROR_EMPTY_ACTIONS) # Tolak daftar aksi kosong

	var built_actions := {} # Menyimpan hasil outcome setiap aksi

	for action in actions: # Periksa setiap aksi
		if not _valid_id(action): # Cek ID aksi
			return _failure(ERROR_INVALID_MAPPING) # Tolak ID yang salah

		var outcome_ids = actions[action] # Ambil daftar outcome aksi

		if typeof(outcome_ids) != TYPE_ARRAY: # Cek format daftar outcome
			return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

		if outcome_ids.is_empty(): # Cek daftar outcome kosong
			return _failure(ERROR_EMPTY_OUTCOMES) # Tolak daftar kosong

		if not likelihoods.has(action): # Cek likelihood aksi
			return _failure(ERROR_INVALID_MAPPING) # Tolak jika tidak tersedia

		var action_likelihood = likelihoods[action] # Ambil likelihood aksi

		if typeof(action_likelihood) != TYPE_DICTIONARY: # Cek format likelihood aksi
			return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

		var seen_outcomes := {} # Menyimpan outcome yang sudah diperiksa
		var outcome_list: Array[Dictionary] = [] # Menyimpan hasil outcome aksi
		var probability_sum := 0.0 # Menghitung total probabilitas outcome

		for outcome_id in outcome_ids: # Periksa setiap outcome
			if not _valid_id(outcome_id) or seen_outcomes.has(outcome_id): # Cek ID kosong atau duplikat
				return _failure(ERROR_INVALID_MAPPING) # Tolak outcome yang salah

			seen_outcomes[outcome_id] = true # Tandai outcome sudah diperiksa

			if not utility_map.has(outcome_id): # Cek nilai utility outcome
				return _failure(ERROR_INVALID_UTILITY) # Tolak jika utility tidak tersedia

			var utility_value = utility_map[outcome_id] # Ambil nilai utility

			if not _is_finite_number(utility_value): # Cek nilai utility
				return _failure(ERROR_INVALID_UTILITY) # Tolak utility yang salah

			if not action_likelihood.has(outcome_id): # Cek likelihood outcome
				return _failure(ERROR_INVALID_MAPPING) # Tolak jika tidak tersedia

			var conditional = action_likelihood[outcome_id] # Ambil probabilitas bersyarat

			if typeof(conditional) != TYPE_DICTIONARY: # Cek format probabilitas bersyarat
				return _failure(ERROR_INVALID_MAPPING) # Tolak format yang salah

			var outcome_probability := 0.0 # Nilai awal probabilitas outcome

			for hypothesis in distribution: # Periksa setiap hipotesis
				if not conditional.has(hypothesis): # Cek hipotesis dalam likelihood
					return _failure(ERROR_INVALID_MAPPING) # Tolak jika tidak tersedia

				var conditional_probability = conditional[hypothesis] # Ambil probabilitas bersyarat

				if not _is_finite_number(conditional_probability): # Cek angka probabilitas
					return _failure(ERROR_INVALID_PROBABILITY) # Tolak nilai yang salah

				var p := float(conditional_probability) # Ubah menjadi float

				if p < 0.0 or p > 1.0: # Cek batas probabilitas
					return _failure(ERROR_INVALID_PROBABILITY) # Tolak probabilitas yang salah

				outcome_probability += ( # Hitung probabilitas outcome
					float(distribution[hypothesis]) * p # Kalikan belief dengan likelihood
				) # Selesai menghitung kontribusi

			probability_sum += outcome_probability # Tambahkan ke total probabilitas

			outcome_list.append({ # Simpan hasil outcome
				"id": str(outcome_id), # ID outcome
				"probability": outcome_probability, # Probabilitas outcome
				"utility": float(utility_value) # Nilai utility outcome
			}) # Selesai menyimpan outcome

		if absf(probability_sum - 1.0) > float(probability_tolerance): # Cek total probabilitas outcome
			return _failure(ERROR_INVALID_PROBABILITY_SUM) # Tolak jika total tidak mendekati 1

		built_actions[str(action)] = outcome_list # Simpan daftar outcome aksi

	return _success({ # Kembalikan seluruh hasil
		"actions": built_actions # Daftar outcome berdasarkan aksi
	}) # Selesai mengembalikan hasil
