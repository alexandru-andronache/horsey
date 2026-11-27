extends Node2D
## Grid board. Levels are loaded with load_level() from rows of characters.

enum Cell { GRASS, WATER, HORSE, WALL }

const MAX_CELL_SIZE := 200
const MARGIN := 20
const TOP_BAR := 50
const COLORS := {
	Cell.GRASS: Color("186b3b"),
	Cell.WATER: Color("2f7fc1"),
	Cell.HORSE: Color("186b3b"),
	Cell.WALL: Color("186b3b"),
}
const FILL_COLOR := Color(1, 0.92, 0.45, 0.55)
const FILL_STEP := 0.06 # seconds per BFS ring
const WALL_COLOR := Color("a9743f")
const WALL_EDGE := Color("5a3a1c")
const GRID_LINE := Color(0, 0, 0, 0.15)
const HOVER := Color(1, 1, 1, 0.25)

# Level legend: '.' grass, '~' water, 'H' horse
const FIRST_LEVEL := "res://levels/2025-12-30.json"

var cells: Array = [] # cells[y][x] -> Cell
var cols := 0
var rows := 0
var origin := Vector2.ZERO
var CELL_SIZE := 80
var hover_cell := Vector2i(-1, -1)
var level_name := ""
var budget := 0
var walls_used := 0
var fill_dist := {} # Vector2i -> BFS distance from horse, set only when enclosed
var fill_time := 0.0
var fill_max := 0
var enclosed := false


func _ready() -> void:
	load_level_file(FIRST_LEVEL)


func load_level_file(path: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	level_name = data["name"]
	budget = data["budget"]
	load_level(data["map"].split("\n"))


func load_level(layout: Array) -> void:
	rows = layout.size()
	cols = 0
	cells = []
	walls_used = 0
	for line: String in layout:
		cols = maxi(cols, line.length())
	for line: String in layout:
		var row := []
		for x in cols:
			var ch := line[x] if x < line.length() else "~"
			match ch:
				".": row.append(Cell.GRASS)
				"H": row.append(Cell.HORSE)
				_: row.append(Cell.WATER)
		cells.append(row)
	_center()
	_update_enclosure()


func _center() -> void:
	var view := get_viewport_rect().size
	CELL_SIZE = clampi(int(minf((view.x - MARGIN * 2) / cols, (view.y - MARGIN * 2 - TOP_BAR) / rows)), 16, MAX_CELL_SIZE)
	origin = (view - Vector2(cols, rows) * CELL_SIZE) / 2.0 + Vector2(0, TOP_BAR / 2.0)


func _draw() -> void:
	for y in rows:
		for x in cols:
			var rect := Rect2(origin + Vector2(x, y) * CELL_SIZE, Vector2.ONE * CELL_SIZE)
			var cell: int = cells[y][x]
			draw_rect(rect, COLORS[cell])
			draw_rect(rect, GRID_LINE, false, 1.0)
			if enclosed and fill_dist.has(Vector2i(x, y)) and fill_dist[Vector2i(x, y)] * FILL_STEP <= fill_time:
				draw_rect(rect, FILL_COLOR)
			if cell == Cell.HORSE:
				draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, CELL_SIZE * 0.72),
					"🐴", HORIZONTAL_ALIGNMENT_CENTER, CELL_SIZE, int(CELL_SIZE * 0.6))
			elif cell == Cell.WALL:
				var inner := rect.grow(-CELL_SIZE * 0.12)
				draw_rect(inner, WALL_COLOR)
				draw_rect(inner, WALL_EDGE, false, 2.0)
	if _in_bounds(hover_cell) and cells[hover_cell.y][hover_cell.x] != Cell.WATER:
		draw_rect(Rect2(origin + Vector2(hover_cell) * CELL_SIZE, Vector2.ONE * CELL_SIZE), HOVER)
	var label := "%s   Walls: %d / %d" % [level_name, walls_used, budget]
	if enclosed and fill_time >= fill_max * FILL_STEP:
		label += "   Enclosed: %d" % fill_dist.size()
	draw_string(ThemeDB.fallback_font, Vector2(origin.x, origin.y - 8), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 28)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var c := _cell_at(event.position)
		if c != hover_cell:
			hover_cell = c
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		toggle_wall(_cell_at(event.position))


func toggle_wall(c: Vector2i) -> void:
	if not _in_bounds(c):
		return
	match cells[c.y][c.x]:
		Cell.GRASS:
			if walls_used >= budget:
				return
			cells[c.y][c.x] = Cell.WALL
			walls_used += 1
		Cell.WALL:
			cells[c.y][c.x] = Cell.GRASS
			walls_used -= 1
		_:
			return
	_update_enclosure()


func _process(delta: float) -> void:
	if enclosed and fill_time < fill_max * FILL_STEP + FILL_STEP:
		fill_time += delta
		queue_redraw()


## Flood-fills from the horse; the horse is safe only if it can't reach the map edge.
func _update_enclosure() -> void:
	fill_dist = {}
	fill_time = 0.0
	fill_max = 0
	enclosed = false
	var start := Vector2i(-1, -1)
	for y in rows:
		for x in cols:
			if cells[y][x] == Cell.HORSE:
				start = Vector2i(x, y)
	if start.x >= 0:
		var queue: Array[Vector2i] = [start]
		var dist := {start: 0}
		var escaped := false
		while not queue.is_empty():
			var c: Vector2i = queue.pop_front()
			if c.x == 0 or c.y == 0 or c.x == cols - 1 or c.y == rows - 1:
				escaped = true
				break
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				var t: int = cells[n.y][n.x]
				if not dist.has(n) and (t == Cell.GRASS or t == Cell.HORSE):
					dist[n] = dist[c] + 1
					fill_max = maxi(fill_max, dist[n])
					queue.append(n)
		if not escaped:
			fill_dist = dist
			enclosed = true
	queue_redraw()


func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(((pos - origin) / CELL_SIZE).floor())


func _in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows
