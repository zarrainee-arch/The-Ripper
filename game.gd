
extends Node2D

# Memuat script untuk sistem Multi-Agent.
const AGENT_CONTROLLER = preload("res://scripts/multi_agent/agent_controller.gd")
const COORDINATOR_AGENT = preload("res://scripts/multi_agent/coordinator_agent.gd")
const GROQ_LLM = preload("res://scripts/llm/groq_llm.gd")

# Pengaturan area permainan.
const SAFE_HOUSE_CELL = Vector2i(30, 16)
const SAFE_HOUSE_DISTANCE = 20.0
const CATCH_DISTANCE = 30.0
const BATTLE_TRIGGER_DISTANCE = 120.0
const SPAWN_SEARCH_RADIUS = 12
const MIN_SPAWN_DISTANCE = 48.0
const BATTLE_ENEMY_SPACING = 64.0

# Menyimpan referensi Player dan NPC.
var player: CharacterBody2D
var npc: CharacterBody2D
var npcs: Array[CharacterBody2D] = []
var npc_templates: Array[CharacterBody2D] = []

# Menyimpan data utama permainan.
var grid
var game_over := false
var game_message
var battle_system
var battle_ui
var battle_started := false

# Menyimpan posisi awal Player dan NPC.
var player_original_position: Vector2
var npc_original_position: Vector2
var used_spawn_cells: Array[Vector2i] = []

# Menyimpan data pembagian role menggunakan CSP.
var csp_solver: CSPRoleAssignment
var csp_result: Dictionary = {}
var npc_roles: Dictionary = {}

# Menyimpan data Agent Controller.
var agent_controller
var agent_assignment: Dictionary = {}

# Menyimpan Coordinator Agent.
var coordinator_agent

# Menyimpan sistem Groq LLM.
var groq_llm


func _ready() -> void:
	# Mengambil node utama dari scene.
	player = get_node("Player") as CharacterBody2D
	npc = get_node("NPC") as CharacterBody2D
	grid = get_node("Grid")
	battle_system = get_node("BattleSystem")
	battle_ui = get_node("BattleUI")
	game_message = get_node_or_null("CanvasLayer/GameMessage")

	# Menghubungkan signal BattleUI untuk kembali ke Main Menu.
	battle_ui.return_to_menu_requested.connect(_on_return_to_menu_requested)

	# Menyimpan template NPC yang akan digunakan.
	npc_templates = [
		get_node("NPC") as CharacterBody2D,
		get_node("Knife") as CharacterBody2D,
		get_node("Heavy") as CharacterBody2D
	]

	# Menyimpan posisi awal setiap template NPC.
	var template_positions: Array[Vector2] = []

	# Menonaktifkan template sebelum proses spawn.
	for template in npc_templates:
		template_positions.append(template.global_position)
		template.visible = false
		template.set_physics_process(false)

	# Membersihkan data NPC sebelum permainan dimulai.
	npcs.clear()

	# Menginisialisasi CSP Solver dan Agent Controller.
	csp_solver = CSPRoleAssignment.new()
	agent_controller = AGENT_CONTROLLER.new()

	# Menjalankan pengujian CSP.
	var tester := CSPRoleAssignment.new()
	tester.run_csp_tests()

	# Membuat NPC berdasarkan konfigurasi yang tersedia.
	spawn_configured_npcs(template_positions)

	# Menyembunyikan BattlePlayer selama eksplorasi.
	var battle_player = player.get_node_or_null("BattlePlayer")
	if battle_player:
		battle_player.visible = false

	# Mengosongkan pesan permainan.
	if game_message:
		game_message.text = ""

	# Menampilkan informasi awal permainan.
	print("GAME READY")
	print("NPC count: ", npcs.size())
	
	# MEMBUAT INSTANCE GROQ LLM
	groq_llm = GROQ_LLM.new()
	add_child(groq_llm)
	
	print("=== GROQ LLM INITIALIZED ===")
	print("Groq Node: ", is_instance_valid(groq_llm))
	print("API Key Available: ", not groq_llm.api_key.is_empty())
	
	# Menghubungkan hasil keputusan Groq ke Coordinator.
	groq_llm.decision_received.connect(_on_llm_decision_received)
	# Menghubungkan error Groq.
	groq_llm.request_failed.connect(_on_llm_request_failed)
	
	# Memulai satu permintaan strategi setelah seluruh inisialisasi selesai.
	# call_deferred memastikan proses _ready() selesai terlebih dahulu.
	call_deferred("request_agent_strategy")



