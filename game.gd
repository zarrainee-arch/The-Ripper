
extends Node2D

# Pengaturan area permainan
const SAFE_HOUSE_CELL = Vector2i(30, 16)
const SAFE_HOUSE_DISTANCE = 20.0
const CATCH_DISTANCE = 30.0
const BATTLE_TRIGGER_DISTANCE = 120.0
const SPAWN_SEARCH_RADIUS = 12
const MIN_SPAWN_DISTANCE = 48.0
const BATTLE_ENEMY_SPACING = 64.0

# Komposisi NPC: Street Thug, Knife Thug, Heavy Enforcer
var player: CharacterBody2D
var npc: CharacterBody2D
var npcs: Array[CharacterBody2D] = []
var npc_templates: Array[CharacterBody2D] = []

# Data utama permainan
var grid
var game_over := false
var game_message
var battle_system
var battle_ui
var battle_started := false

# Posisi awal Player dan NPC
var player_original_position: Vector2
var npc_original_position: Vector2
var used_spawn_cells: Array[Vector2i] = []

# Data pembagian role NPC menggunakan CSP
var csp_solver: CSPRoleAssignment
var csp_result: Dictionary = {}
var npc_roles: Dictionary = {}


func _ready() -> void:
	# Ambil node utama permainan
	player = get_node("Player") as CharacterBody2D
	npc = get_node("NPC") as CharacterBody2D
	grid = get_node("Grid")
	battle_system = get_node("BattleSystem")
	battle_ui = get_node("BattleUI")
	game_message = get_node_or_null("CanvasLayer/GameMessage")

	# Hubungkan signal konfirmasi dari BattleUI
	battle_ui.return_to_menu_requested.connect(_on_return_to_menu_requested)

	# Simpan template NPC yang akan digunakan
	npc_templates = [
		get_node("NPC") as CharacterBody2D,
		get_node("Knife") as CharacterBody2D,
		get_node("Heavy") as CharacterBody2D
	]

	# Simpan posisi awal setiap template NPC
	var template_positions: Array[Vector2] = []

	for template in npc_templates:
		template_positions.append(template.global_position)
		template.visible = false
		template.set_physics_process(false)

	# Bersihkan data NPC dan siapkan solver CSP
	npcs.clear()
	csp_solver = CSPRoleAssignment.new()

	# Jalankan pengujian CSP
	var tester := CSPRoleAssignment.new()
	tester.run_csp_tests()

	# Buat NPC sesuai komposisi konfigurasi
	spawn_configured_npcs(template_positions)

	# Sembunyikan BattlePlayer saat eksplorasi
	var battle_player = player.get_node_or_null("BattlePlayer")
	if battle_player:
		battle_player.visible = false

	# Kosongkan pesan permainan
	if game_message:
		game_message.text = ""

	print("GAME READY")
	print("NPC count: ", npcs.size())


func get_configuration_composition() -> Array:
	# Ambil root scene tree
	var root = get_tree().root

	# Prioritaskan konfigurasi hasil optimasi
	if root.has_meta("optimization_result"):
		var result = root.get_meta("optimization_result")
		if result != null and result.best_configuration != null:
			return result.best_configuration.composition.duplicate()

	# Gunakan konfigurasi awal jika hasil optimasi tidak ada
	if root.has_meta("initial_configuration"):
		var config = root.get_meta("initial_configuration")
		if config != null:
			return config.composition.duplicate()

	# Gunakan konfigurasi battle jika tersedia
	if root.has_meta("battle_configuration"):
		var config = root.get_meta("battle_configuration")
		if config != null:
			return config.composition.duplicate()

	# Kembalikan array kosong jika konfigurasi tidak ditemukan
	return []


