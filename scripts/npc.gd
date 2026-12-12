
extends CharacterBody2D # Membuat NPC bisa bergerak dan bertabrakan dengan objek lain.

const UCS = preload("res://scripts/ucs.gd") # Mengambil script algoritma UCS.
const ASTAR = preload("res://scripts/astar.gd") # Mengambil script algoritma A*.
const HEURISTIC = preload("res://scripts/heuristic.gd") # Mengambil script perhitungan heuristic.

const SPEED = 110.0 # Mengatur kecepatan gerak NPC.
const REPLAN_INTERVAL = 0.25 # Mengatur jeda pencarian jalan ulang.

enum PathfindingMode { # Menyediakan pilihan algoritma pencarian jalan.
	UCS, # Menggunakan algoritma Uniform Cost Search.
	ASTAR_MANHATTAN, # Menggunakan A* dengan heuristic Manhattan.
	ASTAR_EUCLIDEAN # Menggunakan A* dengan heuristic Euclidean.
}

@export var pathfinding_mode: PathfindingMode = PathfindingMode.UCS # Menentukan algoritma awal NPC.

var grid # Menyimpan referensi Grid untuk membaca posisi cell.
var player # Menyimpan referensi Player.
var ucs # Menyimpan objek algoritma UCS.
var astar # Menyimpan objek algoritma A*.
var heuristic # Menyimpan objek heuristic untuk A*.

var current_target: Node2D # Menyimpan objek yang sedang dikejar NPC.
var target_position: Vector2 = Vector2.ZERO # Menyimpan koordinat tujuan NPC.
var has_target_position: bool = false # Menandai apakah NPC memakai target berupa koordinat.

var agent_instruction: Dictionary = {} # Menyimpan instruksi yang diterima dari Coordinator.
var is_holding: bool = false # Menandai apakah NPC sedang diperintahkan berhenti.

var current_path: Array[Vector2i] = [] # Menyimpan jalur yang harus dilewati NPC.
var expanded_nodes: Array[Vector2i] = [] # Menyimpan cell yang diperiksa algoritma.
var path_index: int = 0 # Menyimpan urutan cell yang sedang dituju NPC.

var replan_timer: float = 0.0 # Menghitung waktu sebelum pencarian jalan berikutnya.
var last_target_cell: Vector2i = Vector2i(-999, -999) # Menyimpan posisi target sebelumnya.

var path_status: String = "INITIALIZING" # Menyimpan status pergerakan NPC.

var total_expanded_nodes: int = 0 # Menghitung seluruh node yang diperiksa sejak awal.
var total_path_nodes: int = 0 # Menghitung jumlah node jalan yang sudah dilewati.
var total_path_cost: float = 0.0 # Menghitung total biaya gerakan NPC.
var total_replans: int = 0 # Menghitung berapa kali NPC mencari jalan ulang.

var last_search_cost: float = INF # Menyimpan biaya pencarian jalan terakhir.
var last_search_expanded: int = 0 # Menyimpan jumlah node yang diperiksa pada pencarian terakhir.
var last_search_path_nodes: int = 0 # Menyimpan jumlah node pada jalur terakhir.
var last_start_cell: Vector2i = Vector2i(-1, -1) # Menyimpan posisi awal pencarian terakhir.
var last_goal_cell: Vector2i = Vector2i(-1, -1) # Menyimpan posisi tujuan pencarian terakhir.


func apply_selected_pathfinding() -> void: # Mengambil algoritma yang dipilih dari menu.
	match Global.selected_pathfinding: # Memeriksa pilihan algoritma dari Global.
		"ucs": # Jika pemain memilih UCS.
			pathfinding_mode = PathfindingMode.UCS # Mengaktifkan algoritma UCS.
		"astar_manhattan": # Jika pemain memilih A* Manhattan.
			pathfinding_mode = PathfindingMode.ASTAR_MANHATTAN # Mengaktifkan A* Manhattan.
		"astar_euclidean": # Jika pemain memilih A* Euclidean.
			pathfinding_mode = PathfindingMode.ASTAR_EUCLIDEAN # Mengaktifkan A* Euclidean.
		_: # Jika pilihan tidak ditemukan.
			print("Pilihan menu belum tersedia, menggunakan Inspector: ", get_mode_name()) # Menggunakan pilihan dari Inspector.

	print("ALGORITHM SELECTED: ", get_mode_name()) # Menampilkan algoritma yang sedang digunakan.


