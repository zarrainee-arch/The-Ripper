
extends RefCounted # Menjadikan script sebagai objek yang tidak memiliki node visual.
class_name LocalSearch # Memberikan nama kelas LocalSearch agar bisa dipanggil dari script lain.

# KONSTANTA MASALAH DAN NAMA ALGORITMA
const NPC_COUNT_MIN: int = 1 # Menentukan jumlah minimal NPC.
const NPC_COUNT_MAX: int = 5 # Menentukan jumlah maksimal NPC sesuai Stage 5.
const MAX_FITNESS: float = 100.0 # Menentukan nilai fitness maksimal.
const TOLERANCE: float = 2.0 # Menentukan batas toleransi pencapaian difficulty.
const RAW_MAX: float = 312.0 # Menentukan nilai maksimum kekuatan mentah NPC.

const ALGORITHM_HILL_CLIMBING: String = "HillClimbing" # Menyimpan nama algoritma Hill Climbing.
const ALGORITHM_RANDOM_RESTART: String = "RandomRestart" # Menyimpan nama algoritma Random Restart.
const ALGORITHM_SIMULATED_ANNEALING: String = "SimulatedAnnealing" # Menyimpan nama algoritma Simulated Annealing.

const NPC_TYPES: Array[String] = [ # Menyimpan daftar tipe NPC yang tersedia.
	"Street Thug", # Tipe NPC pertama.
	"Knife Thug", # Tipe NPC kedua.
	"Heavy Enforcer" # Tipe NPC ketiga.
] # Mengakhiri daftar tipe NPC.

const BASE_POWER: Array[int] = [10, 15, 20] # Menentukan kekuatan dasar setiap tipe NPC.

const WEAPONS: Array[String] = [ # Menyimpan daftar senjata yang tersedia.
	"Knife", # Senjata pertama.
	"Club", # Senjata kedua.
	"Cleaver" # Senjata ketiga.
] # Mengakhiri daftar senjata.

const WEAPON_FACTORS: Array[float] = [1.00, 1.10, 1.20] # Menentukan faktor kekuatan setiap senjata.

const ARMORS: Array[String] = [ # Menyimpan daftar armor yang tersedia.
	"Street Clothes", # Armor pertama.
	"Leather Vest", # Armor kedua.
	"Reinforced Coat" # Armor ketiga.
] # Mengakhiri daftar armor.

const ARMOR_FACTORS: Array[float] = [1.00, 1.15, 1.30] # Menentukan faktor pertahanan setiap armor.


# NPC CONFIGURATION
class NPCConfiguration: # Membuat kelas untuk menyimpan konfigurasi NPC.
	var composition: Array[int] # Menyimpan jumlah NPC berdasarkan tipe.
	var npc_count: int # Menyimpan total seluruh NPC.
	var weapon: String # Menyimpan senjata yang digunakan NPC.
	var armor: String # Menyimpan armor yang digunakan NPC.

	func _init( # Membuat constructor untuk menginisialisasi konfigurasi NPC.
		composition_value: Array[int] = [1, 0, 0], # Menentukan komposisi NPC awal.
		weapon_value: String = "Knife", # Menentukan senjata awal.
		armor_value: String = "Street Clothes" # Menentukan armor awal.
	) -> void: # Menandakan constructor tidak mengembalikan nilai.
		composition = composition_value.duplicate() # Menyalin komposisi agar tidak mengubah array asal.
		weapon = weapon_value # Menyimpan senjata yang dipilih.
		armor = armor_value # Menyimpan armor yang dipilih.
		npc_count = 0 # Mengatur jumlah NPC awal menjadi nol.

		for count in composition: # Memeriksa setiap jumlah NPC dalam komposisi.
			npc_count += count # Menambahkan jumlah NPC ke total keseluruhan.

	func duplicate_config() -> NPCConfiguration: # Membuat salinan konfigurasi NPC.
		return NPCConfiguration.new(composition, weapon, armor) # Mengembalikan konfigurasi baru dengan data yang sama.

	func is_valid() -> bool: # Memeriksa apakah konfigurasi NPC memenuhi aturan.
		if composition.size() != 3: # Memastikan jumlah jenis NPC tepat tiga.
			return false # Menolak konfigurasi jika jumlah jenis tidak sesuai.

		var total: int = 0 # Menyiapkan variabel untuk menghitung total NPC.

		for count in composition: # Memeriksa setiap jumlah NPC.
			if count < 0: # Memastikan jumlah NPC tidak negatif.
				return false # Menolak konfigurasi jika jumlah NPC negatif.
			total += count # Menambahkan jumlah NPC ke total.

		if total < LocalSearch.NPC_COUNT_MIN: # Memeriksa batas minimal jumlah NPC.
			return false # Menolak konfigurasi jika jumlah NPC terlalu sedikit.
		if total > LocalSearch.NPC_COUNT_MAX: # Memeriksa batas maksimal jumlah NPC.
			return false # Menolak konfigurasi jika jumlah NPC terlalu banyak.
		if total != npc_count: # Memastikan total NPC sesuai dengan nilai npc_count.
			return false # Menolak konfigurasi jika total tidak sesuai.
		if not LocalSearch.WEAPONS.has(weapon): # Memastikan senjata termasuk daftar yang tersedia.
			return false # Menolak konfigurasi jika senjata tidak valid.
		if not LocalSearch.ARMORS.has(armor): # Memastikan armor termasuk daftar yang tersedia.
			return false # Menolak konfigurasi jika armor tidak valid.

		return true # Menerima konfigurasi jika seluruh pemeriksaan berhasil.

	func to_key() -> String: # Mengubah konfigurasi menjadi identitas berbentuk string.
		return "%d,%d,%d|%s|%s" % [ # Menggabungkan komposisi, senjata, dan armor menjadi satu string.
			composition[0], # Menyimpan jumlah Street Thug.
			composition[1], # Menyimpan jumlah Knife Thug.
			composition[2], # Menyimpan jumlah Heavy Enforcer.
			weapon, # Menyimpan nama senjata.
			armor # Menyimpan nama armor.
		] # Mengakhiri pembentukan identitas konfigurasi.