func solve_csp_roles(composition: Array) -> void:
	# Bersihkan hasil pembagian role sebelumnya
	npc_roles.clear()
	csp_result.clear()

	# Buat solver jika belum tersedia
	if csp_solver == null:
		csp_solver = CSPRoleAssignment.new()

	# Buat konfigurasi NPC untuk proses CSP
	var configuration = LocalSearch.NPCConfiguration.new(
		composition,
		"Knife",
		"Street Clothes"
	)

	# Jalankan proses penyelesaian CSP
	csp_result = csp_solver.solve(configuration)

	# Periksa apakah proses CSP berhasil
	if not csp_result.get("success", false):
		push_warning(
			"CSP gagal menentukan role NPC: " +
			str(csp_result.get("message", "Unknown error"))
		)
		return

	# Simpan hasil pembagian role NPC
	npc_roles = csp_result.get("assignments", {}).duplicate()

	print("=== CSP ROLE ASSIGNMENT ===")
	print("Assignments: ", npc_roles)


func spawn_configured_npcs(template_positions: Array[Vector2]) -> void:
	# Ambil komposisi NPC dari konfigurasi
	var composition: Array = get_configuration_composition()

	# Pastikan konfigurasi NPC tersedia
	if composition.size() < 3:
		push_warning(
			"Konfigurasi NPC tidak ditemukan. " +
			"Pastikan game dibuka melalui alur hasil optimasi."
		)
		return

	# Jalankan CSP sebelum NPC dibuat
	solve_csp_roles(composition)

	# Bersihkan data spawn sebelumnya
	used_spawn_cells.clear()
	npcs.clear()

	# Siapkan daftar ID role NPC
	var spawned_role_ids: Array[String] = []
	var csp_role_index := 1

	# Buat NPC berdasarkan komposisi konfigurasi
	for type_index in range(3):
		var template: CharacterBody2D = npc_templates[type_index]
		var amount := int(composition[type_index])

		# Buat NPC sesuai jumlah setiap tipe
		for i in range(amount):
			# Buat ID NPC sesuai urutan CSP
			var csp_id := "NPC-%02d" % csp_role_index
			csp_role_index += 1

			# Ambil posisi awal template NPC
			var origin_cell: Vector2i = grid.world_to_cell(
				template_positions[type_index]
			)

			# Cari lokasi spawn yang aman
			var spawn_cell := find_spawn_cell(origin_cell)

			# Lewati NPC jika lokasi spawn tidak ditemukan
			if spawn_cell == Vector2i(-999, -999):
				push_warning(
					"Tidak ada sel spawn yang ditemukan untuk " +
					template.name
				)
				continue

			var enemy: CharacterBody2D

			# Gunakan template untuk NPC pertama
			if i == 0:
				enemy = template
			else:
				# Gandakan template untuk NPC berikutnya
				enemy = template.duplicate() as CharacterBody2D

				# Lewati jika proses duplikasi gagal
				if enemy == null:
					push_error("Gagal menduplikasi " + template.name)
					continue

				# Berikan nama berbeda pada NPC hasil duplikasi
				enemy.name = "%s_%d" % [template.name, i + 1]

			# Atur posisi NPC pada lokasi spawn
			enemy.position = grid.to_local(
				grid.cell_to_world(spawn_cell)
			)

			# Masukkan NPC hasil duplikasi ke scene
			if i > 0:
				add_child(enemy)

			# Aktifkan NPC yang berhasil dibuat
			enemy.visible = true
			enemy.set_physics_process(true)

			# Masukkan NPC ke grup battle enemy
			if not enemy.is_in_group("battle_enemies"):
				enemy.add_to_group("battle_enemies")

			# Simpan data NPC yang berhasil dibuat
			npcs.append(enemy)
			spawned_role_ids.append(csp_id)
			used_spawn_cells.append(spawn_cell)

	# Hubungkan role CSP ke setiap NPC
	for i in range(npcs.size()):
		var enemy: CharacterBody2D = npcs[i]
		var role_id: String = spawned_role_ids[i]
		var role: String = str(npc_roles.get(role_id, "UNASSIGNED"))

		# Simpan ID dan role pada metadata NPC
		enemy.set_meta("planning_id", role_id)
		enemy.set_meta("planning_role", role)

		# Tampilkan label role di atas NPC
		add_role_label(enemy, role)

	# Sembunyikan template yang tidak digunakan
	for template in npc_templates:
		if not npcs.has(template):
			template.visible = false
			template.set_physics_process(false)

	# Gunakan NPC pertama sebagai referensi utama
	if not npcs.is_empty():
		npc = npcs[0]

	print("=== NPC SPAWNED ===")
	print("Composition: ", composition)
	print("Total NPC: ", npcs.size())
	print("Spawn cells: ", used_spawn_cells)
	print("NPC roles: ", npc_roles)


