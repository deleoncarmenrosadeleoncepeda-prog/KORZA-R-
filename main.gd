extends Node3D
## KORZA R · prototipo Android (Godot 4, renderer Mobile).

const SEG_L := 40.0
const N_SEG := 22
const ROAD_HALF := 7.0
const SHOULDER := 1.5
const STATION_GAP := 900.0
const STATION_LAT := 10.0
const TRAFFIC_N := 14
const TREE_N := 150
const CLOUD_N := 30
const SAVE_PATH := "user://korza.json"
const STAGES := {1: 570, 3: 950, 5: 1500}
const RATIOS := [3.4, 2.2, 1.55, 1.15, 0.92]
const GEAR_MULT := [1.25, 1.1, 1.0, 0.9, 0.8]
const CAM_NAMES := ["Persecución", "Capó", "360°"]
const CAR_COLORS := [
	Color(0.04, 0.04, 0.05), Color(0.9, 0.9, 0.88), Color(0.55, 0.06, 0.07),
	Color(0.02, 0.25, 0.68), Color(0.88, 0.63, 0.0), Color(0.35, 0.37, 0.4),
]
const LEAF_COLORS := [
	Color(0.85, 0.35, 0.1), Color(0.75, 0.2, 0.08), Color(0.92, 0.62, 0.12),
	Color(0.6, 0.2, 0.1), Color(0.8, 0.5, 0.15),
]
const EVENTOS := [
	"Accidente 1 km adelante: carril derecho cerrado",
	"Obras en la vía: desvío a 800 m",
	"Lluvia intensa en el siguiente tramo",
	"Rumor sin confirmar: policía en la salida",
	"Congestión de 2 km adelante",
	"Derrumbe parcial (no confirmado)",
]

var cam: Camera3D
var sun: DirectionalLight3D
var car: Node3D
var car_wheels: Array = []
var car_front: Array = []
var car_tire_mats: Array = []
var road_nodes: Array = []
var road_base_i := -99999
var forest_trunks: MultiMesh
var forest_leaves: MultiMesh
var tree_d: Array = []
var clouds_root: Node3D
var mountains: MeshInstance3D
var traffic: Array = []
var stations: Array = []
var station_k: Array = []

var dist := 0.0
var lat := 0.0
var speed := 0.0
var gear := 1
var rpm := 900.0
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var fuel := 100.0
var eng_dmg := 0.0
var tire_wear := 0.0
var money := 300.0
var stage := 1
var cam_mode := 0
var orbit_yaw := 0.0
var orbit_pitch := 0.25
var orbit_idle := 0.0

var gas_in := 0.0
var brake_in := 0.0
var steer_in := 0.0
var touch_gas := false
var touch_brake := false
var touch_ids: Dictionary = {}
var steer_id := -1
var steer_center := Vector2.ZERO
var steer_val := 0.0
var orbit_id := -1

var event_timer := 30.0
var toast_t := 0.0
var prompt_text := ""
var save_t := 0.0

var root_ctrl: Control
var lbl_speed: Label
var lbl_gear: Label
var lbl_money: Label
var lbl_toast: Label
var lbl_prompt: Label
var lbl_bar: Array = []
var bar_bg: Array = []
var bar_fill: Array = []
var btn_gas: ColorRect
var btn_brake: ColorRect
var btn_cam: ColorRect
var btn_mod: ColorRect
var r_gas := Rect2()
var r_brake := Rect2()
var r_cam := Rect2()
var r_mod := Rect2()
var r_steer := Rect2()


func _ready() -> void:
	randomize()
	_load()
	_build_environment()
	_build_road()
	_build_mountains()
	_build_clouds()
	_build_forest()
	_build_car()
	_build_traffic()
	_build_stations()
	_build_hud()
	cam = Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.current = true
	get_viewport().size_changed.connect(_layout)
	_layout()
	_toast("KORZA R · gasolina y motor al 100 %")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save()


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.09, 0.2, 0.42)
	psm.sky_horizon_color = Color(0.95, 0.6, 0.4)
	psm.ground_horizon_color = Color(0.45, 0.35, 0.3)
	psm.ground_bottom_color = Color(0.1, 0.08, 0.07)
	var sky := Sky.new()
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.5, 0.55)
	env.fog_density = 0.0045
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.72, 0.45)
	sun.light_energy = 2.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.rotation_degrees = Vector3(-28, 35, 0)
	add_child(sun)


