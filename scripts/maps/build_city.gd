extends SceneTree
## Post-apocalyptic city generator.
##
## Builds and saves:
##   res://scenes/maps/city.tscn                  (the map)
##   res://scenes/maps/city_ground_tileset.tres   (ground TileSet, 48x48)
##   res://scenes/maps/poi/perk_spot.tscn         (Perk marker)
##   res://scenes/maps/poi/mystery_box_spawn.tscn (Mystery Box marker)
##   res://scenes/maps/fx/light_radial.tres       (2D light texture)
##
## How to run (from the project folder):
##   godot --headless --path . --script res://scripts/maps/build_city.gd
##
## WARNING: running it again overwrites city.tscn. If you edit the map by hand
## in the editor, do not run the generator afterwards (or edit this script instead).
##
## Coordinates: everything in TILES (1 tile = 48 px). Props are placed by their
## base (bottom center of the sprite), which matches Y-sorting.
##
## SCALE: the player is ~45 px tall (~1.75 m). Each prop category gets a
## scale that keeps it proportional to the player (see _auto_scale).

const Props := preload("res://scripts/maps/city_props.gd")
const AmbientLightScript := preload("res://scripts/maps/ambient_light.gd")
const PerkSpotScript := preload("res://scripts/maps/perk_spot.gd")
const BoxSpawnScript := preload("res://scripts/maps/mystery_box_spawn.gd")
const PowerAnnexScene := preload("res://scenes/maps/poi/power_annex.tscn")
const GeneratorPartsScene := preload("res://scenes/maps/poi/generator_parts.tscn")
const WeaponUpgradeScene := preload("res://scenes/maps/poi/weapon_upgrade_machine.tscn")

const T := 48
## Planned utility lot on the dirt, southeast of the scrapyard Mystery Box.
const FACTORY_POWER_POSITION := Vector2(17.4, 67.8)
const FACTORY_POWER_CLEARANCE := Rect2(14.8, 64.0, 5.8, 6.6)
## Equipment bay against the west side of the checkpoint bunker.
const WEAPON_UPGRADE_POSITION := Vector2(101.5, 58.8)
const WEAPON_UPGRADE_CLEARANCE := Rect2(98.0, 55.5, 6.0, 5.0)
const MAP_W := 120
const MAP_H := 88
## Base line of the south rim buildings (end of the visible map area).
const SOUTH_EDGE := 88.0
## Base line of the north rim buildings.
const NORTH_EDGE := 10.0

const OUT_SCENE := "res://scenes/maps/city.tscn"
const OUT_TILESET := "res://scenes/maps/city_ground_tileset.tres"
const OUT_PERK := "res://scenes/maps/poi/perk_spot.tscn"
const OUT_BOX := "res://scenes/maps/poi/mystery_box_spawn.tscn"
const OUT_LIGHT_TEX := "res://scenes/maps/fx/light_radial.tres"

# Sheets used as atlases in the ground TileSet (source id -> sheet).
const GROUND_SOURCES := ["20", "10", "21", "25", "3", "16", "22", "Auto-tile-A4-Walls-1"]

# Ground materials: [source id, origin of the 2x2 block in the atlas].
const MAT := {
	"cobble": [0, Vector2i(4, 2)],      # gray cobblestone (sidewalks)
	"cobble_b": [0, Vector2i(0, 4)],    # cracked cobblestone
	"slab": [3, Vector2i(0, 4)],        # light concrete slabs
	"slab_dark": [3, Vector2i(0, 6)],   # dark concrete slabs
	"slab_crack": [0, Vector2i(6, 2)],  # cracked slabs
	"dirt": [2, Vector2i(0, 0)],        # dirt
	"sand": [0, Vector2i(0, 0)],        # sand / dry dirt
	"asphalt": [1, Vector2i(1, 9)],     # cracked asphalt (yards: gas station, ambulances)
}

# TileSet source with the synthesized road asphalt (intersections).
const ASPH_SOURCE := 100
const ASPH_TILES := 4
# Sources with the generated clean roads (horizontal with/without dashes, vertical).
const ROAD_H_SOURCE := 102
const ROAD_V_SOURCE := 103
# Generated textures (saved so the TileSet and decals can reference them).
const OUT_ASPH_TEX := "res://assets/maps/generated/road_asphalt.res"
const OUT_ROAD_H_TEX := "res://assets/maps/generated/road_horizontal.res"
const OUT_ROAD_V_TEX := "res://assets/maps/generated/road_vertical.res"
const OUT_CRACK_TEX := "res://assets/maps/generated/road_cracks.res"
const OUT_CORNER_TEX := "res://assets/maps/generated/road_corners.res"

# --- Scales (relative to the player at visual_scale 1.75) ---
# Default scale per prop kind.
const KIND_SCALE := {"B": 2.0, "S": 1.0, "T": 1.75, "P": 1.5, "F": 1.25, "N": 1.0, "D": 1.0}
# Sheets drawn at a higher resolution: multiplier for non-building props.
const SHEET_DENSITY := {"8": 0.5, "11": 0.5, "17": 0.5, "18": 0.5, "19": 0.5, "21": 0.6, "16": 0.75}
# Multiplier for buildings from sheets with a different density.
const B_DENSITY := {"21": 0.75}
# Target real-world vehicle length, in tiles (1 tile ~ 1.87 m).
const VEHICLE_LEN := {"car": 2.4, "van": 3.0, "truck": 4.8, "tank": 4.0, "heli": 6.5, "moto": 1.2}

# Syringe machine identity colors (see Perks.SPOT_PERKS).
const PERK_COLORS := {
	"residential": Color(0.35, 1.0, 0.45),
	"court": Color(1.0, 0.82, 0.25),
	"gas_station": Color(1.0, 0.28, 0.22),
	"factory": Color(0.35, 0.6, 1.0),
	"military": Color(0.8, 0.4, 1.0),
	"hospital": Color(1.0, 1.0, 1.0),
}

const C_SODIUM := Color(1.0, 0.72, 0.42)
const C_COLD := Color(0.75, 0.88, 1.0)
const C_FIRE := Color(1.0, 0.52, 0.2)

var city: Node2D
var ground: TileMapLayer
var roads: TileMapLayer
var decals: Node2D
var world: Node2D
var buildings: Node2D
var props_root: Node2D
var cur: Node2D
var lights: Node2D
var fx: Node2D
var perks_node: Node2D
var boxes_node: Node2D
var markers: Node2D

var light_tex: GradientTexture2D
var crack_tex: Texture2D
var crack_rects: Array[Rect2] = []
var road_cracks: Node2D
var road_corners: Node2D
var gen_asphalt: Image
var gen_road_h: Image
var perk_scene: PackedScene
var box_scene: PackedScene
var _tex_cache := {}
var _shape_cache := {}
var _names := {}
var _groups := {}
var _poi_positions: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	seed(1337)
	_rng.seed = 1337
	_build_light_texture()
	_build_poi_scenes()
	_build_scene()
	quit()


# ---------------------------------------------------------------------------
# Shared resources
# ---------------------------------------------------------------------------

func _build_light_texture() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 256
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	_save(t, OUT_LIGHT_TEX)
	light_tex = load(OUT_LIGHT_TEX)


func _make_light(color: Color, radius_tiles: float, energy: float) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = light_tex
	l.texture_scale = radius_tiles * T * 2.0 / 256.0
	l.color = color
	l.energy = energy
	return l


func _set_light_mode(l: PointLight2D, mode: int, amount := 0.25, speed := 1.0, phase := 0.0) -> void:
	var e := l.energy
	l.set_script(AmbientLightScript)
	l.set(&"mode", mode)
	l.set(&"base_energy", e)
	l.set(&"amount", amount)
	l.set(&"speed", speed)
	l.set(&"phase", phase)


func _build_poi_scenes() -> void:
	# --- Perk spot: black soda machine as a marker ---
	var perk := Marker2D.new()
	perk.name = "PerkSpot"
	perk.set_script(PerkSpotScript)
	var d: Array = Props.PROPS["soda_black"]
	var spr := Sprite2D.new()
	spr.name = "Machine"
	spr.texture = _prop_tex(d[0])
	spr.region_enabled = true
	spr.region_rect = d[1]
	spr.centered = false
	spr.scale = Vector2(1.5, 1.5)
	spr.offset = Vector2(-d[1].size.x / 2.0, -d[1].size.y)
	_own(perk, spr, perk)
	var body := StaticBody2D.new()
	body.name = "Body"
	_own(perk, body, perk)
	var cs := CollisionShape2D.new()
	cs.name = "Shape"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(34, 20)
	cs.shape = rect
	cs.position = Vector2(0, -10)
	_own(body, cs, perk)
	var glow := _make_light(Color(1, 0.3, 0.3), 2.4, 1.5)
	glow.name = "Glow"
	glow.position = Vector2(0, -32)
	_set_light_mode(glow, 2, 0.18, 0.6)
	_own(perk, glow, perk)
	var halo := _make_light(Color(1, 0.3, 0.3), 1.3, 1.1)
	halo.name = "FloorHalo"
	halo.position = Vector2(0, 8)
	_own(perk, halo, perk)
	_save_scene(perk, OUT_PERK)
	perk.free()
	perk_scene = load(OUT_PERK)

	# --- Mystery Box spawn: 2x1-tile area marked on the ground ---
	var box := Marker2D.new()
	box.name = "MysteryBoxSpawn"
	box.set_script(BoxSpawnScript)
	# The ground mark itself is drawn by mystery_box_spawn.gd.
	var bglow := _make_light(Color(0.45, 0.85, 0.8), 2.2, 0.85)
	bglow.name = "Glow"
	_set_light_mode(bglow, 2, 0.45, 0.8)
	_own(box, bglow, box)
	_save_scene(box, OUT_BOX)
	box.free()
	box_scene = load(OUT_BOX)


# ---------------------------------------------------------------------------
# Main scene
# ---------------------------------------------------------------------------

func _build_scene() -> void:
	city = Node2D.new()
	city.name = "City"

	_add_environment()

	ground = TileMapLayer.new()
	ground.name = "Ground"
	ground.tile_set = _build_tileset()
	_own(city, ground)
	# Roads use 96 px cells (48 px tiles drawn at 2x): lanes wide enough
	# for the player size.
	roads = TileMapLayer.new()
	roads.name = "Roads"
	roads.tile_set = ground.tile_set
	roads.scale = Vector2(2, 2)
	_own(city, roads)
	road_corners = _node(city, "RoadCorners")
	road_cracks = _node(city, "RoadCracks")
	decals = _node(city, "Decals")

	world = _node(city, "World", true)
	buildings = _node(world, "Buildings", true)
	props_root = _node(world, "Props", true)
	var pois := _node(world, "POIs", true)
	perks_node = _node(pois, "PerkSpots", true)
	boxes_node = _node(pois, "MysteryBoxSpawns", true)

	lights = _node(city, "Lights")
	fx = _node(city, "FX")
	markers = _node(city, "Markers")

	_paint_ground()
	_layout()
	_add_bounds()
	_add_atmosphere()
	_add_markers()

	_save_scene(city, OUT_SCENE)
	city.free()
	print("City generated: ", OUT_SCENE)


