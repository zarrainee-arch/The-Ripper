
extends CharacterBody2D

const UCS = preload("res://scripts/ucs.gd")
const ASTAR = preload("res://scripts/astar.gd")
const HEURISTIC = preload("res://scripts/heuristic.gd")

const SPEED = 110.0
const REPLAN_INTERVAL = 0.25

enum PathfindingMode {
	UCS,
	ASTAR_MANHATTAN,
	ASTAR_EUCLIDEAN
}

@export var pathfinding_mode: PathfindingMode = PathfindingMode.UCS

# Objek pathfinding
var grid
var player

var ucs
var astar
var heuristic

# Target dan instruksi agent
var current_target: Node2D
var target_position: Vector2 = Vector2.ZERO
var has_target_position: bool = false
var agent_instruction: Dictionary = {}
var is_holding: bool = false

# Path yang sedang digunakan
var current_path: Array[Vector2i] = []
var expanded_nodes: Array[Vector2i] = []
var path_index: int = 0

# Pengaturan replanning
var replan_timer: float = 0.0
var last_target_cell: Vector2i = Vector2i(-999, -999)

# Status NPC
var path_status: String = "INITIALIZING"

# Statistik kumulatif
# Tidak di-reset setiap kali replanning dilakukan.
var total_expanded_nodes: int = 0
var total_path_nodes: int = 0
var total_path_cost: float = 0.0
var total_replans: int = 0

# Statistik pencarian terakhir
var last_search_cost: float = INF
var last_search_expanded: int = 0
var last_search_path_nodes: int = 0
var last_start_cell: Vector2i = Vector2i(-1, -1)
var last_goal_cell: Vector2i = Vector2i(-1, -1)


# Memilih algoritma pathfinding dari menu
func apply_selected_pathfinding() -> void:
	match Global.selected_pathfinding:
		"ucs":
			pathfinding_mode = PathfindingMode.UCS

		"astar_manhattan":
			pathfinding_mode = PathfindingMode.ASTAR_MANHATTAN

		"astar_euclidean":
			pathfinding_mode = PathfindingMode.ASTAR_EUCLIDEAN

		_:
			print("Pilihan menu belum tersedia, menggunakan Inspector: ", get_mode_name())

	print("ALGORITHM SELECTED: ", get_mode_name())


# Inisialisasi NPC
func _ready():
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	apply_selected_pathfinding()

	grid = get_parent().get_node("Grid")
	player = get_parent().get_node("Player")

	# Semua NPC menggunakan Player yang sama sebagai target awal.
	current_target = player

	ucs = UCS.new(grid)
	astar = AStarSearch.new()
	heuristic = Heuristic.new()

	print("")
	print("================================")
	print("          NPC READY")
	print("================================")
	print("NPC position    : ", global_position)
	print("Player position : ", player.global_position)
	print("Algorithm       : ", get_mode_name())
	print("================================")

	# Mulai pengejaran
	update_path()


# Mengatur pergerakan NPC
func _physics_process(delta):
	if grid == null or player == null:
		velocity = Vector2.ZERO
		return

	if is_holding:
		velocity = Vector2.ZERO
		return

	replan_timer -= delta

	var target_cell = grid.world_to_cell(
		get_current_target_position()
	)

	# Mencari ulang jalur ketika target berpindah cell
	if target_cell != last_target_cell:
		last_target_cell = target_cell
		replan_timer = REPLAN_INTERVAL
		update_path()

	# Mencari ulang jalur ketika path kosong
	elif (
		replan_timer <= 0.0
		and current_path.is_empty()
	):
		replan_timer = REPLAN_INTERVAL
		update_path()

	# Mengikuti path
	follow_path()


# Menerima instruksi dari Coordinator
func receive_instruction(instruction: Dictionary) -> void:
	if instruction.is_empty():
		return

	agent_instruction = instruction.duplicate(true)

	var target_type = str(instruction.get("target_type", "PLAYER"))

	match target_type:
		"PLAYER":
			current_target = player
			has_target_position = false
			is_holding = false

		"POSITION":
			var new_position = instruction.get("target_position", null)

			if new_position is Vector2:
				target_position = new_position
			elif new_position is Dictionary:
				target_position = Vector2(
					float(new_position.get("x", 0.0)),
					float(new_position.get("y", 0.0))
				)
			else:
				push_warning("Format target_position tidak valid.")
				return

			current_target = null
			has_target_position = true
			is_holding = false

		"HOLD":
			hold_position()
			return

		_:
			push_warning("Instruksi target tidak dikenal: " + target_type)
			return

	# Memaksa NPC mencari jalur berdasarkan target baru
	last_target_cell = Vector2i(-999, -999)
	replan_timer = 0.0
	current_path.clear()
	update_path()

	print("NPC menerima instruksi: ", target_type)