func _ready(): # Menyiapkan NPC ketika pertama kali muncul di game.
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING # Mengatur mode gerakan NPC agar cocok untuk pergerakan bebas.
	apply_selected_pathfinding() # Mengambil algoritma yang dipilih pemain.

	grid = get_parent().get_node_or_null("Grid") # Mengambil node Grid dari parent NPC.
	player = get_parent().get_node_or_null("Player") # Mengambil node Player dari parent NPC.

	if grid == null: # Memeriksa apakah Grid berhasil ditemukan.
		push_warning("Grid tidak ditemukan!") # Menampilkan peringatan jika Grid tidak ada.
		return # Menghentikan proses persiapan NPC.

	if is_instance_valid(player): # Memeriksa apakah Player tersedia.
		current_target = player # Menjadikan Player sebagai target awal NPC.

	ucs = UCS.new(grid) # Membuat objek UCS dengan menggunakan Grid.
	astar = AStarSearch.new() # Membuat objek algoritma A*.
	heuristic = Heuristic.new() # Membuat objek heuristic untuk A*.

	print("") # Memberikan jarak pada tampilan output.
	print("================================") # Menampilkan garis pembatas.
	print("          NPC READY") # Menandakan NPC sudah siap.
	print("================================") # Menampilkan garis pembatas.
	print("NPC position    : ", global_position) # Menampilkan posisi awal NPC.
	print("Player position : ", player.global_position if is_instance_valid(player) else "NOT FOUND") # Menampilkan posisi Player jika tersedia.
	print("Algorithm       : ", get_mode_name()) # Menampilkan algoritma yang dipakai.
	print("================================") # Menampilkan garis pembatas.

	if is_instance_valid(current_target): # Memeriksa apakah NPC sudah memiliki target.
		update_path() # Memulai pencarian jalan menuju target.


func _physics_process(delta): # Mengatur pergerakan NPC setiap physics frame.
	if grid == null: # Memeriksa apakah Grid tersedia.
		velocity = Vector2.ZERO # Menghentikan pergerakan jika Grid tidak ada.
		return # Menghentikan proses physics.

	if is_holding: # Memeriksa apakah NPC sedang diperintahkan untuk berhenti.
		velocity = Vector2.ZERO # Menghentikan gerakan NPC.
		return # Menghentikan proses physics sementara.

	if not has_target_position and not is_instance_valid(current_target): # Memeriksa apakah NPC tidak memiliki target.
		velocity = Vector2.ZERO # Menghentikan NPC jika target tidak tersedia.
		return # Menghentikan proses physics.

	replan_timer -= delta # Mengurangi waktu tunggu pencarian jalan ulang.

	var target_cell = grid.world_to_cell(get_current_target_position()) # Mengubah posisi target menjadi koordinat cell.

	if target_cell != last_target_cell: # Memeriksa apakah target berpindah cell.
		last_target_cell = target_cell # Menyimpan posisi cell target terbaru.
		replan_timer = REPLAN_INTERVAL # Mengatur ulang waktu pencarian jalan.
		update_path() # Mencari jalan baru menuju target.

	elif replan_timer <= 0.0 and current_path.is_empty(): # Memeriksa apakah jalan kosong dan waktu pencarian habis.
		replan_timer = REPLAN_INTERVAL # Mengatur ulang waktu pencarian.
		update_path() # Mencoba mencari jalan kembali.

	follow_path() # Menggerakkan NPC mengikuti jalan yang ditemukan.