func add_role_label(enemy: CharacterBody2D, role: String) -> void:
	# Pastikan NPC tersedia
	if enemy == null:
		return

	# Ambil label role milik NPC
	var role_label = enemy.get_node_or_null("RoleLabel") as Label

	# Berhenti jika label tidak ditemukan
	if role_label == null:
		push_warning("RoleLabel tidak ditemukan pada " + enemy.name)
		return

	# Atur teks label sesuai role NPC
	role_label.text = role

	# Tambahkan garis tepi pada teks
	role_label.add_theme_color_override("font_outline_color", Color.BLACK)
	role_label.add_theme_constant_override("outline_size", 3)

	# Berikan warna khusus untuk Leader
	if role == "LEADER":
		role_label.add_theme_color_override("font_color", Color("#ffcc66"))
	else:
		# Gunakan warna putih untuk role lainnya
		role_label.add_theme_color_override("font_color", Color.WHITE)

	# Atur tampilan label agar tidak menghalangi interaksi
	role_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	role_label.z_index = 10
	role_label.visible = true


func find_spawn_cell(origin: Vector2i) -> Vector2i:
	# Ambil posisi Player dalam koordinat grid
	var player_cell: Vector2i = grid.world_to_cell(
		player.global_position
	)

	# Cari lokasi spawn dari radius terdekat
	for radius in range(SPAWN_SEARCH_RADIUS + 1):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				# Periksa sel yang berada di batas radius
				if maxi(absi(x), absi(y)) != radius:
					continue

				# Hitung posisi sel yang akan digunakan
				var candidate: Vector2i = (
					origin + Vector2i(x, y)
				)

				# Lewati sel di luar grid
				if not grid.is_inside_grid(candidate):
					continue

				# Lewati sel yang sudah digunakan
				if used_spawn_cells.has(candidate):
					continue

				# Jangan spawn tepat di posisi Player
				if candidate == player_cell:
					continue

				# Lewati sel yang tidak bisa dilewati
				if not grid.is_walkable(candidate):
					continue

				# Ambil posisi dunia dari sel kandidat
				var candidate_position: Vector2 = (
					grid.cell_to_world(candidate)
				)

				# Periksa jarak dengan NPC lain
				var too_close := false

				for existing_cell in used_spawn_cells:
					var existing_position: Vector2 = (
						grid.cell_to_world(existing_cell)
					)

					# Tolak lokasi yang terlalu dekat
					if candidate_position.distance_to(
						existing_position
					) < MIN_SPAWN_DISTANCE:
						too_close = true
						break

				# Cari sel lain jika lokasi terlalu dekat
				if too_close:
					continue

				# Kembalikan sel yang memenuhi syarat
				return candidate

	# Kembalikan nilai penanda jika tidak ada sel
	return Vector2i(-999, -999)


func _process(_delta: float) -> void:
	# Hentikan pengecekan saat game selesai atau battle aktif
	if game_over or battle_started:
		return

	# Periksa apakah Player mendekati NPC
	check_battle_trigger()

	# Hentikan proses jika battle dimulai
	if game_over or battle_started:
		return

	# Periksa apakah Player tertangkap NPC
	check_lose()

	# Hentikan proses jika game selesai
	if game_over:
		return

	# Periksa apakah Player mencapai Safe House
	check_win()


func check_win() -> void:
	# Ambil posisi Safe House
	var safe_house_position: Vector2 = (
		grid.cell_to_world(SAFE_HOUSE_CELL)
	)

	# Periksa jarak Player dengan Safe House
	if player.global_position.distance_to(
		safe_house_position
	) <= SAFE_HOUSE_DISTANCE:
		end_game("YOU ESCAPED!")