func curve(x: float) -> float:
	return 55.0 * sin(x * 0.0016) + 18.0 * sin(x * 0.0047)


func curve_slope(x: float) -> float:
	return 55.0 * 0.0016 * cos(x * 0.0016) + 18.0 * 0.0047 * cos(x * 0.0047)


func road_pos(x: float, l: float) -> Vector3:
	var c := curve_slope(x)
	var right := Vector3(1.0, 0.0, c).normalized()
	return Vector3(curve(x), 0.0, -x) + right * l


func road_basis(x: float) -> Basis:
	var t := Vector3(curve_slope(x), 0.0, -1.0)
	return Basis.looking_at(t, Vector3.UP)


func _build_road() -> void:
	var asphalt := _mat(Color(0.13, 0.13, 0.14), 0.75)
	var white := _mat(Color(0.92, 0.92, 0.88), 0.5)
	var plane := PlaneMesh.new()
	plane.size = Vector2(ROAD_HALF * 2.0, SEG_L + 0.2)
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.18, 0.02, SEG_L * 0.5)
	var edge_mesh := BoxMesh.new()
	edge_mesh.size = Vector3(0.25, 0.02, SEG_L)
	for i in N_SEG:
		var node := Node3D.new()
		add_child(node)
		var pm := MeshInstance3D.new()
		pm.mesh = plane
		pm.material_override = asphalt
		node.add_child(pm)
		var dash := MeshInstance3D.new()
		dash.mesh = dash_mesh
		dash.material_override = white
		node.add_child(dash)
		for side in [-1.0, 1.0]:
			var e := MeshInstance3D.new()
			e.mesh = edge_mesh
			e.material_override = white
			e.position = Vector3(side * (ROAD_HALF - 0.4), 0.01, 0.0)
			node.add_child(e)
		road_nodes.append(node)


func _update_road() -> void:
	var base_i := int(floor(dist / SEG_L)) - 4
	if base_i == road_base_i:
		return
	road_base_i = base_i
	for k in N_SEG:
		var idx := base_i + k
		var mid := idx * SEG_L + SEG_L * 0.5
		var node: Node3D = road_nodes[posmod(idx, N_SEG)]
		node.transform = Transform3D(road_basis(mid), road_pos(mid, 0.0))
		node.get_child(1).visible = posmod(idx, 2) == 0


func _hash(x: float) -> float:
	var q := sin(x) * 43758.5453
	return q - floor(q)


func _build_mountains() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[420.0, 0.0, -40.0], [450.0, 35.0, -16.0], [540.0, 100.0, -16.0], [680.0, 200.0, -16.0]]
	var n := 120
	var pos_rings: Array = []
	var col_rings: Array = []
	for k in rings.size():
		var r: float = rings[k][0]
		var amp: float = rings[k][1]
		var y0: float = rings[k][2]
		var pr: Array = []
		var cr: Array = []
		for i in n:
			var a := float(i) / float(n) * TAU
			var rr := r * (1.0 + (_hash(i * 1.9 + k * 5.3) - 0.5) * 0.06)
			var f := 0.0
			if k > 0:
				f = 0.5 + 0.35 * sin(a * 3.0 + k) + 0.25 * sin(a * 7.1 + k * 2.3) + 0.15 * sin(a * 17.3 + k) + 0.25 * (_hash(i * 12.9 + k * 4.1) - 0.5)
				f = clampf(f, 0.0, 1.2)
			var y := y0 + amp * f
			var t := clampf(f, 0.0, 1.0) if amp > 0.0 else 0.0
			var c := Color(0.23, 0.25, 0.31).lerp(Color(0.66, 0.7, 0.78), t)
			if t > 0.7:
				c = c.lerp(Color(0.95, 0.97, 1.0), (t - 0.7) / 0.3)
			pr.append(Vector3(cos(a) * rr, y, sin(a) * rr))
			cr.append(c)
		pos_rings.append(pr)
		col_rings.append(cr)
	for k in rings.size() - 1:
		for i in n:
			var j := (i + 1) % n
			var pA: Vector3 = pos_rings[k][i]
			var pB: Vector3 = pos_rings[k][j]
			var pC: Vector3 = pos_rings[k + 1][i]
			var pD: Vector3 = pos_rings[k + 1][j]
			var cA: Color = col_rings[k][i]
			var cB: Color = col_rings[k][j]
			var cC: Color = col_rings[k + 1][i]
			var cD: Color = col_rings[k + 1][j]
			st.set_color(cA); st.add_vertex(pA)
			st.set_color(cC); st.add_vertex(pC)
			st.set_color(cB); st.add_vertex(pB)
			st.set_color(cB); st.add_vertex(pB)
			st.set_color(cC); st.add_vertex(pC)
			st.set_color(cD); st.add_vertex(pD)
	st.generate_normals()
	mountains = MeshInstance3D.new()
	mountains.mesh = st.commit()
	var m := _mat(Color.WHITE, 0.95)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mountains.material_override = m
	add_child(mountains)


