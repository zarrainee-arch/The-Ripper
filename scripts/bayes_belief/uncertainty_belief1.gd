
class_name UncertaintyBelief # Class untuk mengelola distribusi belief
extends RefCounted # Class ini tidak perlu menjadi node Godot

const SOURCE_INITIAL_PRIOR := "INITIAL_PRIOR" # Sumber belief dari prior awal
const SOURCE_BAYES_UPDATE := "BAYES_UPDATE" # Sumber belief dari hasil update Bayes

const ERROR_EMPTY_DISTRIBUTION := "EMPTY_DISTRIBUTION" # Error jika distribusi kosong
const ERROR_INVALID_PROBABILITY := "INVALID_PROBABILITY" # Error jika probabilitas tidak valid
const ERROR_INVALID_PROBABILITY_SUM := "INVALID_PROBABILITY_SUM" # Error jika total probabilitas salah
const ERROR_INVALID_TOLERANCE := "INVALID_TOLERANCE" # Error jika toleransi tidak valid
const ERROR_INVALID_BELIEF_SOURCE := "INVALID_BELIEF_SOURCE" # Error jika sumber belief tidak dikenal
const ERROR_INVALID_SOURCE_TURN := "INVALID_SOURCE_TURN" # Error jika nomor turn tidak valid
const ERROR_UNKNOWN_HYPOTHESIS := "UNKNOWN_HYPOTHESIS" # Error jika hipotesis tidak dikenal
const ERROR_INVALID_BELIEF_RECORD := "INVALID_BELIEF_RECORD" # Error jika struktur belief tidak valid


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
	if not _is_numeric(value): # Cek tipe data angka
		return false # Tolak jika bukan angka

	return is_finite(float(value)) # Tolak NaN dan infinity


static func _validate_tolerance(tolerance: Variant) -> bool: # Memeriksa nilai toleransi
	return _is_finite_number(tolerance) and float(tolerance) >= 0.0 # Toleransi tidak boleh negatif


static func _is_valid_id(value: Variant) -> bool: # Memeriksa ID berupa teks
	return typeof(value) == TYPE_STRING and not str(value).is_empty() # ID tidak boleh kosong


# VALIDATE DISTRIBUTION
static func validate_distribution(
	dist: Variant, # Distribusi probabilitas yang diperiksa
	probability_tolerance: Variant # Batas toleransi probabilitas
) -> Dictionary:
	if not _validate_tolerance(probability_tolerance): # Cek nilai toleransi
		return _failure(ERROR_INVALID_TOLERANCE) # Tolak toleransi yang salah

	if typeof(dist) != TYPE_DICTIONARY: # Cek format distribusi
		return _failure(ERROR_EMPTY_DISTRIBUTION) # Tolak jika format salah

	var distribution: Dictionary = dist # Simpan distribusi

	if distribution.is_empty(): # Cek distribusi kosong
		return _failure(ERROR_EMPTY_DISTRIBUTION) # Tolak distribusi kosong

	var total := 0.0 # Hitung total probabilitas

	for hypothesis in distribution: # Periksa setiap hipotesis
		if not _is_valid_id(hypothesis): # Cek ID hipotesis
			return _failure(ERROR_INVALID_PROBABILITY) # Tolak ID yang salah

		var probability = distribution[hypothesis] # Ambil probabilitas hipotesis

		if not _is_finite_number(probability): # Cek nilai probabilitas
			return _failure(ERROR_INVALID_PROBABILITY) # Tolak nilai yang salah

		var p := float(probability) # Ubah probabilitas menjadi float

		if p < 0.0 or p > 1.0: # Cek batas probabilitas
			return _failure(ERROR_INVALID_PROBABILITY) # Probabilitas harus antara 0 dan 1

		total += p # Tambahkan probabilitas ke total

	if absf(total - 1.0) > float(probability_tolerance): # Cek apakah total mendekati 1
		return _failure(ERROR_INVALID_PROBABILITY_SUM) # Tolak total yang tidak sesuai

	return _success({ # Kembalikan hasil validasi
		"sum": total # Simpan total probabilitas
	}) # Selesai validasi distribusi