# Mendapatkan posisi target aktif
func get_current_target_position() -> Vector2:
	if has_target_position:
		return target_position

	if is_instance_valid(current_target):
		return current_target.global_position

	return player.global_position


# Mengatur target berupa objek
func set_target_node(target: Node2D) -> void:
	if not is_instance_valid(target):
		return

	current_target = target
	has_target_position = false
	is_holding = false

	last_target_cell = Vector2i(-999, -999)
	replan_timer = 0.0
	current_path.clear()
	update_path()


# Mengatur target berdasarkan koordinat
func set_target_position(position: Vector2) -> void:
	current_target = null
	target_position = position
	has_target_position = true
	is_holding = false

	last_target_cell = Vector2i(-999, -999)
	replan_timer = 0.0
	current_path.clear()
	update_path()


# Menghentikan sementara pergerakan NPC
func hold_position() -> void:
	is_holding = true
	current_path.clear()
	path_index = 0
	velocity = Vector2.ZERO
	path_status = "HOLDING"


# Melanjutkan pergerakan NPC
func resume_movement() -> void:
	is_holding = false
	last_target_cell = Vector2i(-999, -999)
	replan_timer = 0.0
	update_path()


# Menghitung jalur menuju target aktif
func update_path():
	if is_holding:
		return

	total_replans += 1
	replan_timer = REPLAN_INTERVAL

	var start = grid.world_to_cell(
		global_position
	)

	var goal = grid.world_to_cell(
		get_current_target_position()
	)

	print("")
	print("========== NEW PATH SEARCH ==========")
	print("Algorithm : ", get_mode_name())
	print("Start     : ", start)
	print("Goal      : ", goal)

	# Memeriksa posisi awal
	if not grid.is_inside_grid(start):
		path_status = "START OUTSIDE GRID"
		current_path.clear()
		velocity = Vector2.ZERO
		return

	# Memeriksa posisi target
	if not grid.is_inside_grid(goal):
		path_status = "GOAL OUTSIDE GRID"
		current_path.clear()
		velocity = Vector2.ZERO
		return

	# Mencari posisi awal yang dapat dilewati
	var search_start = start

	if not grid.is_walkable(search_start):
		search_start = find_nearest_walkable(start)

		if search_start == Vector2i(-999, -999):
			path_status = "NO WALKABLE START"
			current_path.clear()
			velocity = Vector2.ZERO
			return

	# Target harus berada pada cell yang dapat dilewati
	if not grid.is_walkable(goal):
		path_status = "TARGET ON OBSTACLE"
		current_path.clear()
		velocity = Vector2.ZERO
		# Statistik kumulatif tidak di-reset.
		return

	# Menjalankan algoritma pathfinding
	var result: Dictionary = {}

	match pathfinding_mode:
		PathfindingMode.UCS:
			print("RUNNING UCS...")
			result = ucs.find_path(
				search_start,
				goal
			)

		PathfindingMode.ASTAR_MANHATTAN:
			print("RUNNING A* MANHATTAN...")
			heuristic.heuristic_type = "Manhattan"
			result = astar.find_path(
				grid,
				search_start,
				goal,
				heuristic
			)

		PathfindingMode.ASTAR_EUCLIDEAN:
			print("RUNNING A* EUCLIDEAN...")
			heuristic.heuristic_type = "Euclidean"
			result = astar.find_path(
				grid,
				search_start,
				goal,
				heuristic
			)

	# Memeriksa hasil pencarian
	if result.is_empty():
		path_status = "NO RESULT"
		current_path.clear()
		velocity = Vector2.ZERO
		return

	var new_path = result.get(
		"path",
		[]
	)

	var new_cost = result.get(
		"path_cost",
		result.get("cost", INF)
	)

	var new_expanded_nodes = result.get(
		"expanded_nodes",
		[]
	)

	var new_expanded_count = result.get(
		"expanded_count",
		new_expanded_nodes.size()
	)

	# Menangani pencarian jalur yang gagal
	if new_path.is_empty():
		print("NO PATH FOUND")
		path_status = "NO PATH"
		current_path.clear()
		velocity = Vector2.ZERO
		# Statistik kumulatif tidak diubah.
		return

	# Menyimpan jalur hasil pencarian
	current_path.clear()

	for cell in new_path:
		current_path.append(cell)

	expanded_nodes.clear()

	for cell in new_expanded_nodes:
		expanded_nodes.append(cell)

	# Menyimpan statistik pencarian terakhir
	last_search_cost = float(new_cost)
	last_search_expanded = int(new_expanded_count)
	last_search_path_nodes = current_path.size()
	last_start_cell = search_start
	last_goal_cell = goal

	# Menambahkan expanded node ke statistik kumulatif
	total_expanded_nodes += new_expanded_count

	# Memperbarui status NPC
	path_status = "CHASING"

	# Mencari node path terdekat
	path_index = 0
	var closest_distance = INF

	for i in range(current_path.size()):
		var point = grid.cell_to_world(
			current_path[i]
		)

		var distance = global_position.distance_to(
			point
		)

		if distance < closest_distance:
			closest_distance = distance
			path_index = i

	# Tidak kembali ke node yang sudah dilewati
	if path_index < current_path.size() - 1:
		path_index += 1

	print("")
	print("========== PATH FOUND ==========")
	print("Search Cost      : ", last_search_cost)
	print("Search Expanded  : ", last_search_expanded)
	print("TOTAL Expanded   : ", total_expanded_nodes)
	print("Current Path     : ", current_path)
	print("================================")