func _update_mountains() -> void:
	mountains.global_position = Vector3(car.global_position.x, 0.0, car.global_position.z)


func _build_clouds() -> void:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for x in 128:
		for y in 128:
			var dd := Vector2(x - 64, y - 64).length() / 62.0
			var a := clampf(1.0 - dd, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a) * 0.9
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var tex := ImageTexture.create_from_image(img)
	clouds_root = Node3D.new()
	add_child(clouds_root)
	for i in CLOUD_N:
		var s := Sprite3D.new()
		s.texture = tex
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		var a := randf_range(0.0, TAU)
		var r := randf_range(260.0, 640.0)
		var sc := randf_range(90.0, 220.0)
		s.position = Vector3(cos(a) * r, randf_range(150.0, 260.0), sin(a) * r)
		s.scale = Vector3(sc * randf_range(1.2, 1.8), sc * 0.6, 1.0)
		s.modulate = Color(1.0, 0.95, 0.92)
		clouds_root.add_child(s)


func _update_clouds() -> void:
	clouds_root.global_position = Vector3(car.global_position.x, 0.0, car.global_position.z)


func _build_forest() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.22
	trunk.bottom_radius = 0.28
	trunk.height = 3.0
	trunk.material = _mat(Color(0.25, 0.16, 0.1), 0.9)
	var leaf := SphereMesh.new()
	leaf.radius = 2.2
	leaf.height = 3.6
	var lm := _mat(Color.WHITE, 0.8)
	lm.vertex_color_use_as_albedo = true
	leaf.material = lm

	forest_trunks = MultiMesh.new()
	forest_trunks.transform_format = MultiMesh.TRANSFORM_3D
	forest_trunks.instance_count = TREE_N
	forest_trunks.mesh = trunk
	forest_leaves = MultiMesh.new()
	forest_leaves.transform_format = MultiMesh.TRANSFORM_3D
	forest_leaves.use_colors = true
	forest_leaves.instance_count = TREE_N
	forest_leaves.mesh = leaf

	var n1 := MultiMeshInstance3D.new()
	n1.multimesh = forest_trunks
	add_child(n1)
	var n2 := MultiMeshInstance3D.new()
	n2.multimesh = forest_leaves
	add_child(n2)

	for i in TREE_N:
		tree_d.append(randf_range(-60.0, 500.0))
		_place_tree(i)


func _place_tree(i: int) -> void:
	var s := randf_range(0.8, 1.5)
	var side := 1.0 if randf() > 0.5 else -1.0
	var base := road_pos(tree_d[i], side * (ROAD_HALF + randf_range(3.0, 22.0)))
	var sc := Basis.IDENTITY.scaled(Vector3(s, s, s))
	forest_trunks.set_instance_transform(i, Transform3D(sc, base + Vector3(0.0, 1.5 * s, 0.0)))
	forest_leaves.set_instance_transform(i, Transform3D(sc, base + Vector3(0.0, 4.0 * s, 0.0)))
	forest_leaves.set_instance_color(i, LEAF_COLORS[randi() % LEAF_COLORS.size()])