func check_lose() -> void:
	# Periksa jarak Player dengan setiap NPC
	for enemy in npcs:
		# Lewati NPC yang sudah tidak aktif
		if not is_instance_valid(enemy):
			continue

		# Periksa apakah NPC berhasil menangkap Player
		if player.global_position.distance_to(
			enemy.global_position
		) <= CATCH_DISTANCE:
			end_game("YOU GOT CAUGHT!")
			return


func end_game(message: String) -> void:
	# Tandai bahwa permainan sudah selesai
	game_over = true

	# Tampilkan pesan hasil permainan
	if game_message:
		game_message.text = message

	# Hentikan pergerakan Player
	if player:
		player.set_physics_process(false)

	# Hentikan pergerakan semua NPC
	for enemy in npcs:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)


func check_battle_trigger() -> void:
	# Periksa jarak Player dengan setiap NPC
	for enemy in npcs:
		# Lewati NPC yang sudah tidak aktif
		if not is_instance_valid(enemy):
			continue

		# Periksa apakah Player sudah dekat dengan NPC
		if player.global_position.distance_to(
			enemy.global_position
		) <= BATTLE_TRIGGER_DISTANCE:

			# Tandai bahwa battle sudah dimulai
			battle_started = true

			# Simpan posisi awal Player dan NPC
			player_original_position = player.global_position
			npc_original_position = enemy.global_position
			npc = enemy

			# Atur posisi karakter untuk battle
			set_battle_positions()

			# Hentikan pergerakan Player
			player.set_physics_process(false)

			# Hentikan pergerakan semua NPC
			for enemy_to_stop in npcs:
				enemy_to_stop.set_physics_process(false)

			# Mulai sistem battle
			battle_system.start_battle(npcs.size())

			# Tampilkan UI battle
			battle_ui.show_battle()

			print("=== BATTLE TRIGGERED ===")
			print("NPC in battle: ", npcs.size())
			return


func set_battle_positions() -> void:
	# Pastikan daftar NPC tidak kosong
	if npcs.is_empty():
		return

	# Hitung arah antara Player dan NPC
	var direction: Vector2 = (
		npc.global_position - player.global_position
	)

	# Gunakan arah default jika posisi keduanya sama
	if direction.length_squared() < 0.001:
		direction = Vector2.RIGHT
	else:
		# Normalisasi arah pergerakan
		direction = direction.normalized()

	# Hitung arah tegak lurus untuk formasi NPC
	var perpendicular := Vector2(
		-direction.y,
		direction.x
	)

	# Hitung titik tengah antara Player dan NPC
	var center: Vector2 = (
		player.global_position + npc.global_position
	) / 2.0

	# Pindahkan Player ke posisi battle
	player.global_position = center - direction * 55.0

	# Atur posisi setiap NPC dalam formasi
	var enemy_index := 0

	for enemy in npcs:
		# Lewati NPC yang sudah tidak aktif
		if not is_instance_valid(enemy):
			continue

		# Hitung baris dan kolom formasi NPC
		var row := enemy_index / 3
		var column := enemy_index % 3

		# Atur jarak NPC ke arah samping
		var side_offset: float = (
			(float(column) - 1.0) * BATTLE_ENEMY_SPACING
		)

		# Atur jarak NPC ke arah depan
		var forward_offset: float = (
			float(row) * BATTLE_ENEMY_SPACING
		)

		# Pindahkan NPC ke posisi formasi battle
		enemy.global_position = (
			center
			+ direction * (45.0 + forward_offset)
			+ perpendicular * side_offset
		)

		# Lanjutkan ke NPC berikutnya
		enemy_index += 1


func _unhandled_key_input(event: InputEvent) -> void:
	# Periksa apakah input berasal dari keyboard
	if event is InputEventKey:
		# Periksa tombol Space yang baru ditekan
		if event.pressed and not event.echo and event.keycode == KEY_SPACE:
			# Pastikan battle sedang berlangsung
			if battle_started and not game_over:
				# Tampilkan panel konfirmasi melalui BattleUI
				battle_ui.show_confirm_panel()

				# Tandai input sudah ditangani
				get_viewport().set_input_as_handled()


func _on_return_to_menu_requested() -> void:
	# Kembali ke Main Menu setelah pemain memilih YES
	get_tree().change_scene_to_file("res://main_menu.tscn")