# Menerima keputusan yang berhasil dikirim oleh Groq.
func _on_llm_decision_received(decision: Dictionary) -> void:
	# Menampilkan keputusan dari Groq.
	print("=== GROQ DECISION RECEIVED ===")
	print(decision)

	# Memastikan Coordinator masih tersedia.
	if not is_instance_valid(coordinator_agent):
		push_warning("Coordinator Agent tidak tersedia.")
		return

	# Meneruskan keputusan Groq ke Coordinator.
	coordinator_agent.receive_decision(decision)
	
# Menangani kegagalan request Groq.
func _on_llm_request_failed(error_message: String) -> void:
	# Menampilkan pesan error dari Groq.
	print("GROQ ERROR: ", error_message)

	# Menghentikan status menunggu Coordinator jika request gagal.
	if is_instance_valid(coordinator_agent):
		coordinator_agent.receive_decision({})

# Mengambil komposisi NPC dari konfigurasi yang tersedia.
func get_configuration_composition() -> Array:
	# Mengambil root scene tree.
	var root = get_tree().root

	# Memprioritaskan konfigurasi hasil optimasi.
	if root.has_meta("optimization_result"):
		var result = root.get_meta("optimization_result")
		if result != null and result.best_configuration != null:
			return result.best_configuration.composition.duplicate()

	# Menggunakan konfigurasi awal jika hasil optimasi tidak tersedia.
	if root.has_meta("initial_configuration"):
		var config = root.get_meta("initial_configuration")
		if config != null:
			return config.composition.duplicate()

	# Menggunakan konfigurasi battle jika tersedia.
	if root.has_meta("battle_configuration"):
		var config = root.get_meta("battle_configuration")
		if config != null:
			return config.composition.duplicate()

	# Mengembalikan array kosong jika konfigurasi tidak ditemukan.
	return []


# Menentukan role NPC menggunakan CSP.
func solve_csp_roles(composition: Array) -> void:
	# Membersihkan hasil pembagian role sebelumnya.
	npc_roles.clear()
	csp_result.clear()

	# Membuat solver jika belum tersedia.
	if csp_solver == null:
		csp_solver = CSPRoleAssignment.new()

	# Membuat konfigurasi NPC untuk proses CSP.
	var configuration = LocalSearch.NPCConfiguration.new(
		composition,
		"Knife",
		"Street Clothes"
	)

	# Menjalankan proses penyelesaian CSP.
	csp_result = csp_solver.solve(configuration)

	# Memeriksa apakah proses CSP berhasil.
	if not csp_result.get("success", false):
		push_warning(
			"CSP gagal menentukan role NPC: " +
			str(csp_result.get("message", "Unknown error"))
		)
		return

	# Menyimpan hasil pembagian role NPC.
	npc_roles = csp_result.get("assignments", {}).duplicate()

	# Menampilkan hasil pembagian role.
	print("=== CSP ROLE ASSIGNMENT ===")
	print("Assignments: ", npc_roles)