func _update_forest() -> void:
	for i in TREE_N:
		if tree_d[i] < dist - 60.0:
			tree_d[i] = dist + randf_range(200.0, 520.0)
			_place_tree(i)


func _build_car() -> void:
	car = Node3D.new()
	add_child(car)
	var col: Color = CAR_COLORS[randi() % CAR_COLORS.size()]
	var body_m := _mat(col, 0.25, 0.5)
	var glass := _mat(Color(0.03, 0.04, 0.06), 0.1, 0.4)
	var carbon := _mat(Color(0.05, 0.05, 0.06), 0.5)
	var tail := _emit(Color(1.0, 0.15, 0.1), 3.0)
	var chrome := _mat(Color(0.8, 0.8, 0.82), 0.15, 1.0)

	_box(car, Vector3(2.0, 0.75, 4.4), body_m, Vector3(0, 0.7, 0))
	_box(car, Vector3(1.7, 0.6, 2.3), glass, Vector3(0, 1.25, -0.2))
	_box(car, Vector3(1.9, 0.07, 0.55), carbon, Vector3(0, 1.38, 2.15))
	_box(car, Vector3(0.1, 0.4, 0.1), carbon, Vector3(-0.7, 1.1, 2.15))
	_box(car, Vector3(0.1, 0.4, 0.1), carbon, Vector3(0.7, 1.1, 2.15))
	_box(car, Vector3(0.5, 0.15, 0.06), tail, Vector3(-0.65, 0.9, 2.22))
	_box(car, Vector3(0.5, 0.15, 0.06), tail, Vector3(0.65, 0.9, 2.22))
	for x in [-0.45, 0.45]:
		var ex := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.07
		cyl.bottom_radius = 0.07
		cyl.height = 0.25
		ex.mesh = cyl
		ex.material_override = chrome
		ex.rotation_degrees = Vector3(90, 0, 0)
		ex.position = Vector3(x, 0.35, 2.3)
		car.add_child(ex)

	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.34
	wheel_mesh.bottom_radius = 0.34
	wheel_mesh.height = 0.28
	for p in [Vector3(-0.98, 0.34, -1.4), Vector3(0.98, 0.34, -1.4), Vector3(-0.98, 0.34, 1.4), Vector3(0.98, 0.34, 1.4)]:
		var holder := Node3D.new()
		holder.position = p
		car.add_child(holder)
		var pivot := Node3D.new()
		holder.add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = wheel_mesh
		mi.rotation_degrees = Vector3(0, 0, 90)
		var tm := _mat(Color(0.05, 0.05, 0.05), 0.85)
		mi.material_override = tm
		pivot.add_child(mi)
		car_tire_mats.append(tm)
		car_wheels.append(pivot)
		if p.z < 0.0:
			car_front.append(holder)


func _update_car(dt: float) -> void:
	var b := road_basis(dist).rotated(Vector3.UP, -steer * 0.12)
	car.global_transform = Transform3D(b, road_pos(dist, lat))
	for w in car_wheels:
		w.rotation.x -= speed / 0.34 * dt
	for h in car_front:
		h.rotation.y = -steer * 0.35
	var wear_col := Color(0.05, 0.05, 0.05).lerp(Color(0.32, 0.32, 0.34), tire_wear / 100.0)
	for m in car_tire_mats:
		m.albedo_color = wear_col