func receive_instruction(instruction: Dictionary) -> void: # Menerima perintah dari Coordinator Agent.
	if instruction.is_empty(): # Memeriksa apakah instruksi yang diterima kosong.
		return # Mengabaikan instruksi kosong.

	agent_instruction = instruction.duplicate(true) # Menyimpan salinan instruksi agar data aslinya tidak berubah.

	var target_type = str(instruction.get("target_type", "PLAYER")).to_upper() # Mengambil jenis target dan mengubahnya menjadi huruf kapital.

	match target_type: # Memeriksa jenis instruksi yang diterima.
		"PLAYER": # Jika Coordinator memerintahkan NPC mengejar Player.
			if not is_instance_valid(player): # Memeriksa apakah Player masih tersedia.
				push_warning("Player tidak ditemukan!") # Menampilkan peringatan jika Player tidak tersedia.
				return # Menghentikan proses penerimaan instruksi.

			current_target = player # Menjadikan Player sebagai target NPC.
			has_target_position = false # Menonaktifkan target berupa koordinat.
			is_holding = false # Mengaktifkan kembali pergerakan NPC.

		"POSITION": # Jika Coordinator memberikan target berupa koordinat.
			var position_data = instruction.get("target_position", instruction.get("position", null)) # Mengambil posisi dari dua format instruksi.

			if position_data is Vector2: # Memeriksa apakah posisi sudah berbentuk Vector2.
				target_position = position_data # Menyimpan posisi tujuan secara langsung.
			elif position_data is Dictionary: # Memeriksa apakah posisi berbentuk Dictionary.
				target_position = Vector2( # Mengubah data koordinat menjadi Vector2.
					float(position_data.get("x", 0.0)), # Mengambil koordinat X.
					float(position_data.get("y", 0.0)) # Mengambil koordinat Y.
				)
			else: # Jika format posisi tidak sesuai.
				push_warning("Format posisi target tidak valid!") # Menampilkan peringatan format posisi.
				return # Menghentikan proses penerimaan instruksi.

			current_target = null # Menghapus target berupa objek.
			has_target_position = true # Mengaktifkan target berupa koordinat.
			is_holding = false # Mengaktifkan kembali pergerakan NPC.

		"HOLD": # Jika Coordinator memerintahkan NPC untuk berhenti.
			hold_position() # Menghentikan NPC sementara.
			print("NPC menerima instruksi: HOLD") # Menampilkan instruksi yang diterima.
			return # Menghentikan proses penerimaan instruksi.

		_: # Jika jenis instruksi tidak dikenal.
			push_warning("Instruksi target tidak dikenal: " + target_type) # Menampilkan peringatan jenis instruksi.
			return # Mengabaikan instruksi yang tidak dikenal.

	last_target_cell = Vector2i(-999, -999) # Mengosongkan catatan posisi target sebelumnya.
	replan_timer = 0.0 # Memaksa NPC mencari jalan tanpa menunggu.
	current_path.clear() # Menghapus jalur lama yang sudah tidak digunakan.
	update_path() # Mencari jalur baru berdasarkan instruksi.
	print("NPC menerima instruksi: ", target_type) # Menampilkan jenis instruksi yang diterima.


func get_current_target_position() -> Vector2: # Mengambil posisi target yang sedang digunakan NPC.
	if has_target_position: # Memeriksa apakah target berupa koordinat.
		return target_position # Mengembalikan koordinat tujuan.

	if is_instance_valid(current_target): # Memeriksa apakah objek target masih tersedia.
		return current_target.global_position # Mengambil posisi global objek target.

	if is_instance_valid(player): # Memeriksa apakah Player masih tersedia.
		return player.global_position # Menggunakan Player sebagai target cadangan.

	return global_position # Menggunakan posisi NPC sendiri jika tidak ada target.