# VALIDASI DAN OPERASI KONFIGURASI
func validate_configuration(configuration: NPCConfiguration) -> bool: # Memeriksa validitas sebuah konfigurasi.
	if configuration == null: # Memeriksa apakah konfigurasi tidak tersedia.
		return false # Mengembalikan false jika konfigurasi kosong.
	return configuration.is_valid() # Mengembalikan hasil pemeriksaan konfigurasi.


func copy_configuration(configuration: NPCConfiguration) -> NPCConfiguration: # Membuat salinan konfigurasi.
	if configuration == null: # Memeriksa apakah konfigurasi tidak tersedia.
		return null # Mengembalikan null jika tidak ada konfigurasi.
	return configuration.duplicate_config() # Mengembalikan salinan konfigurasi.


# DIFFICULTY DAN FITNESS
func calculate_difficulty(configuration: NPCConfiguration) -> float: # Menghitung tingkat kesulitan konfigurasi NPC.
	if not validate_configuration(configuration): # Memeriksa apakah konfigurasi valid.
		return -1.0 # Mengembalikan nilai penanda jika konfigurasi tidak valid.

	var base_total: int = 0 # Menyiapkan variabel untuk menghitung total kekuatan dasar.

	for i in range(3): # Memeriksa ketiga tipe NPC.
		base_total += configuration.composition[i] * BASE_POWER[i] # Menghitung total kekuatan berdasarkan jumlah dan tipe NPC.

	var weapon_index: int = WEAPONS.find(configuration.weapon) # Mencari indeks senjata yang digunakan.
	var armor_index: int = ARMORS.find(configuration.armor) # Mencari indeks armor yang digunakan.

	var raw_power: float = ( # Menghitung kekuatan NPC sebelum dinormalisasi.
		float(base_total) # Mengubah total kekuatan dasar menjadi float.
		* WEAPON_FACTORS[weapon_index] # Mengalikan kekuatan dengan faktor senjata.
		* ARMOR_FACTORS[armor_index] # Mengalikan kekuatan dengan faktor armor.
	) # Mengakhiri perhitungan kekuatan mentah.

	return 100.0 * raw_power / RAW_MAX # Mengubah kekuatan mentah menjadi nilai difficulty.


func calculate_fitness(configuration: NPCConfiguration, target_difficulty: float) -> float: # Menghitung nilai fitness konfigurasi.
	if not validate_configuration(configuration): # Memeriksa validitas konfigurasi.
		return -1.0 # Mengembalikan nilai penanda jika konfigurasi tidak valid.
	if target_difficulty < 0.0 or target_difficulty > 100.0: # Memeriksa apakah target difficulty berada dalam rentang valid.
		return -1.0 # Menolak target difficulty yang berada di luar rentang.

	var difficulty: float = calculate_difficulty(configuration) # Menghitung difficulty konfigurasi saat ini.
	return MAX_FITNESS - absf(difficulty - target_difficulty) # Menghitung fitness berdasarkan selisih difficulty dengan target.