func _physics(dt: float) -> void:
	var sh := float(STAGES[stage])
	var pwr := (1.0 - minf(0.85, eng_dmg / 120.0)) * (1.0 if fuel > 0.05 else 0.0)
	var vmax := (180.0 + sh * 0.12) / 3.6
	var gm: float = GEAR_MULT[gear - 1]

	throttle = move_toward(throttle, gas_in, dt * 4.0)
	brake = move_toward(brake, brake_in, dt * 6.0)
	steer = move_toward(steer, steer_in, dt * 5.0)

	var acc := throttle * (sh / 250.0 + 2.0) * gm * pwr * maxf(0.0, 1.0 - speed / vmax)
	speed += acc * dt
	speed -= brake * 18.0 * dt
	speed -= (0.12 + 0.0009 * speed * speed) * dt
	speed = maxf(0.0, speed)

	var ratio: float = RATIOS[gear - 1]
	rpm = clampf(speed * ratio * 290.0, 900.0, 8000.0)
	rpm = maxf(rpm, 900.0 + throttle * 2400.0 * pwr)
	if rpm > 7000.0 and gear < 5:
		gear += 1
	elif rpm < 2800.0 and gear > 1:
		gear -= 1

	var grip := clampf(1.0 - tire_wear * 0.0045, 0.3, 1.0)
	var limit := ROAD_HALF + SHOULDER
	var raw_lat := lat + steer * speed * 0.14 * grip * dt
	if absf(raw_lat) >= limit:
		speed *= (1.0 - 0.3 * dt)
	lat = clampf(raw_lat, -limit, limit)

	dist += speed * dt
	money += speed * dt * 0.12

	if fuel > 0.0:
		fuel = maxf(0.0, fuel - (0.02 + throttle * 0.12 + rpm / 8000.0 * 0.08) * dt)
	tire_wear = minf(100.0, tire_wear + (absf(steer) * 0.25 + brake * 0.12 + throttle * 0.04) * (speed / 40.0) * dt * 0.5)


func _make_traffic_car(col: Color) -> Node3D:
	var n := Node3D.new()
	var body := _mat(col, 0.3, 0.4)
	var glass := _mat(Color(0.03, 0.04, 0.06), 0.1, 0.4)
	var tail := _emit(Color(1.0, 0.15, 0.1), 2.5)
	_box(n, Vector3(1.9, 0.8, 4.4), body, Vector3(0, 0.5, 0))
	_box(n, Vector3(1.6, 0.55, 2.3), glass, Vector3(0, 1.0, -0.15))
	_box(n, Vector3(0.5, 0.15, 0.06), tail, Vector3(-0.62, 0.72, 2.23))
	_box(n, Vector3(0.5, 0.15, 0.06), tail, Vector3(0.62, 0.72, 2.23))
	return n


func _respawn(t: Dictionary) -> void:
	t["d"] = dist + randf_range(160.0, 420.0)
	t["v"] = randf_range(14.0, 24.0)
	t["lat"] = -4.0 if randf() < 0.5 else 4.0
	t["hit"] = false


func _build_traffic() -> void:
	for i in TRAFFIC_N:
		var node := _make_traffic_car(CAR_COLORS[randi() % CAR_COLORS.size()])
		add_child(node)
		var t := {"node": node, "d": 0.0, "lat": 0.0, "v": 0.0, "hit": false}
		_respawn(t)
		traffic.append(t)


func _update_traffic(dt: float) -> void:
	for t in traffic:
		t["d"] = float(t["d"]) + float(t["v"]) * dt
		if float(t["d"]) < dist - 120.0 or float(t["d"]) > dist + 600.0:
			_respawn(t)
		var d_t := float(t["d"])
		var l_t := float(t["lat"])
		var node: Node3D = t["node"]
		node.transform = Transform3D(road_basis(d_t), road_pos(d_t, l_t))
		var hit := absf(d_t - dist) < 4.6 and absf(l_t - lat) < 2.2
		if hit:
			if not bool(t["hit"]):
				eng_dmg = minf(100.0, eng_dmg + 4.0)
				t["hit"] = true
				_toast("Choque con tráfico: motor dañado")
			eng_dmg = minf(100.0, eng_dmg + dt * 3.0)
		else:
			t["hit"] = false