func set_target_node(target: Node2D) -> void: # Mengatur target NPC berupa objek lain.
	if not is_instance_valid(target): # Memeriksa apakah objek target tersedia.
		push_warning("Target NPC tidak valid!") # Menampilkan peringatan jika target tidak valid.
		return # Menghentikan proses pengaturan target.

	current_target = target # Menyimpan objek sebagai target baru.
	has_target_position = false # Menonaktifkan target berupa koordinat.
	is_holding = false # Mengaktifkan kembali pergerakan NPC.
	last_target_cell = Vector2i(-999, -999) # Menghapus catatan posisi target lama.
	replan_timer = 0.0 # Memaksa NPC mencari jalan baru.
	current_path.clear() # Menghapus jalur yang sudah tidak digunakan.
	update_path() # Mencari jalan menuju objek target baru.


func set_target_position(position: Vector2) -> void: # Mengatur target NPC berdasarkan koordinat.
	current_target = null # Menghapus target berupa objek.
	target_position = position # Menyimpan koordinat tujuan baru.
	has_target_position = true # Mengaktifkan target berupa koordinat.
	is_holding = false # Mengaktifkan kembali pergerakan NPC.
	last_target_cell = Vector2i(-999, -999) # Menghapus catatan posisi target sebelumnya.
	replan_timer = 0.0 # Memaksa NPC mencari jalan baru.
	current_path.clear() # Menghapus jalur lama.
	update_path() # Mencari jalan menuju koordinat baru.


func hold_position() -> void: # Menghentikan pergerakan NPC sementara.
	is_holding = true # Mengaktifkan status berhenti.
	current_path.clear() # Menghapus jalur yang sedang digunakan.
	path_index = 0 # Mengembalikan urutan jalur ke awal.
	velocity = Vector2.ZERO # Menghentikan kecepatan NPC.
	path_status = "HOLDING" # Mengubah status NPC menjadi HOLDING.


func resume_movement() -> void: # Melanjutkan pergerakan NPC setelah diperintahkan berhenti.
	if not is_holding: # Memeriksa apakah NPC memang sedang berhenti.
		return # Menghentikan proses jika NPC tidak sedang HOLD.

	is_holding = false # Menonaktifkan status berhenti.
	last_target_cell = Vector2i(-999, -999) # Menghapus catatan posisi target sebelumnya.
	replan_timer = 0.0 # Memaksa NPC mencari jalan baru.
	update_path() # Mencari jalan kembali menuju target aktif.