# Membuat NPC berdasarkan komposisi konfigurasi.
func spawn_configured_npcs(template_positions: Array[Vector2]) -> void:
	# Mengambil komposisi NPC dari konfigurasi.
	var composition: Array = get_configuration_composition()

	# Memastikan konfigurasi NPC tersedia.
	if composition.size() < 3:
		push_warning(
			"Konfigurasi NPC tidak ditemukan. " +
			"Pastikan game dibuka melalui alur hasil optimasi."
		)
		return

	# Menjalankan CSP sebelum NPC dibuat.
	solve_csp_roles(composition)

	# Membersihkan data spawn sebelumnya.
	used_spawn_cells.clear()
	npcs.clear()

	# Menyiapkan daftar ID role NPC.
	var spawned_role_ids: Array[String] = []
	var csp_role_index := 1

	# Membuat NPC berdasarkan komposisi setiap tipe.
	for type_index in range(3):
		var template: CharacterBody2D = npc_templates[type_index]
		var amount := int(composition[type_index])

		# Membuat NPC sesuai jumlah pada konfigurasi.
		for i in range(amount):
			# Membuat ID NPC berdasarkan urutan CSP.
			var csp_id := "NPC-%02d" % csp_role_index
			csp_role_index += 1

			# Mengambil posisi awal template NPC.
			var origin_cell: Vector2i = grid.world_to_cell(
				template_positions[type_index]
			)

			# Mencari lokasi spawn yang aman.
			var spawn_cell := find_spawn_cell(origin_cell)

			# Melewati NPC jika lokasi spawn tidak ditemukan.
			if spawn_cell == Vector2i(-999, -999):
				push_warning(
					"Tidak ada sel spawn yang ditemukan untuk " +
					template.name
				)
				continue

			var enemy: CharacterBody2D

			# Menggunakan template untuk NPC pertama.
			if i == 0:
				enemy = template
			else:
				# Menggandakan template untuk NPC berikutnya.
				enemy = template.duplicate() as CharacterBody2D

				# Memeriksa apakah proses duplikasi berhasil.
				if enemy == null:
					push_error("Gagal menduplikasi " + template.name)
					continue

				# Memberikan nama berbeda pada NPC hasil duplikasi.
				enemy.name = "%s_%d" % [template.name, i + 1]

			# Mengatur posisi NPC pada lokasi spawn.
			enemy.position = grid.to_local(
				grid.cell_to_world(spawn_cell)
			)

			# Memasukkan NPC hasil duplikasi ke scene.
			if i > 0:
				add_child(enemy)

			# Mengaktifkan NPC yang berhasil dibuat.
			enemy.visible = true
			enemy.set_physics_process(true)

			# Memasukkan NPC ke grup battle enemy.
			if not enemy.is_in_group("battle_enemies"):
				enemy.add_to_group("battle_enemies")

			# Menyimpan data NPC yang berhasil dibuat.
			npcs.append(enemy)
			spawned_role_ids.append(csp_id)
			used_spawn_cells.append(spawn_cell)

	# Menghubungkan role CSP ke setiap NPC.
	for i in range(npcs.size()):
		var enemy: CharacterBody2D = npcs[i]
		var role_id: String = spawned_role_ids[i]
		var role: String = str(npc_roles.get(role_id, "UNASSIGNED"))

		# Menyimpan ID dan role CSP pada metadata NPC.
		enemy.set_meta("planning_id", role_id)
		enemy.set_meta("planning_role", role)

	# Membagikan role Multi-Agent setelah seluruh NPC berhasil di-spawn.
	assign_agent_roles()

	# Menampilkan label berdasarkan role Multi-Agent.
	for enemy in npcs:
		if not is_instance_valid(enemy):
			continue

		var agent_role: String = str(
			enemy.get_meta("agent_role", "UNASSIGNED")
		)

		add_role_label(enemy, agent_role)


	# Menyembunyikan template yang tidak digunakan.
	for template in npc_templates:
		if not npcs.has(template):
			template.visible = false
			template.set_physics_process(false)

	# Menggunakan NPC pertama sebagai referensi utama.
	if not npcs.is_empty():
		npc = npcs[0]

	# Menampilkan informasi NPC yang berhasil dibuat.
	print("=== NPC SPAWNED ===")
	print("Composition: ", composition)
	print("Total NPC: ", npcs.size())
	print("Spawn cells: ", used_spawn_cells)
	print("NPC roles: ", npc_roles)



# Menampilkan label Multi-Agent pada NPC.
func add_role_label(enemy: CharacterBody2D, role: String) -> void:
	# Memastikan NPC tersedia.
	if enemy == null:
		return

	# Mengambil label role milik NPC.
	var role_label = enemy.get_node_or_null("RoleLabel") as Label

	# Menghentikan proses jika label tidak ditemukan.
	if role_label == null:
		push_warning("RoleLabel tidak ditemukan pada " + enemy.name)
		return

	# Mengatur teks label sesuai role Multi-Agent.
	role_label.text = role

	# Menambahkan garis tepi pada teks.
	role_label.add_theme_color_override("font_outline_color", Color.BLACK)
	role_label.add_theme_constant_override("outline_size", 3)

	# Mengatur warna berdasarkan role Agent.
	match role:
		"COORDINATOR":
			role_label.add_theme_color_override(
				"font_color", Color("#ffcc66")
			)
		"ATTACKER":
			role_label.add_theme_color_override(
				"font_color", Color("#ff8585")
			)
		"TRACKER":
			role_label.add_theme_color_override(
				"font_color", Color("#85c9ff")
			)
		_:
			role_label.add_theme_color_override(
				"font_color", Color.WHITE
			)

	# Mengatur tampilan label agar tidak menghalangi interaksi.
	role_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	role_label.z_index = 10
	role_label.visible = true

