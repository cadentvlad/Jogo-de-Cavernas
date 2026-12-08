class_name Cave3DGenerator

const DIRS := [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]

const HDIRS := [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]
const MAX_DROP := 3

static func generate(size: Vector3i, rng: RandomNumberGenerator, fill_chance := 0.45, steps := 4) -> Array:
	var grid := []
	for x in size.x:
		grid.append([])
		for y in size.y:
			grid[x].append([])
			for z in size.z:
				var border := x == 0 or y == 0 or z == 0 \
					or x == size.x - 1 or y == size.y - 1 or z == size.z - 1
				grid[x][y].append(1 if border or rng.randf() < fill_chance else 0)

	for i in steps:
		var next := grid.duplicate(true)
		for x in range(1, size.x - 1):
			for y in range(1, size.y - 1):
				for z in range(1, size.z - 1):
					next[x][y][z] = 1 if _count_walls(grid, x, y, z) >= 14 else 0
		grid = next
	return grid

static func _count_walls(grid: Array, cx: int, cy: int, cz: int) -> int:
	var count := 0
	for x in range(cx - 1, cx + 2):
		for y in range(cy - 1, cy + 2):
			for z in range(cz - 1, cz + 2):
				if (x != cx or y != cy or z != cz) and grid[x][y][z] == 1:
					count += 1
	return count

# Percorre as células vazias a partir de "start". A lista sai ordenada por
# distância, então a última célula é a mais distante.
static func bfs(grid: Array, start: Vector3i, size: Vector3i) -> Array[Vector3i]:
	var region: Array[Vector3i] = [start]
	var visited := {start: true}
	var i := 0
	while i < region.size():
		var c := region[i]
		i += 1
		for d in DIRS:
			var n: Vector3i = c + d
			if n.x < 0 or n.y < 0 or n.z < 0 or n.x >= size.x or n.y >= size.y or n.z >= size.z:
				continue
			if grid[n.x][n.y][n.z] == 1 or visited.has(n):
				continue
			visited[n] = true
			region.append(n)
	return region

# Mantém só a maior região aberta e preenche o resto com rocha.
static func keep_largest_region(grid: Array, size: Vector3i) -> Array[Vector3i]:
	var seen := {}
	var best: Array[Vector3i] = []
	for x in size.x:
		for y in size.y:
			for z in size.z:
				var start := Vector3i(x, y, z)
				if grid[x][y][z] == 1 or seen.has(start):
					continue
				var region := bfs(grid, start, size)
				for c in region:
					seen[c] = true
				if region.size() > best.size():
					best = region

	var keep := {}
	for c in best:
		keep[c] = true
	for x in size.x:
		for y in size.y:
			for z in size.z:
				if grid[x][y][z] == 0 and not keep.has(Vector3i(x, y, z)):
					grid[x][y][z] = 1
	return best

# Escolhe uma célula com chão embaixo e espaço livre em cima.
static func find_spawn(grid: Array, region: Array[Vector3i], rng: RandomNumberGenerator) -> Vector3i:
	for attempt in 200:
		var c := region[rng.randi_range(0, region.size() - 1)]
		if grid[c.x][c.y - 1][c.z] == 1 and grid[c.x][c.y + 1][c.z] == 0:
			return c
	return region[0]

static func _is_air(grid: Array, c: Vector3i, size: Vector3i) -> bool:
	if c.x < 0 or c.y < 0 or c.z < 0 or c.x >= size.x or c.y >= size.y or c.z >= size.z:
		return false
	return grid[c.x][c.y][c.z] == 0

# Célula onde o jogador cabe em pé: ar, ar em cima e chão embaixo.
static func is_standable(grid: Array, c: Vector3i, size: Vector3i) -> bool:
	if not _is_air(grid, c, size) or not _is_air(grid, c + Vector3i.UP, size):
		return false
	var below := c + Vector3i.DOWN
	return below.y >= 0 and grid[below.x][below.y][below.z] == 1

# Para onde o jogador consegue ir a partir de "c": andar, subir 1 bloco ou cair.
static func walk_neighbors(grid: Array, c: Vector3i, size: Vector3i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	for d in HDIRS:
		var h: Vector3i = c + d
		if _is_air(grid, h, size) and _is_air(grid, h + Vector3i.UP, size):
			# Caminho livre: anda (se tem chão) ou cai até MAX_DROP blocos.
			var l := h
			for _i in MAX_DROP + 1:
				if is_standable(grid, l, size):
					result.append(l)
					break
				l += Vector3i.DOWN
				if not _is_air(grid, l, size):
					break
		elif not _is_air(grid, h, size):
			# Bloco na frente: sobe 1 se houver espaço para pular e para ficar em pé.
			var u := h + Vector3i.UP
			if _is_air(grid, u, size) and _is_air(grid, u + Vector3i.UP, size) \
					and _is_air(grid, c + Vector3i.UP * 2, size):
				result.append(u)
	return result

# Igual ao bfs, mas só passa por onde o jogador realmente consegue chegar.
static func walk_bfs(grid: Array, start: Vector3i, size: Vector3i) -> Array[Vector3i]:
	var order: Array[Vector3i] = [start]
	var visited := {start: true}
	var i := 0
	while i < order.size():
		var c := order[i]
		i += 1
		for n in walk_neighbors(grid, c, size):
			if not visited.has(n):
				visited[n] = true
				order.append(n)
	return order

# Distância andando (em passos) de "start" até cada posição alcançável.
# A ordem do dicionário é a ordem do BFS: a última posição é a mais distante.
static func walk_distances(grid: Array, start: Vector3i, size: Vector3i) -> Dictionary:
	var dist := {start: 0}
	var queue: Array[Vector3i] = [start]
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		for n in walk_neighbors(grid, c, size):
			if not dist.has(n):
				dist[n] = dist[c] + 1
				queue.append(n)
	return dist
	
# Testa "tries" spawns. Em cada um, a saída é a posição mais distante que
# ainda fica a até "max_dist" passos. Fica com a rota de saída mais longa.
static func find_route(grid: Array, region: Array[Vector3i], rng: RandomNumberGenerator, size: Vector3i, tries := 40, min_dist := 8, max_dist := 9999) -> Dictionary:
	var best := {}
	var best_dist := -1
	for _i in tries:
		var s := find_spawn(grid, region, rng)
		if not is_standable(grid, s, size):
			continue
		var dist := walk_distances(grid, s, size)

		var exit_cell: Vector3i = s
		var exit_dist := 0
		for cell in dist:
			if dist[cell] > max_dist:
				break
			exit_cell = cell
			exit_dist = dist[cell]

		if exit_dist >= min_dist and exit_dist > best_dist:
			best_dist = exit_dist
			best = {"spawn": s, "exit": exit_cell, "count": dist.size(), "dist": exit_dist}
	return best