func _make_station() -> Node3D:
	var g := Node3D.new()
	var white := _mat(Color(0.91, 0.92, 0.94), 0.5, 0.1)
	var red := _mat(Color(0.84, 0.14, 0.11), 0.4)
	var dark := _mat(Color(0.11, 0.14, 0.19), 0.6, 0.3)
	var neon := _emit(Color(1.0, 0.94, 0.7), 2.2)
	var beige := _mat(Color(0.79, 0.72, 0.6), 0.9)
	_box(g, Vector3(11.0, 0.5, 16.0), white, Vector3(0, 5.6, 0))
	_box(g, Vector3(11.2, 0.9, 16.2), red, Vector3(0, 5.2, 0))
	for x in [-4.5, 4.5]:
		for z in [-6.5, 6.5]:
			_box(g, Vector3(0.4, 5.2, 0.4), white, Vector3(x, 2.6, z))
	for x in [-2.6, 2.6]:
		_box(g, Vector3(2.2, 0.7, 9.0), dark, Vector3(x, 0.35, 0))
		for z in [-2.0, 2.0]:
			_box(g, Vector3(0.7, 1.6, 0.5), dark, Vector3(x, 1.5, z))
			_box(g, Vector3(0.7, 0.3, 0.5), neon, Vector3(x, 2.45, z))
	_box(g, Vector3(9.0, 3.5, 4.0), beige, Vector3(0, 1.75, -11.0))
	_box(g, Vector3(0.25, 7.0, 0.25), white, Vector3(6.5, 3.5, 6.0))
	_box(g, Vector3(2.4, 1.4, 0.2), neon, Vector3(6.5, 6.8, 6.0))
	return g


func _build_stations() -> void:
	for j in 3:
		var g := _make_station()
		g.visible = false
		add_child(g)
		stations.append(g)
		station_k.append(-1)


func _update_stations() -> void:
	var kb := maxi(0, int(floor((dist - 300.0) / STATION_GAP)))
	for j in 3:
		var k := kb + j
		if station_k[j] != k:
			station_k[j] = k
			var sd := k * STATION_GAP + 450.0
			var node: Node3D = stations[j]
			node.transform = Transform3D(road_basis(sd), road_pos(sd, STATION_LAT))
		stations[j].visible = true

	var kc := maxi(0, roundi((dist - 450.0) / STATION_GAP))
	var sc := kc * STATION_GAP + 450.0
	var near_zone := absf(dist - sc) <= 9.0 and absf(lat - STATION_LAT) <= 3.2
	if near_zone and speed < 4.0:
		var dt_ := get_process_delta_time()
		var ga := minf(100.0 - fuel, 18.0 * dt_)
		var rp := minf(eng_dmg, 8.0 * dt_)
		var rw := minf(tire_wear, 8.0 * dt_)
		var c := ga * 2.0 + (rp + rw) * 1.5
		prompt_text = "Cargando gasolina y reparando"
		if c > money and c > 0.0:
			var f := money / c
			ga *= f
			rp *= f
			rw *= f
			c = money
			prompt_text = "Sin dinero para cargar"
		money -= c
		fuel += ga
		eng_dmg -= rp
		tire_wear -= rw
	elif near_zone:
		prompt_text = "Frena dentro de la gasolinera para cargar"
	elif absf(dist - sc) < 60.0 and absf(lat - STATION_LAT) < 8.0:
		prompt_text = "Gasolinera adelante: entra al arcén"
	else:
		prompt_text = ""


func _update_camera(dt: float) -> void:
	var cpos := car.global_position
	var target_fov := 60.0
	match cam_mode:
		0:
			cam.global_position = car.global_transform * Vector3(0.0, 2.3, 7.5)
			cam.look_at(car.global_transform * Vector3(0.0, 1.0, -8.0), Vector3.UP)
			target_fov = clampf(60.0 + speed * 0.12, 60.0, 85.0)
		1:
			cam.global_position = car.global_transform * Vector3(0.0, 1.35, -0.7)
			cam.look_at(car.global_transform * Vector3(0.0, 1.1, -25.0), Vector3.UP)
			target_fov = clampf(72.0 + speed * 0.1, 72.0, 90.0)
		2:
			orbit_idle += dt
			if orbit_id == -1 and orbit_idle > 3.0:
				orbit_yaw = lerpf(orbit_yaw, 0.0, dt * 2.0)
				orbit_pitch = lerpf(orbit_pitch, 0.25, dt * 2.0)
			var off := Vector3(sin(orbit_yaw) * cos(orbit_pitch), sin(orbit_pitch), cos(orbit_yaw) * cos(orbit_pitch)) * 8.0
			cam.global_position = cpos + Vector3(0.0, 1.2, 0.0) + car.global_transform.basis * off
			cam.look_at(cpos + Vector3(0.0, 1.0, 0.0), Vector3.UP)
			target_fov = 60.0
	cam.fov = lerpf(cam.fov, target_fov, dt * 3.0)