# Mencari sel spawn yang dapat digunakan NPC.
func find_spawn_cell(origin: Vector2i) -> Vector2i:
	# Mengambil posisi Player dalam koordinat grid.
	var player_cell: Vector2i = grid.world_to_cell(
		player.global_position
	)

	# Mencari lokasi spawn dari radius terdekat.
	for radius in range(SPAWN_SEARCH_RADIUS + 1):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				# Memeriksa sel yang berada di batas radius.
				if maxi(absi(x), absi(y)) != radius:
					continue

				# Menghitung posisi sel yang akan digunakan.
				var candidate: Vector2i = origin + Vector2i(x, y)

				# Melewati sel di luar grid.
				if not grid.is_inside_grid(candidate):
					continue

				# Melewati sel yang sudah digunakan.
				if used_spawn_cells.has(candidate):
					continue

				# Mencegah NPC spawn tepat di posisi Player.
				if candidate == player_cell:
					continue

				# Melewati sel yang tidak bisa dilewati.
				if not grid.is_walkable(candidate):
					continue

				# Mengambil posisi dunia dari sel kandidat.
				var candidate_position: Vector2 = grid.cell_to_world(candidate)
				var too_close := false

				# Memeriksa jarak dengan NPC lain.
				for existing_cell in used_spawn_cells:
					var existing_position: Vector2 = grid.cell_to_world(existing_cell)

					# Menolak lokasi yang terlalu dekat.
					if candidate_position.distance_to(existing_position) < MIN_SPAWN_DISTANCE:
						too_close = true
						break

				# Mencari sel lain jika lokasi terlalu dekat.
				if too_close:
					continue

				# Mengembalikan sel yang memenuhi syarat.
				return candidate

	# Mengembalikan nilai penanda jika tidak ada sel.
	return Vector2i(-999, -999)


# Menjalankan proses utama permainan setiap frame.
func _process(delta: float) -> void:
	# Menghentikan pengecekan saat game selesai atau battle aktif.
	if game_over or battle_started:
		return

	# Memeriksa apakah Player mendekati NPC.
	check_battle_trigger()

	# Menghentikan proses jika battle dimulai.
	if game_over or battle_started:
		return

	# Memeriksa apakah Player tertangkap NPC.
	check_lose()

	# Menghentikan proses jika game selesai.
	if game_over:
		return

	# Memeriksa apakah Player mencapai Safe House.
	check_win()

	# Memperbarui Coordinator Agent jika tersedia.
	if is_instance_valid(coordinator_agent):
		coordinator_agent.update(delta)


# Memeriksa apakah Player berhasil mencapai Safe House.
func check_win() -> void:
	# Mengambil posisi Safe House.
	var safe_house_position: Vector2 = grid.cell_to_world(SAFE_HOUSE_CELL)

	# Memeriksa jarak Player dengan Safe House.
	if player.global_position.distance_to(
		safe_house_position
	) <= SAFE_HOUSE_DISTANCE:
		end_game("YOU ESCAPED!")


# Memeriksa apakah Player tertangkap NPC.
func check_lose() -> void:
	# Memeriksa jarak Player dengan setiap NPC.
	for enemy in npcs:
		# Melewati NPC yang sudah tidak aktif.
		if not is_instance_valid(enemy):
			continue

		# Memeriksa apakah NPC berhasil menangkap Player.
		if player.global_position.distance_to(
			enemy.global_position
		) <= CATCH_DISTANCE:
			end_game("YOU GOT CAUGHT!")
			return


# Mengakhiri permainan.
func end_game(message: String) -> void:
	# Menandai bahwa permainan sudah selesai.
	game_over = true

	# Menampilkan pesan hasil permainan.
	if game_message:
		game_message.text = message

	# Menghentikan pergerakan Player.
	if player:
		player.set_physics_process(false)

	# Menghentikan pergerakan seluruh NPC.
	for enemy in npcs:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)