func update_path(): # Mencari jalan dari posisi NPC menuju target aktif.
	if grid == null or is_holding: # Memeriksa apakah Grid tidak tersedia atau NPC sedang berhenti.
		return # Menghentikan pencarian jalan.

	total_replans += 1 # Menambahkan jumlah pencarian jalan yang dilakukan.
	replan_timer = REPLAN_INTERVAL # Mengatur waktu pencarian jalan berikutnya.

	var start = grid.world_to_cell(global_position) # Mengubah posisi NPC menjadi cell awal.
	var goal = grid.world_to_cell(get_current_target_position()) # Mengubah posisi target menjadi cell tujuan.

	print("") # Memberikan jarak pada tampilan output.
	print("========== NEW PATH SEARCH ==========") # Menandakan pencarian jalan baru.
	print("Algorithm : ", get_mode_name()) # Menampilkan algoritma yang digunakan.
	print("Start     : ", start) # Menampilkan posisi awal NPC.
	print("Goal      : ", goal) # Menampilkan posisi tujuan NPC.

	if not grid.is_inside_grid(start): # Memeriksa apakah posisi awal berada di dalam Grid.
		path_status = "START OUTSIDE GRID" # Mengubah status jika posisi awal di luar Grid.
		current_path.clear() # Menghapus jalur lama.
		velocity = Vector2.ZERO # Menghentikan gerakan NPC.
		return # Menghentikan pencarian jalan.

	if not grid.is_inside_grid(goal): # Memeriksa apakah posisi target berada di dalam Grid.
		path_status = "GOAL OUTSIDE GRID" # Mengubah status jika target di luar Grid.
		current_path.clear() # Menghapus jalur lama.
		velocity = Vector2.ZERO # Menghentikan gerakan NPC.
		return # Menghentikan pencarian jalan.

	var search_start = start # Menyimpan posisi awal pencarian.

	if not grid.is_walkable(search_start): # Memeriksa apakah posisi awal bisa dilewati.
		search_start = find_nearest_walkable(start) # Mencari cell terdekat yang bisa dilewati.

		if search_start == Vector2i(-999, -999): # Memeriksa apakah cell yang bisa dilewati tidak ditemukan.
			path_status = "NO WALKABLE START" # Mengubah status pencarian.
			current_path.clear() # Menghapus jalur lama.
			velocity = Vector2.ZERO # Menghentikan gerakan NPC.
			return # Menghentikan pencarian jalan.

	if not grid.is_walkable(goal): # Memeriksa apakah posisi target bisa dilewati.
		path_status = "TARGET ON OBSTACLE" # Mengubah status jika target berada di obstacle.
		current_path.clear() # Menghapus jalur lama.
		velocity = Vector2.ZERO # Menghentikan gerakan NPC.
		return # Menghentikan pencarian jalan.

	var result: Dictionary = {} # Menyiapkan tempat untuk menyimpan hasil pencarian.

	match pathfinding_mode: # Memeriksa algoritma yang akan digunakan.
		PathfindingMode.UCS: # Jika algoritma yang dipilih adalah UCS.
			print("RUNNING UCS...") # Menampilkan proses UCS.
			result = ucs.find_path(search_start, goal) # Mencari jalan menggunakan UCS.

		PathfindingMode.ASTAR_MANHATTAN: # Jika algoritma yang dipilih adalah A* Manhattan.
			print("RUNNING A* MANHATTAN...") # Menampilkan proses A* Manhattan.
			heuristic.heuristic_type = "Manhattan" # Mengatur heuristic menjadi Manhattan.
			result = astar.find_path(grid, search_start, goal, heuristic) # Mencari jalan menggunakan A* Manhattan.

		PathfindingMode.ASTAR_EUCLIDEAN: # Jika algoritma yang dipilih adalah A* Euclidean.
			print("RUNNING A* EUCLIDEAN...") # Menampilkan proses A* Euclidean.
			heuristic.heuristic_type = "Euclidean" # Mengatur heuristic menjadi Euclidean.
			result = astar.find_path(grid, search_start, goal, heuristic) # Mencari jalan menggunakan A* Euclidean.

	if result.is_empty(): # Memeriksa apakah algoritma tidak memberikan hasil.
		path_status = "NO RESULT" # Mengubah status pencarian.
		current_path.clear() # Menghapus jalur lama.
		velocity = Vector2.ZERO # Menghentikan gerakan NPC.
		return # Menghentikan proses pencarian.

	var new_path = result.get("path", []) # Mengambil jalur hasil pencarian.
	var new_cost = result.get("path_cost", result.get("cost", INF)) # Mengambil biaya dari dua kemungkinan nama properti.
	var new_expanded_nodes = result.get("expanded_nodes", []) # Mengambil daftar node yang diperiksa.
	var new_expanded_count = result.get("expanded_count", new_expanded_nodes.size()) # Mengambil jumlah node yang diperiksa.

	if new_path.is_empty(): # Memeriksa apakah jalur tidak ditemukan.
		print("NO PATH FOUND") # Menampilkan pesan bahwa jalur tidak ditemukan.
		path_status = "NO PATH" # Mengubah status pencarian.
		current_path.clear() # Menghapus jalur lama.
		velocity = Vector2.ZERO # Menghentikan gerakan NPC.
		return # Menghentikan proses pencarian.

	current_path.clear() # Menghapus jalur sebelumnya sebelum menyimpan jalur baru.

	for cell in new_path: # Mengambil setiap cell dari jalur hasil pencarian.
		current_path.append(cell) # Menyimpan cell ke dalam jalur NPC.

	expanded_nodes.clear() # Menghapus daftar node hasil pencarian sebelumnya.

	for cell in new_expanded_nodes: # Mengambil setiap node yang diperiksa algoritma.
		expanded_nodes.append(cell) # Menyimpan node yang diperiksa.

	last_search_cost = float(new_cost) # Menyimpan biaya pencarian terakhir.
	last_search_expanded = int(new_expanded_count) # Menyimpan jumlah node yang diperiksa.
	last_search_path_nodes = current_path.size() # Menyimpan jumlah cell pada jalur terakhir.
	last_start_cell = search_start # Menyimpan posisi awal pencarian.
	last_goal_cell = goal # Menyimpan posisi tujuan pencarian.

	total_expanded_nodes += new_expanded_count # Menambahkan node yang diperiksa ke statistik kumulatif.
	path_status = "CHASING" # Mengubah status NPC menjadi sedang mengejar target.
	last_target_cell = goal # Menyimpan cell target agar tidak mencari ulang tanpa perubahan posisi.

	path_index = 0 # Memulai pembacaan jalur dari cell pertama.
	var closest_distance = INF # Menyimpan jarak terdekat antara NPC dan cell jalur.

	for i in range(current_path.size()): # Memeriksa seluruh cell pada jalur yang ditemukan.
		var point = grid.to_global(grid.cell_to_world(current_path[i])) # Mengubah posisi cell lokal menjadi global.
		var distance = global_position.distance_to(point) # Menghitung jarak NPC ke cell tersebut.

		if distance < closest_distance: # Memeriksa apakah cell ini lebih dekat dari cell sebelumnya.
			closest_distance = distance # Menyimpan jarak terdekat yang baru.
			path_index = i # Menyimpan urutan cell terdekat.

	if path_index < current_path.size() - 1: # Memeriksa apakah masih ada cell setelah posisi terdekat.
		path_index += 1 # Mengarahkan NPC ke cell berikutnya agar tidak mundur.

	print("") # Memberikan jarak pada tampilan output.
	print("========== PATH FOUND ==========") # Menandakan jalur berhasil ditemukan.
	print("Search Cost      : ", last_search_cost) # Menampilkan biaya pencarian.
	print("Search Expanded  : ", last_search_expanded) # Menampilkan node yang diperiksa pada pencarian terakhir.
	print("TOTAL Expanded   : ", total_expanded_nodes) # Menampilkan total node yang diperiksa.
	print("Current Path     : ", current_path) # Menampilkan jalur yang ditemukan.
	print("================================") # Menampilkan garis pembatas.