func _toast(msg: String) -> void:
	lbl_toast.text = msg
	toast_t = 3.5


func _update_events(dt: float) -> void:
	event_timer -= dt
	if event_timer <= 0.0:
		event_timer = randf_range(30.0, 60.0)
		_toast(EVENTOS[randi() % EVENTOS.size()] + " (alerta)")
	toast_t -= dt
	if toast_t <= 0.0:
		lbl_toast.text = ""


func _cycle_stage() -> void:
	stage = 3 if stage == 1 else (5 if stage == 3 else 1)
	_toast("Motor: etapa %d · %d hp" % [stage, STAGES[stage]])


func _read_inputs() -> void:
	var key_gas := Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)
	var key_brake := Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_SPACE)
	var key_steer := 0.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		key_steer += 1.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		key_steer -= 1.0
	gas_in = 1.0 if (key_gas or touch_gas) else 0.0
	brake_in = 1.0 if (key_brake or touch_brake) else 0.0
	steer_in = clampf(key_steer + steer_val, -1.0, 1.0)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if r_cam.has_point(e.position):
				cam_mode = (cam_mode + 1) % 3
				_toast("Cámara: " + CAM_NAMES[cam_mode])
			elif r_mod.has_point(e.position):
				_cycle_stage()
			elif r_gas.has_point(e.position):
				touch_ids[e.index] = "gas"
			elif r_brake.has_point(e.position):
				touch_ids[e.index] = "brake"
			elif r_steer.has_point(e.position) and steer_id == -1:
				steer_id = e.index
				steer_center = e.position
			elif cam_mode == 2 and orbit_id == -1:
				orbit_id = e.index
				orbit_idle = 0.0
			_recalc_touch()
		else:
			if e.index == steer_id:
				steer_id = -1
				steer_val = 0.0
			if e.index == orbit_id:
				orbit_id = -1
			touch_ids.erase(e.index)
			_recalc_touch()
	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if e.index == steer_id:
			steer_val = clampf((e.position.x - steer_center.x) / 80.0, -1.0, 1.0)
		elif e.index == orbit_id:
			orbit_yaw -= e.relative.x * 0.01
			orbit_pitch = clampf(orbit_pitch + e.relative.y * 0.008, -0.2, 1.2)
			orbit_idle = 0.0


func _recalc_touch() -> void:
	touch_gas = touch_ids.values().has("gas")
	touch_brake = touch_ids.values().has("brake")


func _notification_save_timer(dt: float) -> void:
	save_t += dt
	if save_t > 5.0:
		save_t = 0.0
		_save()


func _save() -> void:
	var data := {"money": money, "fuel": fuel, "eng": eng_dmg, "wear": tire_wear, "stage": stage}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return
	money = float(data.get("money", money))
	fuel = clampf(float(data.get("fuel", fuel)), 0.0, 100.0)
	eng_dmg = clampf(float(data.get("eng", eng_dmg)), 0.0, 100.0)
	tire_wear = clampf(float(data.get("wear", tire_wear)), 0.0, 100.0)
	stage = int(data.get("stage", stage))
	if not STAGES.has(stage):
		stage = 1