# Memeriksa jarak NPC terhadap Player untuk memulai battle.
func check_battle_trigger() -> void:
	# Memeriksa jarak Player dengan setiap NPC.
	for enemy in npcs:
		# Melewati NPC yang sudah tidak aktif.
		if not is_instance_valid(enemy):
			continue

		# Memeriksa apakah Player sudah dekat dengan NPC.
		if player.global_position.distance_to(
			enemy.global_position
		) <= BATTLE_TRIGGER_DISTANCE:

			# Menandai bahwa battle sudah dimulai.
			battle_started = true

			# Menyimpan posisi awal Player dan NPC.
			player_original_position = player.global_position
			npc_original_position = enemy.global_position
			npc = enemy

			# Mengatur posisi karakter untuk battle.
			set_battle_positions()

			# Menghentikan pergerakan Player.
			player.set_physics_process(false)

			# Menghentikan pergerakan seluruh NPC.
			for enemy_to_stop in npcs:
				enemy_to_stop.set_physics_process(false)

			# Memulai sistem battle.
			battle_system.start_battle(npcs.size())

			# Menampilkan UI battle.
			battle_ui.show_battle()

			# Menampilkan informasi battle.
			print("=== BATTLE TRIGGERED ===")
			print("NPC in battle: ", npcs.size())
			return


# Mengatur posisi Player dan NPC ketika battle dimulai.
func set_battle_positions() -> void:
	# Memastikan daftar NPC tidak kosong.
	if npcs.is_empty():
		return

	# Menghitung arah antara Player dan NPC.
	var direction: Vector2 = (
		npc.global_position - player.global_position
	)

	# Menggunakan arah default jika posisi keduanya sama.
	if direction.length_squared() < 0.001:
		direction = Vector2.RIGHT
	else:
		# Menormalisasi arah pergerakan.
		direction = direction.normalized()

	# Menghitung arah tegak lurus untuk formasi NPC.
	var perpendicular := Vector2(
		-direction.y,
		direction.x
	)

	# Menghitung titik tengah antara Player dan NPC.
	var center: Vector2 = (
		player.global_position + npc.global_position
	) / 2.0

	# Memindahkan Player ke posisi battle.
	player.global_position = center - direction * 55.0

	# Mengatur posisi setiap NPC dalam formasi.
	var enemy_index := 0

	# Memproses seluruh NPC untuk membentuk formasi.
	for enemy in npcs:
		# Melewati NPC yang sudah tidak aktif.
		if not is_instance_valid(enemy):
			continue

		# Menghitung baris dan kolom formasi NPC.
		var row := enemy_index / 3
		var column := enemy_index % 3

		# Mengatur jarak NPC ke arah samping.
		var side_offset: float = (
			(float(column) - 1.0) * BATTLE_ENEMY_SPACING
		)

		# Mengatur jarak NPC ke arah depan.
		var forward_offset: float = (
			float(row) * BATTLE_ENEMY_SPACING
		)

		# Memindahkan NPC ke posisi formasi battle.
		enemy.global_position = (
			center
			+ direction * (45.0 + forward_offset)
			+ perpendicular * side_offset
		)

		# Melanjutkan ke NPC berikutnya.
		enemy_index += 1


# Membagikan role Agent kepada NPC yang sudah di-spawn.
func assign_agent_roles() -> void:
	# Memastikan Agent Controller sudah diinisialisasi.
	if agent_controller == null:
		push_warning("Agent Controller belum diinisialisasi.")
		return

	# Membagikan role kepada seluruh NPC.
	agent_assignment = agent_controller.assign_roles(npcs)

	# Memeriksa apakah pembagian role berhasil.
	if not agent_assignment.get("success", false):
		push_warning(
			"Agent assignment gagal: " +
			str(agent_assignment.get("message", "Unknown error"))
		)
		return

	# Menampilkan hasil pembagian role Agent.
	print("=== AGENT ROLE ASSIGNMENT ===")
	print("Coordinator: ", agent_assignment["coordinator"].name)

	# Menampilkan daftar Attacker.
	for enemy in agent_assignment["attackers"]:
		print("Attacker: ", enemy.name)

	# Menampilkan daftar Tracker.
	for enemy in agent_assignment["trackers"]:
		print("Tracker: ", enemy.name)

		# Membuat Coordinator Agent.
	coordinator_agent = COORDINATOR_AGENT.new()

	# Menginisialisasi Coordinator dengan hasil pembagian role dan Player.
	# Referensi Player dibutuhkan oleh TrackerAgent untuk mengikuti Player.
	var setup_success = coordinator_agent.setup(agent_assignment, player)

	# Menghentikan proses jika inisialisasi gagal.
	if not setup_success:
		push_warning("Coordinator Agent gagal diinisialisasi.")
		coordinator_agent = null
		return

	# Menghubungkan signal permintaan strategi.
	coordinator_agent.strategy_requested.connect(_on_strategy_requested)

	# Menghubungkan signal instruksi Tracker.
	coordinator_agent.tracker_instruction_distributed.connect(_on_tracker_instruction_distributed)

	# Menghubungkan signal distribusi keputusan Agent.
	coordinator_agent.decision_distributed.connect(_on_agent_decision_distributed)

	# Menghubungkan laporan agent yang diterima Coordinator.
	coordinator_agent.agent_report_received.connect(_on_agent_report_received)

	# Menjalankan pengujian komunikasi Coordinator dan Attacker.
	#_test_coordinator_attacker()