func follow_path(): # Menggerakkan NPC mengikuti jalur yang sudah ditemukan.
	if current_path.is_empty(): # Memeriksa apakah jalur yang tersedia kosong.
		velocity = Vector2.ZERO # Menghentikan gerakan NPC.
		return # Menghentikan proses pergerakan.

	if path_index >= current_path.size(): # Memeriksa apakah seluruh cell sudah dilewati.
		velocity = Vector2.ZERO # Menghentikan NPC setelah mencapai akhir jalur.
		return # Menghentikan proses pergerakan.

	var target_cell = current_path[path_index] # Mengambil cell yang sedang dituju NPC.
	var target_world_position = grid.to_global(grid.cell_to_world(target_cell)) # Mengubah posisi cell lokal menjadi koordinat global.

	if global_position.distance_to(target_world_position) < 6.0: # Memeriksa apakah NPC sudah dekat dengan cell tujuan.
		total_path_nodes += 1 # Menambahkan jumlah cell yang benar-benar dilewati.
		total_path_cost += 1.0 # Menambahkan biaya gerakan sebesar satu.
		path_index += 1 # Berpindah ke cell berikutnya.

		if path_index >= current_path.size(): # Memeriksa apakah seluruh jalur sudah selesai.
			velocity = Vector2.ZERO # Menghentikan gerakan NPC.
		return # Mengakhiri proses pada frame ini.

	var direction = global_position.direction_to(target_world_position) # Menghitung arah gerak menuju cell tujuan.
	velocity = direction * SPEED # Mengatur kecepatan NPC berdasarkan arah geraknya.

	var collision = move_and_collide(velocity * get_physics_process_delta_time()) # Menggerakkan NPC dan memeriksa tabrakan.

	if collision: # Memeriksa apakah NPC menabrak objek lain.
		var collider = collision.get_collider() # Mengambil objek yang bertabrakan dengan NPC.
		print("NPC COLLISION: ", collider.name) # Menampilkan nama objek yang ditabrak.

		if collider.name == "Player": # Memeriksa apakah objek yang ditabrak adalah Player.
			path_status = "CAUGHT PLAYER" # Mengubah status NPC menjadi berhasil menangkap Player.
			velocity = Vector2.ZERO # Menghentikan gerakan NPC.

			print("") # Memberikan jarak pada tampilan output.
			print("================================") # Menampilkan garis pembatas.
			print("       PLAYER CAUGHT") # Menampilkan pesan Player tertangkap.
			print("================================") # Menampilkan garis pembatas.
			print("Algorithm          : ", get_mode_name()) # Menampilkan algoritma yang digunakan.
			print("Total Path Cost    : ", total_path_cost) # Menampilkan total biaya gerakan.
			print("Total Path Nodes   : ", total_path_nodes) # Menampilkan total cell yang dilewati.
			print("Total Expanded     : ", total_expanded_nodes) # Menampilkan total node yang diperiksa.
			print("Total Replans      : ", total_replans) # Menampilkan jumlah pencarian ulang.
			print("================================") # Menampilkan garis pembatas.
			return # Menghentikan proses pergerakan.

		if collider.name == "Obstacle" or collider.is_in_group("obstacles"): # Memeriksa apakah NPC menabrak obstacle.
			print("NPC MENABRAK OBSTACLE -> REPLAN") # Menampilkan pesan bahwa NPC akan mencari jalan baru.
			path_status = "REPLANNING" # Mengubah status NPC menjadi mencari jalan ulang.
			current_path.clear() # Menghapus jalur yang terhalang.
			path_index = 0 # Mengembalikan indeks jalur ke awal.
			replan_timer = 0.0 # Memaksa NPC mencari jalan baru pada physics frame berikutnya.