# Menggerakkan NPC mengikuti jalur
func follow_path():
	if current_path.is_empty():
		velocity = Vector2.ZERO
		return

	if path_index >= current_path.size():
		velocity = Vector2.ZERO
		return

	var target_cell = current_path[path_index]

	var target_position = grid.to_global(
		grid.cell_to_world(target_cell)
	)

	# Memeriksa apakah NPC sudah mencapai node berikutnya
	if global_position.distance_to(
		target_position
	) < 6.0:

		# Node benar-benar sudah dilewati
		total_path_nodes += 1

		# Setiap perpindahan cell memiliki cost 1
		total_path_cost += 1.0

		path_index += 1

		# Menghentikan NPC ketika path selesai
		if path_index >= current_path.size():
			velocity = Vector2.ZERO

		return

	# Menggerakkan NPC menuju node berikutnya
	var direction = global_position.direction_to(
		target_position
	)

	velocity = direction * SPEED

	var collision = move_and_collide(
		velocity * get_physics_process_delta_time()
	)

	# Menangani collision
	if collision:
		var collider = collision.get_collider()

		print(
			"NPC COLLISION: ",
			collider.name
		)

		# Player tertangkap
		if collider.name == "Player":
			path_status = "CAUGHT PLAYER"
			velocity = Vector2.ZERO

			print("")
			print("================================")
			print("       PLAYER CAUGHT")
			print("================================")
			print("Algorithm          : ", get_mode_name())
			print("Total Path Cost    : ", total_path_cost)
			print("Total Path Nodes   : ", total_path_nodes)
			print("Total Expanded     : ", total_expanded_nodes)
			print("Total Replans      : ", total_replans)
			print("================================")

			return

		# Menangani tabrakan dengan obstacle
		if collider.name == "Obstacle":
			print(
				"NPC MENABRAK OBSTACLE → REPLAN"
			)

			path_status = "REPLANNING"
			current_path.clear()
			path_index = 0
			replan_timer = 0.0


# Mencari cell walkable terdekat
func find_nearest_walkable(
	start: Vector2i
) -> Vector2i:

	if grid.is_walkable(start):
		return start

	for radius in range(1, 5):
		for y in range(
			-radius,
			radius + 1
		):
			for x in range(
				-radius,
				radius + 1
			):
				var candidate = start + Vector2i(
					x,
					y
				)

				if not grid.is_inside_grid(
					candidate
				):
					continue

				if grid.is_walkable(
					candidate
				):
					return candidate

	return Vector2i(-999, -999)


# Mendapatkan nama algoritma yang digunakan
func get_mode_name() -> String:
	match pathfinding_mode:
		PathfindingMode.UCS:
			return "UCS"

		PathfindingMode.ASTAR_MANHATTAN:
			return "A* Manhattan"

		PathfindingMode.ASTAR_EUCLIDEAN:
			return "A* Euclidean"

	return "UNKNOWN"