# NEIGHBOUR / SUCCESSOR
# Urutan: ADD, REMOVE, SWAP_TYPE, CHANGE_WEAPON, CHANGE_ARMOR
func get_neighbours(configuration: NPCConfiguration) -> Array[NPCConfiguration]: # Menghasilkan seluruh konfigurasi tetangga.
	var neighbours: Array[NPCConfiguration] = [] # Menyiapkan array untuk menyimpan konfigurasi tetangga.

	if not validate_configuration(configuration): # Memeriksa apakah konfigurasi awal valid.
		return neighbours # Mengembalikan array kosong jika konfigurasi tidak valid.

	var seen: Dictionary = {} # Menyimpan identitas konfigurasi agar tidak ada duplikasi.
	var current: NPCConfiguration = configuration # Menyimpan konfigurasi yang sedang diperiksa.

	# ADD: tambah satu NPC sesuai urutan tipe.
	for i in range(3): # Memeriksa setiap tipe NPC untuk penambahan.
		if current.npc_count >= NPC_COUNT_MAX: # Memeriksa apakah jumlah NPC sudah mencapai batas maksimal.
			break # Menghentikan proses penambahan jika batas maksimal tercapai.

		var next: NPCConfiguration = copy_configuration(current) # Menyalin konfigurasi saat ini.
		next.composition[i] += 1 # Menambahkan satu NPC pada tipe yang sedang diperiksa.
		next.npc_count += 1 # Memperbarui total jumlah NPC.
		_add_if_new(neighbours, seen, next) # Menambahkan konfigurasi jika belum pernah ditemukan.

	# REMOVE: kurangi satu NPC sesuai urutan tipe.
	for i in range(3): # Memeriksa setiap tipe NPC untuk pengurangan.
		if current.npc_count <= NPC_COUNT_MIN: # Memeriksa apakah jumlah NPC sudah mencapai batas minimal.
			break # Menghentikan proses pengurangan jika batas minimal tercapai.
		if current.composition[i] <= 0: # Memeriksa apakah tipe NPC yang dipilih tersedia.
			continue # Melewati tipe NPC yang jumlahnya nol.

		var next: NPCConfiguration = copy_configuration(current) # Menyalin konfigurasi saat ini.
		next.composition[i] -= 1 # Mengurangi satu NPC pada tipe yang dipilih.
		next.npc_count -= 1 # Memperbarui total jumlah NPC.
		_add_if_new(neighbours, seen, next) # Menambahkan konfigurasi jika belum pernah ditemukan.

	# SWAP_TYPE: pindahkan satu NPC dari tipe i ke tipe j.
	for i in range(3): # Memeriksa tipe NPC yang akan dikurangi.
		if current.composition[i] <= 0: # Memastikan tipe NPC memiliki anggota untuk dipindahkan.
			continue # Melewati tipe NPC yang jumlahnya nol.

		for j in range(3): # Memeriksa tipe NPC tujuan perpindahan.
			if i == j: # Memastikan tipe asal dan tujuan tidak sama.
				continue # Melewati perpindahan ke tipe yang sama.

			var next: NPCConfiguration = copy_configuration(current) # Menyalin konfigurasi saat ini.
			next.composition[i] -= 1 # Mengurangi satu NPC dari tipe asal.
			next.composition[j] += 1 # Menambahkan satu NPC ke tipe tujuan.
			_add_if_new(neighbours, seen, next) # Menambahkan konfigurasi jika belum pernah ditemukan.

	# CHANGE_WEAPON: urutan mengikuti daftar weapon.
	for weapon_name in WEAPONS: # Memeriksa seluruh pilihan senjata.
		if weapon_name == current.weapon: # Memeriksa apakah senjata sama dengan senjata saat ini.
			continue # Melewati senjata yang sedang digunakan.

		var next: NPCConfiguration = copy_configuration(current) # Menyalin konfigurasi saat ini.
		next.weapon = weapon_name # Mengganti senjata dengan pilihan baru.
		_add_if_new(neighbours, seen, next) # Menambahkan konfigurasi jika belum pernah ditemukan.

	# CHANGE_ARMOR: urutan mengikuti daftar armor.
	for armor_name in ARMORS: # Memeriksa seluruh pilihan armor.
		if armor_name == current.armor: # Memeriksa apakah armor sama dengan armor saat ini.
			continue # Melewati armor yang sedang digunakan.

		var next: NPCConfiguration = copy_configuration(current) # Menyalin konfigurasi saat ini.
		next.armor = armor_name # Mengganti armor dengan pilihan baru.
		_add_if_new(neighbours, seen, next) # Menambahkan konfigurasi jika belum pernah ditemukan.

	return neighbours # Mengembalikan seluruh konfigurasi tetangga yang valid.