func _add_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.05
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.4)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 0.78
	# Color grading: cold shadows (teal), warm highlights (amber).
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.65, 1.0])
	g.colors = PackedColorArray([
		Color(0.02, 0.035, 0.06), Color(0.24, 0.28, 0.32),
		Color(0.66, 0.65, 0.6), Color(1.0, 0.95, 0.84)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.width = 256
	env.adjustment_color_correction = gt
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	_own(city, we)

	var cm := CanvasModulate.new()
	cm.name = "NightTint"
	cm.color = Color(0.46, 0.49, 0.62)
	_own(city, cm)


func _build_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	for i in GROUND_SOURCES.size():
		var sheet: String = GROUND_SOURCES[i]
		var src := TileSetAtlasSource.new()
		src.texture = _tex(sheet)
		src.texture_region_size = Vector2i(T, T)
		var img := Image.load_from_file(ProjectSettings.globalize_path(Props.sheet_path(sheet)))
		for cy in img.get_height() / T:
			for cx in img.get_width() / T:
				if not img.get_region(Rect2i(cx * T, cy * T, T, T)).is_invisible():
					src.create_tile(Vector2i(cx, cy))
		ts.add_source(src, i)
	# --- Roads generated from sheet 20 (no baked-in cracks) ---
	var road_src := Image.load_from_file(ProjectSettings.globalize_path(Props.sheet_path("20")))
	road_src.convert(Image.FORMAT_RGBA8)
	var asph_img := _make_road_asphalt(road_src)
	_add_generated_source(ts, asph_img, ASPH_SOURCE, OUT_ASPH_TEX)
	gen_asphalt = asph_img
	gen_road_h = _make_clean_road(road_src, asph_img, false)
	_add_generated_source(ts, gen_road_h, ROAD_H_SOURCE, OUT_ROAD_H_TEX)
	_add_generated_source(ts, _make_clean_road(road_src, asph_img, true), ROAD_V_SOURCE, OUT_ROAD_V_TEX)
	# Whole cracks cut out of the original roads (used as decals).
	_build_crack_atlas(road_src)
	_save(ts, OUT_TILESET)
	return load(OUT_TILESET)


func _add_generated_source(ts: TileSet, img: Image, id: int, path: String) -> void:
	_save(ImageTexture.create_from_image(img), path)
	var src := TileSetAtlasSource.new()
	src.texture = load(path)
	src.texture_region_size = Vector2i(T, T)
	for cy in img.get_height() / T:
		for cx in img.get_width() / T:
			src.create_tile(Vector2i(cx, cy))
	ts.add_source(src, id)


## Plain asphalt block (ASPH_TILES x ASPH_TILES tiles) with the SAME color and
## grain as the roads: copies clean 8x8 blocks (no dashes, curb or crack) from
## the middle of the lanes and scatters them randomly. The asphalt is fine
## noise, so seams do not show and the block tiles seamlessly.
func _make_road_asphalt(src: Image) -> Image:
	var strips := [Rect2i(288, 396, 384, 30), Rect2i(288, 438, 384, 30)]
	var P := 8
	var patches: Array[Image] = []
	for strip: Rect2i in strips:
		for y in range(strip.position.y, strip.end.y - P + 1, 2):
			for x in range(strip.position.x, strip.end.x - P + 1, 3):
				var patch := src.get_region(Rect2i(x, y, P, P))
				if _is_clean_asphalt(patch):
					patches.append(patch)
	var size := ASPH_TILES * T
	var out := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	if patches.is_empty():
		out.fill(Color8(0x4e, 0x4a, 0x50))
		return out
	for py in size / P:
		for px in size / P:
			var patch: Image = patches[rng.randi() % patches.size()]
			out.blit_rect(patch, Rect2i(0, 0, P, P), Vector2i(px * P, py * P))
	return out


func _is_clean_asphalt(patch: Image) -> bool:
	for y in patch.get_height():
		for x in patch.get_width():
			var l := patch.get_pixel(x, y).get_luminance()
			if l < 0.27 or l > 0.335:   # crack (dark) or dash / curb (light)
				return false
	return true


## Clean 2-cell-wide road (96 px) generated from sheet 20:
##   curb copied from a crack-free stretch + synthesized asphalt +
##   yellow dashes copied from a clean stretch.
## Horizontal: ASPH_TILES x 4 tiles image. Rows 0-1 = road with dashes;
##   rows 2-3 = road WITHOUT dashes (closed side of T intersections).
## Vertical (transposed): 2 x ASPH_TILES tiles image, with dashes.
##
## Road profile in the sheet (px within the 96): 0-9 curb, 10-86 asphalt,
## 47-49 yellow dash, 87-95 curb.
func _make_clean_road(src: Image, asph: Image, vertical: bool) -> Image:
	# Samples of the original road in "along" (u) x "across" (v) coordinates.
	# Horizontal: tiles 6-13 / rows 8-9. Vertical: tiles 0-1 and 14-15 / rows 8-9.
	var along_len := 8 * T if not vertical else 2 * T
	var samples: Array = []   # [origin_x, origin_y]
	if vertical:
		samples = [Vector2i(0, 8 * T), Vector2i(14 * T, 8 * T)]
	else:
		samples = [Vector2i(6 * T, 8 * T)]
	var get_px := func(o: Vector2i, u: int, v: int) -> Color:
		return src.get_pixel(o.x + v, o.y + u) if vertical else src.get_pixel(o.x + u, o.y + v)
	# Picks the 48 px window (tile aligned) with the cleanest curb.
	var best_curb := [samples[0], 0]
	var best_curb_score := INF
	var best_dash := [samples[0], 0]
	var best_dash_score := INF
	for o: Vector2i in samples:
		for w in range(0, along_len, T):
			var curb_bad := 0
			var dash_bad := 0
			for u in range(w, w + T):
				for v in range(0, 96):
					var c: Color = get_px.call(o, u, v)
					var l := c.get_luminance()
					var curb_band := v < 10 or v > 86
					if curb_band:
						var ref: Color = get_px.call(o, w, v)
						if absf(l - ref.get_luminance()) > 0.12:
							curb_bad += 1
					elif l < 0.25:
						# a crack near the dash ruins the dash window
						if v > 40 and v < 56:
							dash_bad += 1
			if curb_bad < best_curb_score:
				best_curb_score = curb_bad
				best_curb = [o, w]
			if dash_bad < best_dash_score:
				best_dash_score = dash_bad
				best_dash = [o, w]
	var along_out := ASPH_TILES * T
	var rows := 2 if vertical else 4          # "across" cells (horizontal: with and without dashes)
	var out_w := 2 * T if vertical else along_out
	var out_h := along_out if vertical else 4 * T
	var out := Image.create(out_w, out_h, false, Image.FORMAT_RGBA8)
	var aw := asph.get_width()
	for set_i in (1 if vertical else 2):
		var with_dash := set_i == 0
		for u in along_out:
			for v in 96:
				var c: Color
				var x := v if vertical else u
				var y := u if vertical else v + set_i * 96
				if v < 10 or v > 86:
					c = get_px.call(best_curb[0], best_curb[1] + posmod(u, T), v)
				else:
					c = asph.get_pixel(posmod(x, aw), posmod(y, aw))
					if with_dash and v >= 45 and v <= 51:
						var d: Color = get_px.call(best_dash[0], best_dash[1] + posmod(u, T), v)
						if d.r - d.b > 0.06 and d.get_luminance() > 0.3:
							c = d
				out.set_pixel(x, y, c)
	return out


## Cuts WHOLE cracks (not touching the tile border) out of the middle of the
## original roads and packs them into an atlas, to be used as free decals.
func _build_crack_atlas(src: Image) -> void:
	# [sheet, region]. Cracks from other asphalt sheets add variety; only the
	# dark crack pixels are copied, so the source asphalt color does not
	# matter.
	var regions := [
		["20", Rect2i(6 * T, 8 * T + 10, 8 * T, 77)],      # horizontal road (middle)
		["20", Rect2i(9, 8 * T, 78, 2 * T)],               # vertical road (tiles 0-1)
		["20", Rect2i(14 * T + 9, 8 * T, 78, 2 * T)],      # vertical road (tiles 14-15)
		["10", Rect2i(0, 7 * T, 4 * T, 4 * T)],           # cracked asphalt
		["15", Rect2i(4, 8 * T + 4, 4 * T - 8, 3 * T - 8)],  # parking lot
		["21", Rect2i(0, 14 * T, 4 * T, 2 * T)],           # light cracked asphalt
		["16", Rect2i(100, 722, 230, 44)],                # cracked asphalt
	]
	var cracks: Array[Image] = []
	for entry in regions:
		src = Image.load_from_file(ProjectSettings.globalize_path(Props.sheet_path(entry[0])))
		src.convert(Image.FORMAT_RGBA8)
		var reg: Rect2i = entry[1]
		reg = reg.intersection(Rect2i(Vector2i.ZERO, src.get_size()))
		var thr := _median_lum(src, reg) - 0.05
		var W := reg.size.x
		var H := reg.size.y
		var mask := PackedByteArray()
		mask.resize(W * H)
		for y in H:
			for x in W:
				if src.get_pixelv(reg.position + Vector2i(x, y)).get_luminance() < thr:
					mask[y * W + x] = 1
		var seen := PackedByteArray()
		seen.resize(W * H)
		for y in H:
			for x in W:
				if mask[y * W + x] == 0 or seen[y * W + x] == 1:
					continue
				var stack := [Vector2i(x, y)]
				seen[y * W + x] = 1
				var pts: Array[Vector2i] = []
				var mn := Vector2i(x, y)
				var mx := Vector2i(x, y)
				while not stack.is_empty():
					var q: Vector2i = stack.pop_back()
					pts.append(q)
					mn = Vector2i(mini(mn.x, q.x), mini(mn.y, q.y))
					mx = Vector2i(maxi(mx.x, q.x), maxi(mx.y, q.y))
					for dy in range(-2, 3):
						for dx in range(-2, 3):
							var n := q + Vector2i(dx, dy)
							if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H:
								continue
							var k := n.y * W + n.x
							if mask[k] == 1 and seen[k] == 0:
								seen[k] = 1
								stack.append(n)
				var size := mx - mn + Vector2i.ONE
				var touches := mn.x <= 1 or mn.y <= 1 or mx.x >= W - 2 or mx.y >= H - 2
				if touches or pts.size() < 20 or maxi(size.x, size.y) < 14 or maxi(size.x, size.y) > 90:
					continue
				# Crack image: dark pixels + 1 px soft edge.
				var pad := 2
				var img := Image.create(size.x + pad * 2, size.y + pad * 2, false, Image.FORMAT_RGBA8)
				for py in img.get_height():
					for px in img.get_width():
						var sp := reg.position + mn + Vector2i(px - pad, py - pad)
						var c := src.get_pixelv(sp)
						var l := c.get_luminance()
						if l < thr:
							img.set_pixel(px, py, c)
						elif l < thr + 0.03 and _has_dark_neighbor(src, sp, thr):
							img.set_pixel(px, py, Color(c, 0.6))
				cracks.append(img)
	# Packs into a simple atlas (one row at a time).
	var atlas_w := 512
	var x := 0
	var y := 0
	var row_h := 0
	var rects: Array[Rect2] = []
	for img in cracks:
		if x + img.get_width() > atlas_w:
			x = 0
			y += row_h + 1
			row_h = 0
		rects.append(Rect2(x, y, img.get_width(), img.get_height()))
		x += img.get_width() + 1
		row_h = maxi(row_h, img.get_height())
	var atlas := Image.create(atlas_w, maxi(1, y + row_h), false, Image.FORMAT_RGBA8)
	for i in cracks.size():
		atlas.blit_rect(cracks[i], Rect2i(Vector2i.ZERO, cracks[i].get_size()), Vector2i(rects[i].position))
	_save(ImageTexture.create_from_image(atlas), OUT_CRACK_TEX)
	crack_tex = load(OUT_CRACK_TEX)
	crack_rects = rects
	print("Cracks extracted: ", rects.size())


func _median_lum(img: Image, r: Rect2i) -> float:
	var ls: Array[float] = []
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			ls.append(img.get_pixel(x, y).get_luminance())
	ls.sort()
	return ls[ls.size() / 2] if not ls.is_empty() else 0.3


func _has_dark_neighbor(img: Image, p: Vector2i, thr: float) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = p + d
		if n.x >= 0 and n.y >= 0 and n.x < img.get_width() and n.y < img.get_height():
			if img.get_pixelv(n).get_luminance() < thr:
				return true
	return false


## Crack decal (2x scale, like the roads). rot in degrees (0/90/180/270).
func crack(x: float, y: float, idx: int, rot := 0, flip := false) -> void:
	if crack_rects.is_empty():
		return
	var r: Rect2 = crack_rects[posmod(idx, crack_rects.size())]
	var s := Sprite2D.new()
	s.texture = crack_tex
	s.region_enabled = true
	s.region_rect = r
	s.scale = Vector2(2, 2)
	s.rotation_degrees = rot
	s.flip_h = flip
	s.position = Vector2(x * T, y * T).round()
	s.name = _unique(road_cracks, "Crack")
	_own(road_cracks, s)


# ---------------------------------------------------------------------------
# CITY GRID (in tiles)
#
#  y  0-9   north rim buildings (base at y=10)
#     10-11 sidewalk | 12-15 NORTH STREET | 16-17 sidewalk
#     18-39 northern blocks
#     40-41 sidewalk | 42-49 AVENUE (4 lanes) | 50-51 sidewalk
#     52-71 southern blocks
#     72-73 sidewalk | 74-77 SOUTH STREET | 78-79 sidewalk
#     80-88 south rim buildings (base at y=88)
#
#  x  0-1 barricades | 2-23 west block | 24-25 sidew. | 26-29 WEST STREET | 30-31 sidew.
#     North: 32-45 Apartments | 46-47 passage | 48-71 Plaza | 72-73 passage | 74-87 School
#     South: 32-55 Hospital | 56-57 sidew. | 58-61 BOULEVARD | 62-63 sidew. | 64-87 Camp
#     88-89 sidew. | 90-93 EAST STREET | 94-95 sidew. | 96-117 east block | 118-119 barricades
# ---------------------------------------------------------------------------

const ROAD_H := [12, 42, 46, 74]          # top y of each horizontal street (4 tiles)
const ROAD_V := [26, 90]                  # x of the full vertical streets
const BOULEVARD_X := 58                     # vertical street in the south only


func _h01(x: int, y: int) -> float:
	var h := (x * 73856093) ^ (y * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	return float(posmod(h, 10007)) / 10007.0


func fill(mat: String, x0: int, y0: int, x1: int, y1: int, alt := "", chance := 0.0, layer: TileMapLayer = null) -> void:
	if layer == null:
		layer = ground
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var m := mat
			if alt != "" and _h01(x >> 1, y >> 1) < chance:
				m = alt
			var d: Array = MAT[m]
			layer.set_cell(Vector2i(x, y), d[0], d[1] + Vector2i(posmod(x, 2), posmod(y, 2)))


## Horizontal street: 4 tiles tall starting at y_tile (2 cells of 96 px).
func road_h(y_tile: int, x0: int, x1: int) -> void:
	var cy := y_tile / 2
	for cx in range(x0 / 2, x1 / 2 + 1):
		for dy in 2:
			roads.set_cell(Vector2i(cx, cy + dy), ROAD_H_SOURCE, Vector2i(posmod(cx, ASPH_TILES), dy))


## Vertical street: 4 tiles wide starting at x_tile.
func road_v(x_tile: int, y0: int, y1: int) -> void:
	var cx := x_tile / 2
	for cy in range(y0 / 2, y1 / 2 + 1):
		for dx in 2:
			roads.set_cell(Vector2i(cx + dx, cy), ROAD_V_SOURCE, Vector2i(dx, posmod(cy, ASPH_TILES)))


## Plain asphalt (intersections) in tile coordinates.
## Uses the synthesized asphalt (same color/grain as the roads), seamless.
## open_top / open_bottom: does the vertical street continue up / down?
## On the closed side (T intersection) the horizontal street curb is kept.
func road_plain(x0: int, y0: int, x1: int, y1: int, open_top := true, open_bottom := true) -> void:
	var cy0 := y0 / 2
	var cy1 := y1 / 2
	for cy in range(cy0, cy1 + 1):
		for cx in range(x0 / 2, x1 / 2 + 1):
			var cell := Vector2i(cx, cy)
			if cy == cy0 and not open_top:
				roads.set_cell(cell, ROAD_H_SOURCE, Vector2i(posmod(cx, ASPH_TILES), 2))
			elif cy == cy1 and not open_bottom:
				roads.set_cell(cell, ROAD_H_SOURCE, Vector2i(posmod(cx, ASPH_TILES), 3))
			else:
				roads.set_cell(cell, ASPH_SOURCE,
					Vector2i(posmod(cx, ASPH_TILES), posmod(cy, ASPH_TILES)))


func _paint_ground() -> void:
	# Base: cobblestone sidewalks everywhere.
	fill("cobble", 0, 0, MAP_W - 1, MAP_H - 1, "cobble_b", 0.14)

	# Blocks.
	fill("dirt", 2, 18, 23, 39)                              # Residential
	fill("slab", 4, 27, 21, 35, "slab_crack", 0.25)          # playground floor
	fill("slab_crack", 32, 18, 45, 39, "slab_dark", 0.4)     # Apartments / alleys
	fill("slab_dark", 48, 18, 71, 39, "slab", 0.1)           # Plaza (border)
	fill("slab", 50, 20, 69, 37, "slab_crack", 0.18)         # Plaza (center)
	fill("slab_dark", 74, 18, 87, 39, "slab_crack", 0.25)    # School
	fill("asphalt", 96, 18, 117, 39)                         # Gas station
	fill("dirt", 2, 52, 23, 71)                              # Scrapyard
	fill("slab_crack", 2, 52, 23, 61, "slab_dark", 0.35)     # factory yard
	fill("slab", 32, 52, 55, 71, "slab_crack", 0.15)         # Hospital (yard)
	fill("asphalt", 32, 61, 40, 71)                          # ambulance bay
	fill("slab_dark", 48, 61, 55, 71, "slab_crack", 0.3)     # triage
	fill("dirt", 64, 52, 87, 71)                             # Camp
	fill("sand", 96, 52, 117, 71)                            # Military checkpoint

	# Streets.
	for y in ROAD_H:
		road_h(y, 0, MAP_W - 1)
	for x in ROAD_V:
		road_v(x, 12, 77)
	road_v(BOULEVARD_X, 50, 77)

	# Intersections in plain asphalt.
	# (North and South streets are T intersections: the vertical street does not
	#  continue off the map, so the curb on that side is kept.)
	for x in ROAD_V:
		road_plain(x, 12, x + 3, 15, false, true)
		road_plain(x, 42, x + 3, 49)
		road_plain(x, 74, x + 3, 77, true, false)
	road_plain(BOULEVARD_X, 42, BOULEVARD_X + 3, 49, false, true)
	road_plain(BOULEVARD_X, 74, BOULEVARD_X + 3, 77, true, false)

	_build_road_corners()
	_scatter_road_stains()
	_scatter_road_cracks()


## Scatters whole cracks over the roads (intersections included). They stay
## in the middle of the lanes, away from the curb, so they are never cut off.
func _scatter_road_cracks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var idx := 0
	# Horizontal streets: two lanes per street (middle of each lane).
	for y in ROAD_H:
		var x := 3.0 + rng.randf() * 4.0
		while x < MAP_W - 3.0:
			var rot := 0 if rng.randf() < 0.7 else 180
			var across := _crack_extent(idx, rot).y
			if across <= ROAD_INNER:
				crack(x, _fit_in_road(y, across, rng), idx, rot, rng.randf() < 0.5)
			idx += 1
			x += rng.randf_range(4.0, 9.0)
	# Vertical streets.
	var verticals := []
	for vx in ROAD_V:
		verticals.append([vx, 12.0, 77.0])
	verticals.append([BOULEVARD_X, 50.0, 77.0])
	for v in verticals:
		var yy: float = v[1] + 2.0 + rng.randf() * 3.0
		while yy < v[2] - 1.0:
			var rot := 90 if rng.randf() < 0.5 else 270
			var across := _crack_extent(idx, rot).x
			if across <= ROAD_INNER:
				crack(_fit_in_road(v[0], across, rng), yy, idx, rot, rng.randf() < 0.5)
			idx += 1
			yy += rng.randf_range(4.0, 8.0)


## Inner road width (between the curbs), in tiles.
const ROAD_INNER := 3.3


## Size in tiles of crack idx, already scaled (2x) and rotated.
func _crack_extent(idx: int, rot: int) -> Vector2:
	var r: Rect2 = crack_rects[posmod(idx, crack_rects.size())]
	var s := r.size * 2.0 / T
	return Vector2(s.y, s.x) if rot % 180 != 0 else s


## Random center so a crack of size 'size' fits entirely between the curbs
## of a road starting at 'start' (4 tiles).
func _fit_in_road(start: float, size: float, rng: RandomNumberGenerator) -> float:
	var lo := start + 0.35 + size / 2.0
	var hi := start + 3.65 - size / 2.0
	return rng.randf_range(lo, maxf(lo, hi))


# ---------------------------------------------------------------------------
# Corners: the curb turns from one street into the other
# ---------------------------------------------------------------------------
# Everything here is measured in "road px" (the Roads layer is drawn at 2x:
# 1 tile = 24 road px). Curb widths in the texture: top / left side
# = 10 px, bottom / right side = 9 px.

const CORNER_R := 8          # sidewalk corner radius (road px)
const RP := 24               # road px per tile


func _build_road_corners() -> void:
	# [K (corner point), sx, sy, inner radius, is median]
	# (sx, sy) points to the side where the sidewalk / median is.
	var specs: Array = []
	for v in ROAD_V:
		var X0: int = v * RP
		var X1: int = (v + 4) * RP
		# North Street (T closed at the top): only the bottom corners.
		specs.append([Vector2(X0, 16 * RP), -1, 1, CORNER_R, false])
		specs.append([Vector2(X1, 16 * RP), 1, 1, CORNER_R, false])
		# Avenue (full intersection): 4 corners + median caps.
		_avenue_corners(specs, X0, X1, true)
		# South Street (T closed at the bottom): only the top corners.
		specs.append([Vector2(X0, 74 * RP), -1, -1, CORNER_R, false])
		specs.append([Vector2(X1, 74 * RP), 1, -1, CORNER_R, false])
	var BX0: int = BOULEVARD_X * RP
	var BX1: int = (BOULEVARD_X + 4) * RP
	_avenue_corners(specs, BX0, BX1, false)
	specs.append([Vector2(BX0, 74 * RP), -1, -1, CORNER_R, false])
	specs.append([Vector2(BX1, 74 * RP), 1, -1, CORNER_R, false])

	# Generates one image per corner and packs them into an atlas.
	var imgs: Array[Image] = []
	var tls: Array[Vector2] = []
	for s in specs:
		var res: Array = _corner_image(s[0], s[1], s[2], s[3], s[4])
		imgs.append(res[0])
		tls.append(res[1])
	var atlas_w := 256
	var x := 0
	var y := 0
	var row_h := 0
	var rects: Array[Rect2] = []
	for img in imgs:
		if x + img.get_width() > atlas_w:
			x = 0
			y += row_h + 1
			row_h = 0
		rects.append(Rect2(x, y, img.get_width(), img.get_height()))
		x += img.get_width() + 1
		row_h = maxi(row_h, img.get_height())
	var atlas := Image.create(atlas_w, y + row_h, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		atlas.blit_rect(imgs[i], Rect2i(Vector2i.ZERO, imgs[i].get_size()), Vector2i(rects[i].position))
	_save(ImageTexture.create_from_image(atlas), OUT_CORNER_TEX)
	var tex: Texture2D = load(OUT_CORNER_TEX)
	for i in imgs.size():
		var sp := Sprite2D.new()
		sp.name = _unique(road_corners, "Corner")
		sp.texture = tex
		sp.region_enabled = true
		sp.region_rect = rects[i]
		sp.centered = false
		sp.scale = Vector2(2, 2)
		sp.position = tls[i] * 2.0
		_own(road_corners, sp)


## Avenue corners (two carriageways with a median in between).
## with_top = the vertical street continues upward (full intersection).
func _avenue_corners(specs: Array, X0: int, X1: int, with_top: bool) -> void:
	if with_top:
		specs.append([Vector2(X0, 42 * RP), -1, -1, CORNER_R, false])
		specs.append([Vector2(X1, 42 * RP), 1, -1, CORNER_R, false])
	specs.append([Vector2(X0, 50 * RP), -1, 1, CORNER_R, false])
	specs.append([Vector2(X1, 50 * RP), 1, 1, CORNER_R, false])
	# Rounded median caps (line y = 46).
	var Yb := 46 * RP
	specs.append([Vector2(X0, Yb), -1, -1, 0, true])   # bottom half, left cap
	specs.append([Vector2(X0, Yb), -1, 1, 0, true])    # top half, left cap
	specs.append([Vector2(X1, Yb), 1, -1, 0, true])
	specs.append([Vector2(X1, Yb), 1, 1, 0, true])


## One corner: curb arc between the horizontal and the vertical strip.
## Returns [image, top-left corner in road px].
func _corner_image(K: Vector2, sx: int, sy: int, r_in: int, median: bool) -> Array:
	# Curb strip on the sidewalk side: top (sy=-1) 10 px, bottom 9 px.
	var W := 10 if sy == -1 else 9
	var C := K + Vector2(sx, sy) * r_in
	var span := r_in + W
	var far := C - Vector2(sx, sy) * span
	var tl := Vector2(minf(C.x, far.x), minf(C.y, far.y))
	var img := Image.create(span, span, false, Image.FORMAT_RGBA8)
	var aw := gen_asphalt.get_width()
	var rw := gen_road_h.get_width()
	for j in span:
		for i in span:
			var P := tl + Vector2(i + 0.5, j + 0.5)
			var d := P.distance_to(C)
			if d < r_in:
				continue                     # sidewalk (transparent)
			var idx := int(d - r_in)
			if idx < W:
				# Curb texture following the arc.
				var ang := absf(atan2(P.y - C.y, P.x - C.x))
				var u := posmod(int(ang * (r_in + idx)) + int(K.x + K.y), rw)
				var row := idx if sy == -1 else 95 - idx
				img.set_pixel(i, j, gen_road_h.get_pixel(u, row))
			elif not median:
				# Asphalt (covers the straight end of the strip that was there).
				img.set_pixel(i, j, gen_asphalt.get_pixel(posmod(int(P.x), aw), posmod(int(P.y), aw)))
	return [img, tl]


## Subtle stains (moisture/oil) to break up the asphalt uniformity.
func _scatter_road_stains() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	var spots: Array[Vector2] = []
	for y in ROAD_H:
		var x := rng.randf_range(2.0, 6.0)
		while x < MAP_W - 2.0:
			spots.append(Vector2(x, y + rng.randf_range(1.2, 2.8)))
			x += rng.randf_range(3.0, 7.0)
	for vx in ROAD_V:
		var yy := 14.0
		while yy < 76.0:
			spots.append(Vector2(vx + rng.randf_range(1.2, 2.8), yy))
			yy += rng.randf_range(3.0, 7.0)
	for s in spots:
		var sp := Sprite2D.new()
		sp.name = _unique(road_cracks, "Stain")
		sp.texture = light_tex
		var w := rng.randf_range(0.22, 0.45)
		sp.scale = Vector2(w * rng.randf_range(1.0, 1.8), w)
		sp.rotation = rng.randf() * PI
		sp.modulate = Color(0.06, 0.05, 0.07, rng.randf_range(0.1, 0.2))
		sp.position = s * T
		_own(road_cracks, sp)


# ---------------------------------------------------------------------------
# Placement helpers
# ---------------------------------------------------------------------------

func group(path: String) -> Node2D:
	## Selects/creates the current group: "Props/Residential", "Buildings/NorthRim"...
	if _groups.has(path):
		cur = _groups[path]
		return cur
	var parts := path.split("/")
	var parent: Node2D = buildings if parts[0] == "Buildings" else props_root
	var n := _node(parent, parts[1], true)
	_groups[path] = n
	cur = n
	return n


func _vehicle_scale(id: String, w_tiles: float) -> float:
	var cat := "car"
	for k in ["tanker", "truck", "trailer", "crane", "bulldozer", "rv"]:
		if id.begins_with(k) or id.contains("_" + k) or id == k:
			cat = "truck"
	if id.contains("van") or id == "ambulance":
		cat = "van"
	if id.begins_with("tank_"):
		cat = "tank"
	if id.begins_with("heli"):
		cat = "heli"
	if id.begins_with("moto") or id == "tuktuk":
		cat = "moto"
	var s: float = VEHICLE_LEN[cat] / w_tiles
	return clampf(roundf(s * 4.0) / 4.0, 0.75, 2.0)


func _auto_scale(id: String, d: Array, kind: String) -> float:
	var sheet: String = d[0]
	var w: float = d[1].size.x / T
	if kind == "V":
		return _vehicle_scale(id, w)
	if kind == "B":
		return KIND_SCALE["B"] * B_DENSITY.get(sheet, 1.0)
	return KIND_SCALE[kind] * SHEET_DENSITY.get(sheet, 1.0)


## Places a prop. Options: s (absolute scale), m (multiplier of the automatic
## scale), flip, kind (overrides the kind), col (collision size in original
## sprite px), mod (color).
func p(id: String, x: float, y: float, o := {}) -> Sprite2D:
	if not Props.PROPS.has(id):
		push_error("Unknown prop: " + id)
		return null
	var d: Array = Props.PROPS[id]
	var r: Rect2 = d[1]
	var kind: String = o.get("kind", d[2])
	var s := Sprite2D.new()
	s.texture = _prop_tex(d[0])
	s.region_enabled = true
	s.region_rect = r
	s.centered = false
	s.offset = Vector2(-roundf(r.size.x / 2.0), -r.size.y)
	var sc: float = o.get("s", _auto_scale(id, d, d[2]) * o.get("m", 1.0))
	s.scale = Vector2(sc, sc)
	s.flip_h = o.get("flip", false)
	s.position = Vector2(x * T, y * T).round()
	var parent: Node = decals if kind == "D" else cur
	s.name = _unique(parent, id)
	if o.has("mod"):
		s.modulate = o["mod"]
	_own(parent, s)
	if kind not in ["D", "N"] or o.has("col"):
		_collide(s, r.size, kind, o)
	return s


func _collide(s: Sprite2D, size: Vector2, kind: String, o: Dictionary) -> void:
	var c := Vector2.ZERO
	match kind:
		"B": c = Vector2(size.x * 0.94, size.y * 0.86)
		"V": c = Vector2(size.x * 0.9, size.y * 0.55)
		"S": c = Vector2(size.x * 0.85, size.y * 0.5)
		"T": c = Vector2(maxf(10.0, size.x * 0.18), 10)
		"P": c = Vector2(8, 6)
		"F": c = Vector2(size.x * 0.96, minf(16.0, size.y * 0.35))
		_: c = Vector2(size.x * 0.8, size.y * 0.4)
	if o.has("col"):
		c = o["col"]
	c = c.round()
	var body := StaticBody2D.new()
	body.name = "Body"
	_own(s, body)
	var cs := CollisionShape2D.new()
	cs.name = "Shape"
	var key := str(c)
	if not _shape_cache.has(key):
		var rs := RectangleShape2D.new()
		rs.size = c
		_shape_cache[key] = rs
	cs.shape = _shape_cache[key]
	cs.position = Vector2(0, -c.y / 2.0)
	_own(body, cs)


## Width in tiles of a prop with its automatic scale.
func width_of(id: String) -> float:
	var d: Array = Props.PROPS[id]
	return d[1].size.x / T * _auto_scale(id, d, d[2])


## Lines buildings up side by side (bases aligned at bottom_y).
func pack_row(ids: Array, x_start: float, x_end: float, bottom_y: float, gap := 0.0) -> void:
	var x := x_start
	var i := 0
	while x < x_end:
		var id: String = ids[i % ids.size()]
		var w := width_of(id)
		p(id, x + w / 2.0, bottom_y, {"flip": i % 4 == 3})
		x += w + gap
		i += 1


## Stacks objects in a column (east/west map edges).
func stack_col(ids: Array, x: float, y_start: float, y_end: float, step: float) -> void:
	var y := y_start
	var i := 0
	while y <= y_end:
		p(ids[i % ids.size()], x, y, {"flip": i % 3 == 1})
		y += step
		i += 1


## Street lamp. on: 0 = off, 1 = on, 2 = flickering.
func lamp(id: String, x: float, y: float, on := 1, color := C_SODIUM) -> void:
	p(id, x, y)
	if on == 0:
		return
	var l := grid_light(x, y + 0.2, color, 4.2 + _h01(int(x * 7), int(y * 3)) * 1.2, 0.85)
	if on == 2:
		_set_light_mode(l, 3)


func grid_light(x: float, y: float, color: Color, radius: float, energy: float) -> PointLight2D:
	var fixture := light(x, y, color, radius, energy)
	fixture.add_to_group(&"grid_lights", true)
	return fixture


func light(x: float, y: float, color: Color, radius: float, energy: float, parent: Node = null) -> PointLight2D:
	if parent == null:
		parent = lights
	var l := _make_light(color, radius, energy)
	l.position = Vector2(x * T, y * T)
	l.name = _unique(parent, "Light")
	_own(parent, l)
	return l


## Fire: flickering light + embers + smoke.
func fire(x: float, y: float, size := 1.0) -> void:
	var l := light(x, y, C_FIRE, 3.6 * size, 1.4)
	_set_light_mode(l, 1, 0.22, 1.0)
	var g := Node2D.new()
	g.name = _unique(fx, "Fire")
	g.position = Vector2(x * T, y * T)
	_own(fx, g)
	_own(g, _embers(size))
	_own(g, _smoke(size))


## Siren: two lights (red and blue) blinking alternately.
func siren(x: float, y: float) -> void:
	var a := light(x - 0.4, y, Color(1.0, 0.12, 0.1), 2.6, 1.3)
	_set_light_mode(a, 4, 0.0, 1.6, 0.0)
	var b := light(x + 0.4, y, Color(0.15, 0.35, 1.0), 2.6, 1.4)
	_set_light_mode(b, 4, 0.0, 1.6, 0.5)


func perk(id: String, title: String, x: float, y: float) -> void:
	var n := perk_scene.instantiate()
	n.name = "Perk_" + id.capitalize().replace(" ", "")
	n.position = Vector2(x * T, y * T).round()
	n.set(&"spot_id", StringName("perk_" + id))
	n.set(&"display_name", title)
	n.set(&"glow_color", PERK_COLORS[id])
	perks_node.add_child(n)
	n.owner = city
	_poi_positions.append(Vector2(x, y))


func box_spawn(id: String, title: String, x: float, y: float, initial := false) -> void:
	var n := box_scene.instantiate()
	n.name = "Box_" + id.capitalize().replace(" ", "")
	n.position = Vector2(x * T, y * T).round()
	n.set(&"spot_id", StringName("box_" + id))
	n.set(&"display_name", title)
	n.set(&"is_initial_spawn", initial)
	boxes_node.add_child(n)
	n.owner = city
	_poi_positions.append(Vector2(x, y))


func decal(id: String, x: float, y: float, s := -1.0, flip := false) -> void:
	var o := {"kind": "D", "flip": flip}
	if s > 0.0:
		o["s"] = s
	p(id, x, y, o)


func _near_poi(x: float, y: float, dist: float) -> bool:
	if FACTORY_POWER_CLEARANCE.grow(dist).has_point(Vector2(x, y)):
		return true
	if WEAPON_UPGRADE_CLEARANCE.grow(dist).has_point(Vector2(x, y)):
		return true
	for q in _poi_positions:
		if q.distance_to(Vector2(x, y)) < dist:
			return true
	return false


# ---------------------------------------------------------------------------
# LAYOUT
# ---------------------------------------------------------------------------

func _layout() -> void:
	# POIs come first: the automatic sidewalk furniture avoids them.
	var parts := GeneratorPartsScene.instantiate()
	_own(world, parts)
	for pickup: Node2D in parts.get_children():
		_poi_positions.append(pickup.position / T)
	_district_residential()
	_district_apartments()
	_district_plaza()
	_district_school()
	_district_gas_station()
	_district_industrial()
	_district_hospital()
	_district_camp()
	_district_military()
	_rims()
	_streets()
	_street_furniture()
	_scatter_details()


func _rims() -> void:
	group("Buildings/NorthRim")
	pack_row([
		"bld_office_blue", "apt_ivy_brick", "bld_office_tan", "apt_beige", "bld_dark_tower",
		"apt_long", "bld_office_glass", "apt_ivy_brick2", "bld_tower_ruin", "apt_pale",
		"bld_ivy_tower", "apt_blue_balc", "bld_blue_tower", "office_big", "apt_green2",
		"bld_green_tall", "bld_pink", "apt_pale_ruin", "office_green", "bld_ruin_tall",
		"apt_hole", "bld_slate", "bld_brown", "apt_blue2", "bld_holes", "ruin_frame",
		"apt_blue3", "bld_collapse", "bld_ivy_apt", "apt_balcony", "green_tower"],
		-0.5, MAP_W + 0.5, NORTH_EDGE)

	group("Buildings/SouthRim")
	pack_row([
		"storefronts", "house_big", "brick_bld", "store_ruin", "bld_blue_shop",
		"workshop", "bld_green_shop", "brick_ruin_double", "bld_garage", "warehouse_garage",
		"shop_ruin", "house_orange_roof", "bld_brick_ruin", "shanty", "ruin_house_b",
		"bld_green_low", "warehouse_open", "barn_red", "house_watertower", "bld_small_pair",
		"hosp_wing", "workshop", "storefronts"], -0.5, MAP_W + 0.5, SOUTH_EDGE)

	group("Props/Edges")
	# Makeshift barricades closing off the sides of the city.
	var west := ["concrete_block", "sandbag_a", "car_wreck_blue", "rubble_h", "barrels_blue",
		"tree_g", "crates_a", "rubble_j", "dumpster_rust", "car_flip", "sandbag_a", "tree_d"]
	var east := ["sandbag_a", "concrete_block", "rubble_i", "car_flip", "barrels_mix",
		"tree_h", "crates_b", "dumpster_rust2", "rubble_h", "car_wreck_blue", "tree_e", "sandbag_a"]
	stack_col(west, 1.0, 11.0, SOUTH_EDGE - 1.0, 1.7)
	stack_col(east, 119.0, 11.0, SOUTH_EDGE - 1.0, 1.7)


func _streets() -> void:
	group("Props/Streets")
	# --- North Street (y 12-15) ---
	p("car_taxi", 10.0, 15.5)
	p("car_blue6", 36.0, 13.4, {"flip": true})
	p("truck_mil_green", 47.0, 14.9)            # blocks half the street
	p("car_wreck5", 64.0, 13.3)
	p("car_olive2", 76.0, 15.5, {"flip": true})
	p("pickup_rust", 101.0, 15.3)
	p("car_yellow3", 112.0, 13.3, {"flip": true})
	p("barbed_d", 2.6, 13.6)
	p("sandbag_c", 2.8, 15.8)
	p("barbed_d", 117.4, 13.6)
	p("sandbag_c", 117.2, 15.8)

	# --- Avenue (y 42-49) ---
	p("sandbags_pile", 3.4, 44.4)               # west barricade
	p("concrete_block", 2.6, 47.0)
	p("barbed_d", 3.2, 49.6)
	p("car_blue", 8.6, 44.2)
	p("ambulance", 15.2, 49.0, {"s": 1.0})
	siren(14.6, 47.2)
	p("car_red", 20.2, 45.6, {"flip": true})
	p("truck_covered2", 37.0, 45.8)
	p("car_teal", 42.0, 48.8, {"flip": true})
	p("tank_wrecks", 50.0, 49.3)
	fire(49.0, 48.4, 0.8)
	p("heli_b", 69.0, 47.8)                     # helicopter shot down in the middle of the avenue
	decal("crater_big", 69.6, 48.8, 2.0)
	fire(67.8, 45.8, 1.5)
	p("debris_metal", 76.4, 47.0)
	p("tanker_gray", 83.0, 45.0)
	p("car_wreck4", 100.4, 48.8)
	p("rv", 108.6, 45.6)
	p("sandbags_pile", 116.6, 44.4)             # east barricade
	p("concrete_block", 117.6, 47.0)
	p("barbed_d", 116.9, 49.6)

	# --- South Street (y 74-77) ---
	p("car_olive", 8.0, 77.6)
	p("car_green2", 33.0, 75.2, {"flip": true})
	p("trailer_a", 43.6, 77.0)
	p("sports_orange", 52.0, 77.5)
	p("car_dark", 72.4, 75.8, {"flip": true})
	p("car_long_olive", 84.0, 77.6)
	p("car_rust3", 104.0, 75.3)
	p("sandbag_c", 2.8, 75.6)
	p("barbed_d", 2.6, 78.0)
	p("sandbag_c", 117.2, 75.6)
	p("barbed_d", 117.4, 78.0)

	# --- West / East Streets / Boulevard ---
	p("car_wreck6", 27.8, 23.0)
	p("car_yellow2", 28.0, 33.4, {"flip": true})
	p("sandbag_b", 27.4, 58.0)
	p("car_green3", 28.2, 66.6)
	p("car_gray2", 91.6, 24.4)
	p("concrete_block", 91.0, 34.6)
	p("car_wreck7", 92.0, 61.6, {"flip": true})
	p("car_blue7", 91.4, 68.6)
	p("car_blue2", 59.2, 56.2)
	p("van_white", 60.6, 66.0, {"flip": true})
	decal("crater_big2", 59.8, 71.2, 1.5)


## Automatic street furniture along the sidewalks: lamps, trees, bins,
## hydrants, benches. Skips intersections and the surroundings of POIs.
func _street_furniture() -> void:
	group("Props/Sidewalks")
	# [base y, start x, end x, x ranges to skip]
	var h_lines := [
		[11.75, 3.0, 117.0, [[23.5, 32.5], [87.5, 96.5]]],
		[16.9, 3.0, 117.0, [[23.5, 32.5], [87.5, 96.5]]],
		[41.75, 3.0, 117.0, [[23.5, 32.5], [87.5, 96.5]]],
		[50.8, 3.0, 117.0, [[23.5, 32.5], [55.5, 64.5], [87.5, 96.5]]],
		[73.75, 3.0, 117.0, [[23.5, 32.5], [55.5, 64.5], [87.5, 96.5]]],
		[78.8, 3.0, 117.0, [[23.5, 32.5], [55.5, 64.5], [87.5, 96.5]]],
	]
	# [x, start y, end y]
	var v_lines := [
		[25.3, 18.5, 71.5], [30.7, 18.5, 71.5],
		[89.3, 18.5, 71.5], [94.7, 18.5, 71.5],
		[57.3, 52.5, 71.5], [62.7, 52.5, 71.5],
	]
	var lamps := ["lamp_a", "lamp_bent", "lamp_c", "lamp_d", "lamp_bent2", "lamp_old", "lamp_e", "lamp_bent3"]
	var trees := ["tree_d", "tree_v", "tree_h", "tree_x", "tree_y", "tree_g", "tree_dead_c", "tree_dead_d"]
	var misc := ["bin_c", "hydrant", "bench_c", "trash_can_b", "bin_a", "trashbags_a", "hydrant", "pole_util_a",
		"bin_green", "barrel_dark", "pole_util_b", "rubble_c"]
	var k := 0
	for line in h_lines:
		var x: float = line[1]
		while x <= line[2]:
			if not _in_ranges(x, line[3]) and not _near_poi(x, line[0], 2.6):
				_furnish(k, x, line[0], lamps, trees, misc)
			x += 5.5
			k += 1
	for line in v_lines:
		var y: float = line[1]
		while y <= line[2]:
			if not _in_ranges(y, [[39.5, 52.5]]) and not _near_poi(line[0], y, 2.6):
				_furnish(k, line[0], y, lamps, trees, misc)
			y += 5.0
			k += 1


func _in_ranges(v: float, ranges: Array) -> bool:
	for r in ranges:
		if v > r[0] and v < r[1]:
			return true
	return false


func _furnish(k: int, x: float, y: float, lamps: Array, trees: Array, misc: Array) -> void:
	match k % 4:
		0, 2:
			var r := _h01(k, int(x * 10 + y))
			var on := 0 if r < 0.18 else (2 if r < 0.33 else 1)
			lamp(lamps[k % lamps.size()], x, y, on)
		1:
			p(trees[k % trees.size()], x, y)
		3:
			p(misc[k % misc.size()], x, y)


## Scattered details: cracks, blood, papers, manholes, small rubble.
func _scatter_details() -> void:
	group("Props/Details")
	var blood := ["blood_a", "blood_b", "blood_c", "blood_d", "blood_e", "blood_f", "blood_g", "blood_h", "blood_i"]
	var floor_bits := ["crater_s", "crater_s2", "paper", "rubble_bits", "paper", "crater_s"]
	# Streets: manholes and cracks.
	var manholes := ["manhole_a", "manhole_b", "manhole_c", "manhole_rust", "manhole_broken"]
	var i := 0
	for y in ROAD_H:
		var x := 6.0 + _h01(y, 1) * 4.0
		while x < MAP_W - 4:
			decal(manholes[i % manholes.size()], x, y + 1.6 + (i % 2) * 1.6)
			x += 13.0 + _h01(i, y) * 6.0
			i += 1
	for n in 140:
		var px := _rng.randf_range(3.0, MAP_W - 3.0)
		var py := _rng.randf_range(11.0, SOUTH_EDGE - 9.0)
		if _near_poi(px, py, 2.0):
			continue
		if n % 3 == 0:
			decal(blood[n % blood.size()], px, py)
		else:
			decal(floor_bits[n % floor_bits.size()], px, py)
	# Small rubble without collision.
	var small := ["rubble_c", "rubble_e", "rubble_f", "rubble_g", "planks_b", "debris_wood", "bricks_d", "stones_b"]
	for n in 40:
		var px := _rng.randf_range(3.0, MAP_W - 3.0)
		var py := _rng.randf_range(11.0, SOUTH_EDGE - 9.0)
		if _near_poi(px, py, 2.5):
			continue
		p(small[n % small.size()], px, py)


func _district_residential() -> void:
	# Residential district (NW): houses to the north, playground in the middle, backyards to the south.
	group("Buildings/Residential")
	p("house_blue", 5.0, 24.5)
	p("house_orange", 11.4, 24.5)
	p("house_green", 18.0, 24.5)
	p("ruin_house_a", 5.2, 39.6)
	p("shack_wood", 19.6, 39.6)
	group("Props/Residential")
	p("fence_wood_b", 3.6, 26.0)
	p("fence_wood_a", 13.0, 26.0)
	p("trash_can_a", 8.2, 25.4)
	p("can_c", 15.4, 25.2)
	p("swingset", 6.2, 30.0)
	p("play_bridge", 12.6, 30.4)
	p("slide", 18.6, 30.2)
	p("seesaw", 5.4, 34.2)
	p("climber", 17.0, 34.4)
	p("bench_a", 9.0, 34.6)
	p("bench_b", 21.6, 33.2)
	p("tree_p", 2.9, 27.8)
	p("tree_yellow", 22.4, 28.8)
	p("tree_r", 9.6, 27.4)
	p("tree_cluster", 12.6, 39.6)
	p("bush_a", 2.8, 33.0)
	p("bush_c", 15.0, 37.0)
	p("bike_a", 21.0, 36.6)
	lamp("lamp_old", 15.0, 27.6, 2)
	lamp("lamp_old", 3.4, 36.2, 1)
	for d in [["grass_dry_a", 3.0, 30.4], ["grass_dry_c", 21.2, 38.4], ["grass_tall", 8.4, 38.0],
			["grass_dry_f", 16.0, 21.4], ["blood_b", 10.6, 32.2], ["grass_patch", 22.0, 21.6]]:
		decal(d[0], d[1], d[2])
	perk("residential", "Perk — Green House Porch", 21.8, 24.9)
	grid_light(21.6, 24.0, Color(1.0, 0.85, 0.6), 2.2, 0.8)   # porch light
	box_spawn("playground", "Mystery Box — Playground", 12.6, 35.2)


func _district_apartments() -> void:
	# Apartment block with crossing alleys (narrow alternate routes).
	group("Buildings/Apartments")
	p("apt_beige", 33.9, 26.0)
	p("apt_blue", 37.4, 26.0)
	p("apt_blue_balc", 44.0, 26.0)
	p("bld_ruin_gray", 35.1, 39.6)
	p("apt_pale2", 43.9, 39.6)
	group("Props/Apartments")
	p("dumpster_green_full", 33.6, 27.6)
	p("trashbags_b", 36.8, 31.6)
	p("barrel_d", 41.6, 31.2)
	p("bins_pair", 44.6, 27.4)
	p("debris_wood2", 39.8, 37.2)
	p("planks_pile", 39.6, 20.2)
	p("bricks_d", 45.2, 31.4)
	var alley := grid_light(40.5, 27.0, C_COLD, 3.0, 0.9)
	_set_light_mode(alley, 3)
	decal("manhole_open", 40.4, 21.4)
	box_spawn("alley", "Mystery Box — Apartment Alley", 40.5, 29.0)


func _district_plaza() -> void:
	# Central Plaza: open area to run in circles, with little cover.
	group("Props/Plaza")
	decal("crater_big2", 59.5, 31.8, 3.0)
	p("fallen_pillar", 59.8, 30.2, {"s": 1.5})   # remains of the monument
	fire(59.6, 29.8, 0.8)
	p("planter_l", 50.2, 21.0, {"m": 1.25})
	p("planter_n", 68.8, 21.0, {"m": 1.25})
	p("planter_m", 50.2, 38.8, {"m": 1.25})
	p("planter_k", 68.8, 38.8, {"m": 1.25})
	p("sandbag_l", 54.0, 27.2)
	p("sandbag_m", 65.2, 27.4)
	p("sandbag_b", 54.6, 35.0)
	p("sandbag_c", 64.6, 34.8)
	p("bench_a", 55.4, 21.2)
	p("bench_b", 63.6, 21.2)
	p("bench_a", 52.4, 31.4)
	p("bench_b", 66.8, 31.6)
	p("tree_huge", 49.4, 30.4)
	p("tree_huge", 69.8, 30.0, {"flip": true})
	p("tank_c", 66.6, 38.6)
	p("rubble_g", 57.0, 24.4)
	p("rubble_f", 62.6, 36.2)
	lamp("lamp_a", 52.6, 24.6)
	lamp("lamp_bent", 66.4, 24.6, 2)
	lamp("lamp_old", 52.6, 36.0)
	lamp("lamp_c", 66.4, 36.2)
	box_spawn("plaza", "Mystery Box — Central Plaza", 59.5, 21.2, true)


func _district_school() -> void:
	# School + basketball court.
	group("Buildings/School")
	p("school_big", 78.5, 27.2)
	group("Props/School")
	decal("court_red", 81.0, 38.4, 3.0)
	for x in [75.4, 77.4, 84.6, 86.6]:
		p("fence_chain_a" if int(x) % 2 == 1 else "fence_chain_b", x, 32.0)
	p("bins_pair", 85.4, 21.4)
	p("bike_a", 84.4, 24.8)
	p("exbike", 86.2, 23.2)
	p("tree_s", 86.8, 27.2)
	p("tree_u", 74.8, 30.4)
	p("bench_a", 76.2, 30.6)
	p("bookshelf", 83.4, 27.6)                   # furniture thrown outside
	p("desk_pc", 85.6, 29.8)
	lamp("lamp_f", 83.0, 31.4, 1, C_COLD)
	perk("court", "Perk — School Court", 87.0, 31.0)


func _district_gas_station() -> void:
	# Gas station + workshop.
	group("Buildings/GasStation")
	p("store_ruin", 101.0, 23.2)
	p("gas_station", 106.6, 32.0, {"s": 2.5, "col": Vector2(92, 26)})
	p("bld_garage", 114.6, 26.2)
	group("Props/GasStation")
	p("tanker_red", 112.0, 38.4)
	p("tanker_yellow", 100.8, 38.8)
	p("car_taxi", 102.2, 31.0)
	p("car_rust", 111.6, 31.2, {"flip": true})
	p("barrel_toxic", 116.4, 30.2)
	p("barrel_rust", 117.1, 30.8)
	p("barrels_mix", 97.6, 34.2)
	p("barrel_wood", 97.8, 26.4)
	p("sign_warn", 96.8, 29.4)
	p("crates_stack", 117.0, 21.6)
	var canopy := grid_light(106.6, 29.0, C_COLD, 4.6, 0.95)
	_set_light_mode(canopy, 3)
	fire(97.8, 26.0, 0.6)
	perk("gas_station", "Perk — Convenience Store", 106.2, 23.5)


func _district_industrial() -> void:
	# Industrial yard + scrapyard (SW).
	group("Buildings/Industrial")
	p("warehouse_blue", 6.4, 60.0)
	p("water_tower", 11.6, 57.0)
	p("factory", 17.9, 59.0)
	group("Props/Industrial")
	p("junk_heap", 4.6, 66.2, {"m": 1.0})
	p("car_flip", 8.4, 64.2)
	p("car_wreck_blue", 8.6, 66.6, {"flip": true})
	# The east half of this dirt yard is a maintained electrical lot.
	# Leave the generator's approach clear instead of filling it with scrap.
	p("bulldozer", 5.6, 71.4)
	p("machine_conveyor", 17.0, 63.8)
	p("crates_a", 22.4, 61.4)
	p("pallets_a", 14.8, 61.2)
	p("fence_tires", 11.8, 71.2)
	p("barrel_rust", 21.6, 64.8)
	p("gears", 10.8, 68.2)
	p("rubble_rebar", 2.8, 61.6, {"m": 0.75})
	for d in [["grass_dry_b", 9.0, 70.4], ["grass_tall2", 13.6, 69.6], ["crater_a", 3.6, 63.6]]:
		decal(d[0], d[1], d[2])
	fire(21.6, 64.4, 0.6)
	var work := grid_light(12.0, 63.0, Color(1.0, 0.85, 0.5), 3.4, 0.8)
	_set_light_mode(work, 1, 0.12, 0.6)
	perk("factory", "Perk — Factory Yard", 12.0, 60.7)
	box_spawn("scrapyard", "Mystery Box — Scrapyard", 12.6, 65.4)
	_factory_power_annex()


func _factory_power_annex() -> void:
	# A dedicated dirt-yard utility bay to the right of the Mystery Box.
	var annex := PowerAnnexScene.instantiate()
	annex.position = (FACTORY_POWER_POSITION * T).round()
	# Editable instance: geometry and collision stay in the companion scene.
	cur.add_child(annex)
	annex.owner = city
	_poi_positions.append(FACTORY_POWER_POSITION)


func _district_hospital() -> void:
	# Hospital: main building with a red cross on the roof, two wings,
	# ambulance bay (west), helipad (center) and field triage (east).
	group("Buildings/Hospital")
	p("hosp_wing", 36.3, 60.6)
	var main := p("hosp_main", 44.0, 62.0)
	p("hosp_wing", 51.7, 60.6, {"flip": true})
	_red_cross(main, Vector2(44.0, 53.5), 1.1)
	light(44.0, 53.6, Color(1.0, 0.2, 0.2), 3.0, 1.0)

	group("Props/Hospital")
	# Ambulance bay.
	p("ambulance", 36.2, 65.6, {"s": 1.0})
	siren(35.6, 63.9)
	p("ambulance", 36.6, 70.2, {"s": 1.0, "flip": true})
	p("gurney", 39.6, 63.4)
	p("bed_e", 32.8, 63.6)
	p("barrel_g2", 33.0, 67.6)
	p("barrel_gray", 33.6, 68.2)
	# Main entrance.
	p("sandbag_c", 46.8, 63.8)
	var door := light(44.0, 62.8, C_COLD, 3.0, 0.9)
	_set_light_mode(door, 3)
	# Open helipad: free space for combat.
	_helipad(Vector2(44.0, 67.2), 2.6)
	# Field triage.
	p("bed_c", 49.0, 63.0)
	p("bed_d", 50.6, 63.0)
	p("bed_e", 52.2, 63.0)
	p("gurney", 53.6, 63.0)
	p("locker", 55.0, 63.4)
	p("drawers", 55.4, 64.8)
	p("tent_big", 51.6, 65.6, {"s": 1.0})
	p("tarp_blue", 49.6, 71.2, {"m": 1.25})
	p("tarp_red", 53.6, 71.2, {"m": 1.25})
	p("crates_mil", 55.0, 66.8)
	p("crates_stack", 54.8, 68.4)
	p("barrel_g2", 48.2, 67.0)
	p("sink", 47.6, 64.6)
	# Containment barrier at the exit to South Street.
	p("concrete_block", 40.6, 71.8)
	p("concrete_block", 47.4, 71.8)
	for d in [["blood_e", 42.0, 64.6], ["blood_a", 38.8, 66.8], ["paper", 46.2, 69.6],
			["blood_i", 50.8, 67.4], ["paper", 34.8, 62.4]]:
		decal(d[0], d[1], d[2])
	light(51.6, 64.6, Color(1.0, 0.85, 0.65), 2.4, 0.8)
	perk("hospital", "Perk — Hospital Entrance", 41.3, 62.8)
	box_spawn("hospital", "Mystery Box — Hospital Triage", 51.6, 67.6)


## Red cross painted on the building (child of the sprite so it draws with it).
func _red_cross(building: Sprite2D, at_tiles: Vector2, size_tiles: float) -> void:
	var holder := Node2D.new()
	holder.name = "RedCrossSign"
	holder.position = (at_tiles * T - building.position) / building.scale
	_own(building, holder)
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var u := size_tiles * T / building.scale.x
	var bg := Polygon2D.new()
	bg.name = "Panel"
	bg.polygon = _rect_poly(Vector2(-u * 0.62, -u * 0.62), Vector2(u * 1.24, u * 1.24))
	bg.color = Color(0.86, 0.86, 0.82)
	_own(holder, bg)
	var a := Polygon2D.new()
	a.name = "CrossV"
	a.polygon = _rect_poly(Vector2(-u * 0.17, -u * 0.5), Vector2(u * 0.34, u))
	a.color = Color(0.95, 0.12, 0.1)
	a.material = mat
	_own(holder, a)
	var b := Polygon2D.new()
	b.name = "CrossH"
	b.polygon = _rect_poly(Vector2(-u * 0.5, -u * 0.17), Vector2(u, u * 0.34))
	b.color = Color(0.95, 0.12, 0.1)
	b.material = mat
	_own(holder, b)


## Helipad drawn on the ground (circle + "H").
func _helipad(center_tiles: Vector2, radius_tiles: float) -> void:
	var holder := Node2D.new()
	holder.name = _unique(decals, "Helipad")
	holder.position = center_tiles * T
	_own(decals, holder)
	var r := radius_tiles * T
	var pad := Polygon2D.new()
	pad.name = "Pad"
	var pts := PackedVector2Array()
	for i in 40:
		pts.append(Vector2.from_angle(TAU * i / 40.0) * r * Vector2(1, 0.62))
	pad.polygon = pts
	pad.color = Color(0.42, 0.43, 0.45, 0.9)
	_own(holder, pad)
	var ring := Line2D.new()
	ring.name = "Ring"
	var rp := PackedVector2Array()
	for i in 40:
		rp.append(Vector2.from_angle(TAU * i / 40.0) * (r - 10) * Vector2(1, 0.62))
	ring.points = rp
	ring.closed = true
	ring.width = 5.0
	ring.default_color = Color(0.85, 0.78, 0.3, 0.85)
	_own(holder, ring)
	var hcol := Color(0.9, 0.9, 0.86, 0.9)
	var h := r * 0.32
	for part in [[Vector2(-h, -h * 0.7), Vector2(h * 0.35, h * 1.4)],
			[Vector2(h * 0.65, -h * 0.7), Vector2(h * 0.35, h * 1.4)],
			[Vector2(-h * 0.65, -h * 0.12), Vector2(h * 1.3, h * 0.24)]]:
		var poly := Polygon2D.new()
		poly.name = _unique(holder, "H")
		poly.polygon = _rect_poly(part[0], part[1])
		poly.color = hcol
		_own(holder, poly)


func _rect_poly(pos: Vector2, size: Vector2) -> PackedVector2Array:
	return PackedVector2Array([pos, pos + Vector2(size.x, 0), pos + size, pos + Vector2(0, size.y)])


func _district_camp() -> void:
	# Abandoned survivor camp, with a campfire and a vegetable garden.
	group("Buildings/Camp")
	p("shack_tin", 68.4, 71.2)
	p("shack_wood2", 77.0, 71.2)
	p("hut", 85.0, 71.2)
	p("water_tank_small", 87.0, 61.6)
	group("Props/Camp")
	p("fence_wood_c", 68.0, 52.8)
	p("fence_wood_c", 83.8, 52.8)
	p("tent_green", 66.6, 58.2)
	p("tent_orange", 69.8, 57.8)
	p("tarp", 74.4, 56.8)
	p("tent_yellow", 79.4, 57.0)
	p("tent_cream", 84.4, 57.8)
	p("tent_gray", 84.8, 63.0)
	p("planks_a", 76.0, 63.4)
	p("bench_c", 74.0, 63.0)
	p("bench_c", 78.2, 64.4)
	p("lumber_c", 71.8, 63.6)
	p("crates_e", 70.0, 65.0)
	p("bones2", 79.8, 61.6)
	p("planter_f", 80.6, 66.2)
	p("planter_g", 82.6, 66.2)
	p("barrels_pair", 86.6, 67.0)
	p("can_d", 73.6, 68.8)
	p("sandbags_pile", 65.8, 62.4)
	for d in [["grass_dry_c", 65.4, 66.6], ["grass_tall", 81.0, 54.6], ["blood_f", 72.4, 66.6],
			["grass_dry_a", 86.0, 69.0]]:
		decal(d[0], d[1], d[2])
	fire(76.0, 63.0, 1.0)
	box_spawn("camp", "Mystery Box — Survivor Camp", 80.8, 68.8)


func _district_military() -> void:
	# Fortified military checkpoint.
	group("Buildings/Military")
	p("bunker", 106.4, 60.0)
	p("watchtower", 116.0, 63.0)
	group("Props/Military")
	for x in [97.6, 99.5, 101.4, 111.6, 113.5, 115.4]:
		p("sandbag_l" if int(x) % 2 == 1 else "sandbag_m", x, 53.0)
	p("sign_warn", 103.0, 53.3)
	p("sign_stop", 110.2, 53.3)
	p("barbed_b", 96.9, 59.6)
	p("barbed_c", 96.9, 66.8)
	p("tank_a", 99.8, 63.8)
	p("humvee_a", 106.4, 64.6, {"flip": true})
	p("humvee_b", 111.0, 70.8)
	p("mil_truck_canvas", 102.0, 71.0)
	p("crates_d", 113.4, 66.2)
	p("crates_b", 99.0, 59.7)
	var upgrade := WeaponUpgradeScene.instantiate()
	upgrade.position = (WEAPON_UPGRADE_POSITION * T).round()
	cur.add_child(upgrade)
	upgrade.owner = city
	_poi_positions.append(WEAPON_UPGRADE_POSITION)
	p("crates_mil", 112.6, 60.4)
	p("tent_green_low", 114.6, 70.8)
	p("barrels_pair", 108.8, 71.0)
	decal("crater_b", 104.0, 67.6)
	var alarm := grid_light(106.4, 55.0, Color(1.0, 0.15, 0.1), 3.2, 1.2)
	_set_light_mode(alarm, 2, 0.7, 1.4)
	# Tower searchlight sweeping the yard.
	var spot := grid_light(109.0, 64.0, C_COLD, 3.0, 1.1)
	_set_light_mode(spot, 5, 0.0, 1.0)
	spot.set(&"sweep_radius", Vector2(6.0 * T, 3.5 * T))
	perk("military", "Perk — Checkpoint Bunker", 110.6, 60.5)
	box_spawn("military", "Mystery Box — Checkpoint Yard", 106.4, 67.8)


# ---------------------------------------------------------------------------
# Bounds, atmosphere and markers
# ---------------------------------------------------------------------------

func _add_bounds() -> void:
	var body := StaticBody2D.new()
	body.name = "MapBounds"
	_own(city, body)
	var rects := [
		Rect2(-4, -4, MAP_W + 8, NORTH_EDGE + 3.9),   # north (behind the buildings)
		Rect2(-4, SOUTH_EDGE - 0.4, MAP_W + 8, 8),    # south
		Rect2(-4, -4, 5.2, MAP_H + 8),                # west
		Rect2(MAP_W - 1.2, -4, 5.2, MAP_H + 8),       # east
	]
	for i in rects.size():
		var r: Rect2 = rects[i]
		var cs := CollisionShape2D.new()
		cs.name = "Edge%d" % i
		var rs := RectangleShape2D.new()
		rs.size = r.size * T
		cs.shape = rs
		cs.position = (r.position + r.size / 2.0) * T
		_own(body, cs)


func _add_atmosphere() -> void:
	# World-space fog, above the props.
	var fog := ColorRect.new()
	fog.name = "Fog"
	fog.position = Vector2(-4 * T, -6 * T)
	fog.size = Vector2((MAP_W + 8) * T, (MAP_H + 10) * T)
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog.z_index = 20
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/fog.gdshader")
	mat.set_shader_parameter(&"noise_a", _noise_tex(11, 0.012))
	mat.set_shader_parameter(&"noise_b", _noise_tex(29, 0.02))
	mat.set_shader_parameter(&"world_size", fog.size)
	fog.material = mat
	_own(fx, fog)

	# Ash falling over the whole city.
	var ash := GPUParticles2D.new()
	ash.name = "Ash"
	ash.position = Vector2(MAP_W, MAP_H) * T / 2.0
	ash.amount = 1600
	ash.lifetime = 14.0
	ash.preprocess = 14.0
	ash.z_index = 21
	ash.visibility_rect = Rect2(-MAP_W * T * 0.6, -MAP_H * T * 0.6, MAP_W * T * 1.2, MAP_H * T * 1.2)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(MAP_W * T * 0.55, MAP_H * T * 0.55, 0)
	pm.direction = Vector3(0.4, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 8.0
	pm.initial_velocity_max = 22.0
	pm.gravity = Vector3(3, 5, 0)
	pm.scale_min = 1.5
	pm.scale_max = 3.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 2.0
	pm.turbulence_noise_scale = 6.0
	pm.color = Color(0.78, 0.76, 0.74, 0.55)
	pm.color_ramp = _fade_ramp(Color(1, 1, 1, 1))
	ash.process_material = pm
	_own(fx, ash)

	_add_edge_fog()
	_add_wind_debris()
	_add_burning_skyline()
	_add_window_lights()
	_add_lamp_dust()

	# Distant lightning.
	var lightning := Node.new()
	lightning.name = "Lightning"
	lightning.set_script(load("res://scripts/maps/lightning.gd"))
	_own(fx, lightning)
	lightning.set(&"night_tint_path", NodePath("../../NightTint"))

	# Vignette + grain (screen space).
	var layer := CanvasLayer.new()
	layer.name = "ScreenOverlay"
	layer.layer = 5
	_own(city, layer)
	var vig := ColorRect.new()
	vig.name = "Vignette"
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = load("res://assets/shaders/vignette.gdshader")
	vig.material = vm
	_own(layer, vig)


func _add_markers() -> void:
	var spawn := Marker2D.new()
	spawn.name = "PlayerSpawn"
	spawn.position = Vector2(59.5, 35.6) * T
	spawn.add_to_group(&"player_spawn", true)
	_own(markers, spawn)
	# Camera limits (visible map area).
	var tl := Marker2D.new()
	tl.name = "CameraLimitTopLeft"
	tl.position = Vector2(0, 0)
	_own(markers, tl)
	var br := Marker2D.new()
	br.name = "CameraLimitBottomRight"
	br.position = Vector2(MAP_W, SOUTH_EDGE) * T
	_own(markers, br)
	# Center of each region (reference for level design).
	var regions := _node(markers, "Regions")
	for r in [
			["Residential", 12, 30], ["Apartments", 40, 29], ["CentralPlaza", 59.5, 29],
			["School", 81, 29], ["GasStation", 106, 29], ["Industrial", 12, 62],
			["Hospital", 44, 66], ["Camp", 76, 62], ["Military", 106, 64],
			["Avenue", 60, 46], ["NorthStreet", 60, 14], ["SouthStreet", 60, 76]]:
		var mk := Marker2D.new()
		mk.name = r[0]
		mk.position = Vector2(r[1], r[2]) * T
		_own(regions, mk)
	# Spots where hordes may appear in the future (markers only):
	# street ends at the barricades and open manholes.
	var zs := _node(markers, "ZombieSpawns")
	var spots := [
		["NorthStreet_W", 2.0, 14.0], ["NorthStreet_E", 118.0, 14.0],
		["Avenue_W1", 2.0, 44.0], ["Avenue_W2", 2.0, 48.0],
		["Avenue_E1", 118.0, 44.0], ["Avenue_E2", 118.0, 48.0],
		["SouthStreet_W", 2.0, 76.0], ["SouthStreet_E", 118.0, 76.0],
		["Manhole_Alley", 40.4, 21.4], ["Manhole_WestStreet", 27.8, 52.8],
		["Manhole_EastStreet", 91.8, 38.4], ["Manhole_Boulevard", 59.8, 74.8],
		["Manhole_NorthStreet", 84.0, 13.8], ["Manhole_SouthStreet", 22.0, 76.6],
	]
	for s in spots:
		var mk := Marker2D.new()
		mk.name = s[0]
		mk.position = Vector2(s[1], s[2]) * T
		mk.add_to_group(&"zombie_spawns", true)
		_own(zs, mk)
		if String(s[0]).begins_with("Manhole"):
			decal("manhole_open", s[1], s[2] + 0.4)


# ---------------------------------------------------------------------------
# Particles
# ---------------------------------------------------------------------------

func _fade_ramp(c: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 0.8, 1.0])
	g.colors = PackedColorArray([Color(c, 0), c, c, Color(c, 0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## Dense fog at the edges: the city seems to continue beyond the barricades.
func _add_edge_fog() -> void:
	var r := ColorRect.new()
	r.name = "EdgeFog"
	r.position = Vector2(-6 * T, -6 * T)
	r.size = Vector2((MAP_W + 12) * T, (SOUTH_EDGE + 12) * T)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.z_index = 19
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/edge_fog.gdshader")
	m.set_shader_parameter(&"world_size", r.size)
	# Playable area relative to the rectangle: x from 2 to 118, y from 6 to SOUTH_EDGE-2.
	m.set_shader_parameter(&"play_rect", Vector4(8 * T, 12 * T, (MAP_W - 4) * T, (SOUTH_EDGE - 8) * T))
	m.set_shader_parameter(&"falloff", 6.0 * T)
	m.set_shader_parameter(&"noise", _noise_tex(57, 0.01))
	r.material = m
	_own(fx, r)


## Papers and dry leaves carried by the wind.
func _add_wind_debris() -> void:
	var g := GPUParticles2D.new()
	g.name = "WindDebris"
	g.position = Vector2(MAP_W, SOUTH_EDGE) * T / 2.0
	g.amount = 140
	g.lifetime = 10.0
	g.preprocess = 10.0
	g.z_index = 14
	g.visibility_rect = Rect2(-MAP_W * T * 0.6, -SOUTH_EDGE * T * 0.6, MAP_W * T * 1.2, SOUTH_EDGE * T * 1.2)
	var img := Image.create(4, 3, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1))
	g.texture = ImageTexture.create_from_image(img)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(MAP_W * T * 0.55, SOUTH_EDGE * T * 0.5, 0)
	pm.direction = Vector3(1, 0.15, 0)
	pm.spread = 20.0
	pm.initial_velocity_min = 40.0
	pm.initial_velocity_max = 110.0
	pm.gravity = Vector3(0, 0, 0)
	pm.angular_velocity_min = -240.0
	pm.angular_velocity_max = 240.0
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.scale_min = 0.8
	pm.scale_max = 1.6
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 6.0
	pm.turbulence_noise_scale = 3.0
	var cg := Gradient.new()
	cg.colors = PackedColorArray([Color(0.82, 0.78, 0.66), Color(0.55, 0.45, 0.3)])
	var gt := GradientTexture1D.new()
	gt.gradient = cg
	pm.color_initial_ramp = gt
	pm.color_ramp = _fade_ramp(Color(1, 1, 1, 0.85))
	g.process_material = pm
	_own(fx, g)


## Fires on the rim buildings: orange glow + tall smoke columns, giving
## the feeling of a city burning in the background.
func _add_burning_skyline() -> void:
	var spots := [
		[9.0, 4.0], [33.0, 5.0], [61.0, 3.5], [84.0, 4.5], [109.0, 5.0],
		[17.0, 84.0], [52.0, 83.5], [97.0, 84.0],
	]
	for s in spots:
		var g := Node2D.new()
		g.name = _unique(fx, "SkylineFire")
		g.position = Vector2(s[0], s[1]) * T
		g.z_index = 18
		_own(fx, g)
		var l := light(s[0], s[1], C_FIRE, 5.0, 1.3)
		_set_light_mode(l, 1, 0.25, 0.7)
		_own(g, _embers(1.6))
		var smoke := _smoke(3.2)
		smoke.amount = 26
		smoke.lifetime = 9.0
		smoke.preprocess = 9.0
		smoke.visibility_rect = Rect2(-700, -1400, 1400, 1500)
		(smoke.process_material as ParticleProcessMaterial).initial_velocity_min = 30.0
		(smoke.process_material as ParticleProcessMaterial).initial_velocity_max = 55.0
		_own(g, smoke)


## A few lit windows (dim, warm, some flickering) in the rim buildings:
## hidden survivors.
func _add_window_lights() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var n := 0
	while n < 16:
		var x := rng.randf_range(3.0, MAP_W - 3.0)
		var north := rng.randf() < 0.55
		var y := rng.randf_range(2.5, 7.5) if north else rng.randf_range(81.5, 85.5)
		var col := Color(1.0, 0.78, 0.45) if rng.randf() < 0.7 else Color(0.6, 0.85, 1.0)
		var l := light(x, y, col, rng.randf_range(0.9, 1.5), rng.randf_range(0.9, 1.4))
		_set_light_mode(l, 1 if rng.randf() < 0.5 else 3, 0.15, 0.4)
		n += 1


## Dust floating in the light of some street lamps.
func _add_lamp_dust() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	var lamps: Array[Vector2] = [
		Vector2(52.6, 24.4), Vector2(66.4, 36.0), Vector2(15.0, 27.4), Vector2(83.0, 31.2),
		Vector2(40.5, 27.0), Vector2(106.6, 29.0), Vector2(44.0, 62.6), Vector2(12.0, 63.0),
	]
	for p in lamps:
		var d := GPUParticles2D.new()
		d.name = _unique(fx, "LampDust")
		d.position = p * T + Vector2(0, -20)
		d.amount = 18
		d.lifetime = 4.0
		d.preprocess = 4.0
		d.z_index = 13
		d.visibility_rect = Rect2(-150, -150, 300, 300)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		d.material = mat
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 80.0
		pm.direction = Vector3(0, -1, 0)
		pm.spread = 180.0
		pm.initial_velocity_min = 2.0
		pm.initial_velocity_max = 8.0
		pm.gravity = Vector3(0, 0, 0)
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.5
		pm.scale_min = 1.0
		pm.scale_max = 2.0
		pm.color = Color(1.0, 0.9, 0.7, 0.35)
		pm.color_ramp = _fade_ramp(Color(1, 1, 1, 1))
		d.process_material = pm
		_own(fx, d)


func _embers(size: float) -> GPUParticles2D:
	var e := GPUParticles2D.new()
	e.name = "Embers"
	e.amount = int(26 * size)
	e.lifetime = 1.8
	e.preprocess = 2.0
	e.z_index = 15
	e.visibility_rect = Rect2(-120, -260, 240, 300)
	var um := CanvasItemMaterial.new()
	um.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	um.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	e.material = um
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 14.0 * size
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 28.0
	pm.initial_velocity_min = 25.0
	pm.initial_velocity_max = 60.0
	pm.gravity = Vector3(6, -12, 0)
	pm.scale_min = 1.5
	pm.scale_max = 2.5
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 3.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	g.colors = PackedColorArray([Color(1, 0.9, 0.5, 1), Color(1, 0.45, 0.1, 0.9), Color(0.6, 0.1, 0.0, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	e.process_material = pm
	return e


func _smoke(size: float) -> GPUParticles2D:
	var s := GPUParticles2D.new()
	s.name = "Smoke"
	s.amount = int(16 * size)
	s.lifetime = 5.0
	s.preprocess = 5.0
	s.z_index = 16
	s.texture = light_tex
	s.visibility_rect = Rect2(-300, -600, 600, 700)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 10.0 * size
	pm.direction = Vector3(0.25, -1, 0)
	pm.spread = 12.0
	pm.initial_velocity_min = 14.0
	pm.initial_velocity_max = 26.0
	pm.gravity = Vector3(5, -2, 0)
	pm.scale_min = 0.12 * size
	pm.scale_max = 0.22 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.6))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	pm.color = Color(0.12, 0.12, 0.13, 0.42)
	pm.color_ramp = _fade_ramp(Color(1, 1, 1, 1))
	s.process_material = pm
	return s


func _noise_tex(seed_value: int, freq: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = 512
	t.height = 512
	t.seamless = true
	return t


# ---------------------------------------------------------------------------
# Utilities
# ---------------------------------------------------------------------------

func _tex(sheet: String) -> Texture2D:
	if not _tex_cache.has(sheet):
		_tex_cache[sheet] = load(Props.sheet_path(sheet))
	return _tex_cache[sheet]


# ---------------------------------------------------------------------------
# Shadows: the assets come with shadows painted in light gray (~#a0-#ad),
# which look almost white at night. We generate a copy of each prop sheet
# with those shadows converted into dark translucent shadows.
#
# How to tell a shadow from a gray part (e.g. a silver car): in pixel art the
# OBJECT has a dark outline and the SHADOW does not: it touches the
# transparent background directly. So only neutral gray reachable from the
# transparent area without crossing an outline becomes shadow.
# ---------------------------------------------------------------------------

const SHADOW_COLOR := Color(0.03, 0.03, 0.06, 0.5)
var _prop_tex_cache := {}


func _prop_tex(sheet: String) -> Texture2D:
	if _prop_tex_cache.has(sheet):
		return _prop_tex_cache[sheet]
	var path := "res://assets/maps/generated/props_%s.res" % sheet.to_lower()
	var img := Image.load_from_file(ProjectSettings.globalize_path(Props.sheet_path(sheet)))
	img.convert(Image.FORMAT_RGBA8)
	var n := 0
	# Only props that are not buildings or decals; each one is processed inside
	# its own rectangle.
	for id in Props.PROPS:
		var d: Array = Props.PROPS[id]
		if d[0] != sheet or d[2] in ["B", "D"]:
			continue
		n += _fix_baked_shadows(img, Rect2i(d[1]))
	_save(ImageTexture.create_from_image(img), path)
	_prop_tex_cache[sheet] = load(path)
	if n > 0:
		print("Shadows fixed in %s: %d px" % [sheet, n])
	return _prop_tex_cache[sheet]


func _is_shadow_px(c: Color) -> bool:
	return c.a > 0.5 and c.s < 0.09 and c.v > 0.54 and c.v < 0.76


## Converts the painted shadows inside 'rect'. A gray blob is only treated
## as a shadow if it touches the transparent background, sits in the lower
## part of the object (center below 55% of the height) and is flat (height up
## to 45% of the object). This keeps the object's own gray / white parts intact.
func _fix_baked_shadows(img: Image, rect: Rect2i) -> int:
	var W := rect.size.x
	var H := rect.size.y
	var o := rect.position
	var seen := PackedByteArray()
	seen.resize(W * H)
	var changed := 0
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for y in H:
		for x in W:
			if seen[y * W + x] == 1 or not _is_shadow_px(img.get_pixelv(o + Vector2i(x, y))):
				continue
			# Connected component of shadow gray.
			var comp: Array[Vector2i] = []
			var stack: Array[Vector2i] = [Vector2i(x, y)]
			seen[y * W + x] = 1
			var touches_bg := false
			var min_y := y
			var max_y := y
			var sum_y := 0
			while not stack.is_empty():
				var p: Vector2i = stack.pop_back()
				comp.append(p)
				sum_y += p.y
				min_y = mini(min_y, p.y)
				max_y = maxi(max_y, p.y)
				for dd in dirs:
					var q: Vector2i = p + dd
					if q.x < 0 or q.y < 0 or q.x >= W or q.y >= H:
						touches_bg = true
						continue
					var c := img.get_pixelv(o + q)
					if c.a < 0.1:
						touches_bg = true
						continue
					var k := q.y * W + q.x
					if seen[k] == 0 and _is_shadow_px(c):
						seen[k] = 1
						stack.append(q)
			var cy := float(sum_y) / comp.size()
			var flat := (max_y - min_y + 1) <= H * 0.45
			if touches_bg and flat and cy >= H * 0.55 and comp.size() >= 6:
				for p in comp:
					var v := img.get_pixelv(o + p).v
					img.set_pixelv(o + p, Color(SHADOW_COLOR, SHADOW_COLOR.a * clampf(1.25 - (v - 0.55) * 1.5, 0.75, 1.15)))
				changed += comp.size()
	return changed



func _node(parent: Node, n: String, y_sort := false) -> Node2D:
	var node := Node2D.new()
	node.name = n
	node.y_sort_enabled = y_sort
	_own(parent, node)
	return node


func _own(parent: Node, child: Node, owner_node: Node = null) -> void:
	parent.add_child(child)
	child.owner = owner_node if owner_node != null else city


func _unique(parent: Node, base: String) -> String:
	var key := str(parent.get_instance_id()) + base
	var i: int = _names.get(key, 0) + 1
	_names[key] = i
	return "%s_%02d" % [base, i]


func _save(res: Resource, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var err := ResourceSaver.save(res, path)
	if err != OK:
		push_error("Failed to save %s (%d)" % [path, err])


func _save_scene(node: Node, path: String) -> void:
	var ps := PackedScene.new()
	var err := ps.pack(node)
	if err != OK:
		push_error("Failed to pack %s (%d)" % [path, err])
		return
	_save(ps, path)