# Menguji distribusi keputusan Coordinator.
func _test_coordinator_attacker() -> void:
	# Memastikan Coordinator sudah tersedia.
	if coordinator_agent == null:
		push_warning("Coordinator belum diinisialisasi.")
		return

	# Menampilkan informasi pengujian.
	print("")
	print("================================")
	print(" TEST COORDINATOR - ATTACKER")
	print("================================")

	# Membuat instruksi pengujian untuk Attacker.
	var test_decision: Dictionary = {
		"attacker_instruction": {
			"action": "HOLD"
		}
	}

	# Mengirim keputusan pengujian ke Coordinator.
	coordinator_agent.receive_decision(test_decision)


# Menampilkan laporan yang diterima Coordinator.
func _on_agent_report_received(agent_id: String, report: Dictionary) -> void:
	# Menampilkan ID Agent pengirim laporan.
	print("Laporan diterima dari: ", agent_id)

	# Menampilkan isi laporan Agent.
	print("Report: ", report)

# Menerima permintaan strategi dari Coordinator Agent.
func _on_strategy_requested(game_state: Dictionary) -> void:
	# Menampilkan kondisi permainan yang akan dikirim ke Groq.
	print("=== STRATEGY REQUESTED ===")
	print("Game State: ", game_state)

	# Memastikan GroqLLM tersedia.
	if not is_instance_valid(groq_llm):
		push_warning("Groq LLM belum tersedia.")

		# Mengembalikan status Coordinator jika Groq tidak tersedia.
		if is_instance_valid(coordinator_agent):
			coordinator_agent.receive_decision({})
		return

	# Mengirim kondisi permainan ke Groq LLM.
	groq_llm.request_strategy(game_state)


# Menerima instruksi yang dibagikan kepada Tracker Agent.
func _on_tracker_instruction_distributed(instruction: Dictionary) -> void:
	# Menampilkan informasi instruksi Tracker.
	print("=== TRACKER INSTRUCTION ===")
	print("Instruction: ", instruction)


# Menerima keputusan yang dibagikan Coordinator Agent.
func _on_agent_decision_distributed(decision: Dictionary) -> void:
	# Menampilkan informasi keputusan Agent.
	print("=== AGENT DECISION ===")
	print(decision)


# Meminta Coordinator Agent menentukan strategi.
func request_agent_strategy() -> void:
	# Memastikan Coordinator Agent tersedia.
	if not is_instance_valid(coordinator_agent):
		push_warning("Coordinator Agent belum tersedia.")
		return

	# Mengirim kondisi Player untuk menentukan strategi.
	coordinator_agent.request_strategy(player)


# Mengirim keputusan dari LLM kepada Coordinator Agent.
func receive_agent_decision(decision: Dictionary) -> void:
	# Memastikan Coordinator Agent tersedia.
	if not is_instance_valid(coordinator_agent):
		push_warning("Coordinator Agent belum tersedia.")
		return

	# Mengirim keputusan LLM kepada Coordinator Agent.
	coordinator_agent.receive_decision(decision)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode == KEY_SPACE:
			print("SPACE DETECTED")
			print("Battle Started: ", battle_started)
			print("Game Over: ", game_over)
			print("Battle Running: ", battle_system.battle_running)
			
			if battle_started and not game_over:
				battle_ui.show_confirm_panel()
				get_viewport().set_input_as_handled()

# Menangani permintaan kembali ke Main Menu.
func _on_return_to_menu_requested() -> void:
	# Mengganti scene permainan ke Main Menu.
	get_tree().change_scene_to_file("res://main_menu.tscn")