func _add_if_new( # Membuat fungsi untuk menambahkan konfigurasi yang belum pernah ditemukan.
	neighbours: Array[NPCConfiguration], # Menerima array konfigurasi tetangga.
	seen: Dictionary, # Menerima daftar identitas konfigurasi yang sudah ditemukan.
	configuration: NPCConfiguration # Menerima konfigurasi yang akan diperiksa.
) -> void: # Menandakan fungsi tidak mengembalikan nilai.
	if not validate_configuration(configuration): # Memeriksa validitas konfigurasi baru.
		return # Menghentikan proses jika konfigurasi tidak valid.

	var key: String = configuration.to_key() # Membuat identitas unik dari konfigurasi.

	if seen.has(key): # Memeriksa apakah konfigurasi sudah pernah ditemukan.
		return # Menghentikan proses jika konfigurasi merupakan duplikat.

	seen[key] = true # Menandai konfigurasi sebagai sudah ditemukan.
	neighbours.append(configuration) # Menambahkan konfigurasi ke daftar tetangga.


# MEMBUAT KONFIGURASI VALID SECARA ACAK
func random_configuration(rng: RandomNumberGenerator) -> NPCConfiguration: # Membuat konfigurasi NPC secara acak.
	var configuration: NPCConfiguration # Menyiapkan variabel untuk menyimpan konfigurasi baru.

	while true: # Mengulang proses sampai konfigurasi valid ditemukan.
		var composition: Array[int] = [0, 0, 0] # Menyiapkan komposisi awal tanpa NPC.
		var total: int = rng.randi_range(NPC_COUNT_MIN, NPC_COUNT_MAX) # Menentukan jumlah NPC secara acak.

		for i in range(total): # Mengulang sebanyak jumlah NPC yang ditentukan.
			var type_index: int = rng.randi_range(0, 2) # Memilih tipe NPC secara acak.
			composition[type_index] += 1 # Menambahkan satu NPC pada tipe terpilih.

		var weapon: String = WEAPONS[ # Memilih senjata secara acak dari daftar.
			rng.randi_range(0, WEAPONS.size() - 1) # Menentukan indeks senjata secara acak.
		] # Mengakhiri pemilihan senjata.
		var armor: String = ARMORS[ # Memilih armor secara acak dari daftar.
			rng.randi_range(0, ARMORS.size() - 1) # Menentukan indeks armor secara acak.
		] # Mengakhiri pemilihan armor.

		configuration = NPCConfiguration.new(composition, weapon, armor) # Membuat konfigurasi berdasarkan hasil acak.

		if validate_configuration(configuration): # Memeriksa apakah konfigurasi yang dibuat valid.
			return configuration # Mengembalikan konfigurasi jika valid.

	return configuration # Mengembalikan konfigurasi yang tersimpan.


# MEMILIH SATU NEIGHBOUR SECARA ACAK SERAGAM
# RNG diberikan oleh pemanggil agar bisa dipakai bersama oleh seluruh algoritma dalam satu run.
func random_neighbour( # Membuat fungsi untuk memilih satu konfigurasi tetangga secara acak.
	configuration: NPCConfiguration, # Menerima konfigurasi NPC saat ini.
	rng: RandomNumberGenerator # Menerima generator angka acak.
) -> NPCConfiguration: # Mengembalikan satu konfigurasi tetangga.
	var neighbours: Array[NPCConfiguration] = get_neighbours(configuration) # Mengambil seluruh konfigurasi tetangga.

	if neighbours.is_empty(): # Memeriksa apakah tidak ada konfigurasi tetangga.
		return copy_configuration(configuration) # Mengembalikan salinan konfigurasi saat ini jika tidak ada tetangga.

	var index: int = rng.randi_range(0, neighbours.size() - 1) # Memilih indeks tetangga secara acak.
	return neighbours[index] # Mengembalikan konfigurasi tetangga yang terpilih.