# CREATE BELIEF
static func create_belief(
	prior: Variant, # Distribusi prior yang digunakan
	probability_tolerance: Variant, # Batas toleransi probabilitas
	source: Variant, # Sumber belief
	source_turn: Variant # Nomor turn saat belief dibuat
) -> Dictionary:
	if typeof(source) != TYPE_STRING: # Cek format sumber
		return _failure(ERROR_INVALID_BELIEF_SOURCE) # Tolak format yang salah

	if ( # Periksa sumber yang diizinkan
		str(source) != SOURCE_INITIAL_PRIOR # Sumber prior awal
		and str(source) != SOURCE_BAYES_UPDATE # Sumber update Bayes
	): # Selesai memeriksa sumber
		return _failure(ERROR_INVALID_BELIEF_SOURCE) # Tolak sumber yang tidak dikenal

	if typeof(source_turn) != TYPE_INT or int(source_turn) < 0: # Cek nomor turn
		return _failure(ERROR_INVALID_SOURCE_TURN) # Tolak nomor turn yang salah

	var validation := validate_distribution( # Periksa distribusi prior
		prior, # Distribusi yang diperiksa
		probability_tolerance # Toleransi probabilitas
	) # Selesai validasi distribusi

	if not validation["valid"]: # Cek hasil validasi
		return validation # Kembalikan error jika gagal

	var copied_distribution: Dictionary = prior.duplicate(true) # Salin distribusi agar data asli aman

	var belief := { # Buat record belief
		"distribution": copied_distribution, # Simpan distribusi probabilitas
		"source": str(source), # Simpan sumber belief
		"source_turn": int(source_turn) # Simpan nomor turn
	} # Selesai membuat record belief

	return _success({ # Kembalikan hasil pembuatan belief
		"belief": belief # Simpan record belief
	}) # Selesai membuat hasil


# GET PROBABILITY
static func get_probability(
	belief: Variant, # Record belief yang diperiksa
	hypothesis: Variant # Hipotesis yang dicari
) -> Dictionary:
	if typeof(belief) != TYPE_DICTIONARY: # Cek format belief
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak format yang salah

	var record: Dictionary = belief # Simpan record belief

	if ( # Periksa field wajib
		not record.has("distribution") # Cek distribusi
		or not record.has("source") # Cek sumber
		or not record.has("source_turn") # Cek nomor turn
	): # Selesai memeriksa field
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak jika field tidak lengkap

	if typeof(record["distribution"]) != TYPE_DICTIONARY: # Cek format distribusi
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak format yang salah

	if typeof(record["source"]) != TYPE_STRING: # Cek format sumber
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak format yang salah

	var source := str(record["source"]) # Ambil sumber belief

	if ( # Periksa sumber belief
		source != SOURCE_INITIAL_PRIOR # Sumber prior awal
		and source != SOURCE_BAYES_UPDATE # Sumber hasil update Bayes
	): # Selesai memeriksa sumber
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak sumber yang tidak dikenal

	if typeof(record["source_turn"]) != TYPE_INT or int(record["source_turn"]) < 0: # Cek nomor turn
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak nomor turn yang salah

	var distribution: Dictionary = record["distribution"] # Ambil distribusi belief

	var validation := validate_distribution( # Periksa distribusi
		distribution, # Distribusi yang diperiksa
		0.000001 # Gunakan toleransi default
	) # Selesai validasi

	if not validation["valid"]: # Cek hasil validasi
		return _failure(ERROR_INVALID_BELIEF_RECORD) # Tolak distribusi yang salah

	if not _is_valid_id(hypothesis): # Cek ID hipotesis
		return _failure(ERROR_UNKNOWN_HYPOTHESIS) # Tolak ID kosong

	if not distribution.has(hypothesis): # Cek apakah hipotesis tersedia
		return _failure(ERROR_UNKNOWN_HYPOTHESIS) # Tolak hipotesis yang tidak dikenal

	return _success({ # Kembalikan probabilitas hipotesis
		"probability": float(distribution[hypothesis]) # Ambil nilai probabilitas
	}) # Selesai mengambil probabilitas