func find_nearest_walkable(start: Vector2i) -> Vector2i: # Mencari cell terdekat yang bisa dilewati NPC.
	if grid.is_walkable(start): # Memeriksa apakah cell awal bisa dilewati.
		return start # Menggunakan cell awal jika tidak ada obstacle.

	for radius in range(1, 5): # Memeriksa area sekitar NPC dari radius satu sampai empat.
		for y in range(-radius, radius + 1): # Memeriksa posisi cell berdasarkan sumbu Y.
			for x in range(-radius, radius + 1): # Memeriksa posisi cell berdasarkan sumbu X.
				var candidate = start + Vector2i(x, y) # Menghitung posisi cell yang sedang diperiksa.

				if not grid.is_inside_grid(candidate): # Memeriksa apakah cell masih berada di dalam Grid.
					continue # Melewati cell jika berada di luar Grid.

				if grid.is_walkable(candidate): # Memeriksa apakah cell bisa dilewati.
					return candidate # Mengembalikan cell pertama yang ditemukan dan bisa dilewati.

	return Vector2i(-999, -999) # Mengembalikan tanda bahwa cell yang bisa dilewati tidak ditemukan.


func get_mode_name() -> String: # Mengambil nama algoritma yang sedang digunakan NPC.
	match pathfinding_mode: # Memeriksa pilihan algoritma NPC.
		PathfindingMode.UCS: # Jika NPC menggunakan UCS.
			return "UCS" # Mengembalikan nama UCS.

		PathfindingMode.ASTAR_MANHATTAN: # Jika NPC menggunakan A* Manhattan.
			return "A* Manhattan" # Mengembalikan nama A* Manhattan.

		PathfindingMode.ASTAR_EUCLIDEAN: # Jika NPC menggunakan A* Euclidean.
			return "A* Euclidean" # Mengembalikan nama A* Euclidean.

	return "UNKNOWN" # Mengembalikan UNKNOWN jika algoritma tidak dikenali.