func _label(parent: Node, font_size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	parent.add_child(l)
	return l


func _button(parent: Node, text: String) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.12)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	var lab := _label(r, 26)
	lab.text = text
	lab.set_anchors_preset(Control.PRESET_FULL_RECT)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return r


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	root_ctrl = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root_ctrl)

	var names := ["Gasolina", "Motor", "Llantas"]
	for i in 3:
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.45)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root_ctrl.add_child(bg)
		var fill := ColorRect.new()
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_child(fill)
		bar_bg.append(bg)
		bar_fill.append(fill)
		var lb := _label(root_ctrl, 18)
		lb.text = names[i]
		lbl_bar.append(lb)

	lbl_speed = _label(root_ctrl, 56)
	lbl_gear = _label(root_ctrl, 30)
	lbl_money = _label(root_ctrl, 24)
	lbl_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_toast = _label(root_ctrl, 26)
	lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_prompt = _label(root_ctrl, 22)
	lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	btn_gas = _button(root_ctrl, "GAS")
	btn_brake = _button(root_ctrl, "FRENO")
	btn_cam = _button(root_ctrl, "CÁMARA")
	btn_mod = _button(root_ctrl, "MOTOR")


func _layout() -> void:
	var sz := get_viewport().get_visible_rect().size
	for i in 3:
		var bg: ColorRect = bar_bg[i]
		bg.position = Vector2(16, 110 + i * 40)
		bg.size = Vector2(220, 14)
		var lb: Label = lbl_bar[i]
		lb.position = Vector2(16, 110 + i * 40 - 22)
		lb.size = Vector2(220, 20)
	lbl_speed.position = Vector2(16, 200)
	lbl_speed.size = Vector2(320, 70)
	lbl_gear.position = Vector2(230, 220)
	lbl_gear.size = Vector2(80, 40)
	lbl_money.position = Vector2(sz.x - 270, 16)
	lbl_money.size = Vector2(254, 40)
	lbl_toast.position = Vector2(sz.x * 0.08, sz.y * 0.2)
	lbl_toast.size = Vector2(sz.x * 0.84, 120)
	lbl_prompt.position = Vector2(sz.x * 0.08, sz.y * 0.5)
	lbl_prompt.size = Vector2(sz.x * 0.84, 60)

	r_gas = Rect2(sz.x * 0.74, sz.y * 0.7, sz.x * 0.24, sz.y * 0.12)
	r_brake = Rect2(sz.x * 0.5, sz.y * 0.7, sz.x * 0.22, sz.y * 0.12)
	r_cam = Rect2(sz.x * 0.76, sz.y * 0.08, sz.x * 0.22, sz.y * 0.06)
	r_mod = Rect2(sz.x * 0.5, sz.y * 0.08, sz.x * 0.24, sz.y * 0.06)
	r_steer = Rect2(0, sz.y * 0.4, sz.x * 0.5, sz.y * 0.6)
	for pair in [[btn_gas, r_gas], [btn_brake, r_brake], [btn_cam, r_cam], [btn_mod, r_mod]]:
		var b: ColorRect = pair[0]
		var r: Rect2 = pair[1]
		b.position = r.position
		b.size = r.size


func _update_hud(dt: float) -> void:
	lbl_speed.text = str(int(speed * 3.6)) + " km/h"
	lbl_gear.text = "G" + str(gear) + " · " + str(int(rpm)) + " rpm"
	lbl_money.text = "$ " + str(int(money))
	var vals: Array = [fuel, 100.0 - eng_dmg, 100.0 - tire_wear]
	for i in 3:
		var v := clampf(float(vals[i]), 0.0, 100.0)
		var fill: ColorRect = bar_fill[i]
		fill.size = Vector2(220.0 * v / 100.0, 14.0)
		fill.color = Color(1.0, 0.23, 0.18) if v < 25.0 else (Color(1.0, 0.7, 0.1) if v < 55.0 else Color(0.24, 0.86, 0.52))
	lbl_prompt.text = prompt_text
	btn_gas.color = Color(1, 1, 1, 0.3 if gas_in > 0.0 else 0.12)
	btn_brake.color = Color(1, 1, 1, 0.3 if brake_in > 0.0 else 0.12)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_read_inputs()
	_physics(dt)
	_update_car(dt)
	_update_road()
	_update_forest()
	_update_traffic(dt)
	_update_stations()
	_update_clouds()
	_update_mountains()
	_update_camera(dt)
	_update_events(dt)
	_update_hud(dt)
	_notification_save_timer(dt)


func _mat(c: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _emit(c: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(c * 0.3, 0.4)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _box(parent: Node, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
