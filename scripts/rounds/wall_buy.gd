class_name WallBuy
extends Node2D
## A weapon chalked on a building wall (the CoD Zombies "wall buy"). Walk up
## to it and press F: buys the weapon for its price, or, when the player
## already carries it, refills its ammo for half the price.
##
## Placed by place() on a building facade (MapData.wall_buys). It is a child
## of the building sprite, so it is drawn on the wall and sorted with it.

const CHALK_SHADER := preload("res://assets/shaders/chalk.gdshader")
## Default height of the drawing above the bottom of the building sprite, and
## where the player stands to use it (below the building), in world px.
const HEIGHT := 30.0
const FOOT := 18.0
const RADIUS := 60.0

var weapon := 0
var price := 500

var _chalk: Sprite2D
var _mat: ShaderMaterial
var _draw_scale := 0.0
var _foot := Vector2.ZERO
var _glow := 0.0
var _flash := 0.0


## Chalks a weapon on a building: at = 0 (left edge) .. 1 (right edge) of the
## sprite, up = height above its bottom (world px), size = drawing size factor.
static func place(building: Sprite2D, weapon_index: int, at: float, cost: int,
		up: float = HEIGHT, size: float = 1.0) -> WallBuy:
	var w := WallBuy.new()
	w.weapon = weapon_index
	w.price = cost
	w._draw_scale = draw_scale_of(WeaponCatalog.get_weapon(weapon_index)) * size
	var rect := building.get_rect()
	var local := Vector2(lerpf(rect.position.x, rect.end.x, clampf(at, 0.0, 1.0)), rect.end.y)
	var base := building.to_global(local)
	building.add_child(w)
	w.global_position = base + Vector2(0, -up)
	w.global_scale = Vector2.ONE
	w._foot = base + Vector2(0, FOOT)
	return w


## Size factor of the chalk drawing of weapon data d.
static func draw_scale_of(d: Dictionary) -> float:
	return clampf(float(d.scale) * 2.4, 0.6, 2.5)


func _ready() -> void:
	add_to_group(&"interactables")
	var d := WeaponCatalog.get_weapon(weapon)
	var atlas := AtlasTexture.new()
	atlas.atlas = d.texture
	atlas.region = Rect2(d.used).grow(1.0)
	_chalk = Sprite2D.new()
	_chalk.texture = atlas
	_chalk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _draw_scale <= 0.0:
		_draw_scale = draw_scale_of(d)
	_chalk.scale = Vector2.ONE * _draw_scale
	_mat = ShaderMaterial.new()
	_mat.shader = CHALK_SHADER
	_chalk.material = _mat
	add_child(_chalk)


func _process(delta: float) -> void:
	var player := _local_player()
	var near := player != null and player.global_position.distance_to(_foot) < RADIUS * 1.6
	_glow = move_toward(_glow, 1.0 if near else 0.0, delta * 4.0)
	_flash = maxf(_flash - delta * 2.5, 0.0)
	_mat.set_shader_parameter(&"glow", clampf(_glow * (0.6 + 0.4 * Pulse.heartbeat()) + _flash, 0.0, 2.0))


# --- Interactable ---------------------------------------------------------------------

func interact_point() -> Vector2:
	return _foot


func interact_radius() -> float:
	return RADIUS


func interact_prompt() -> Dictionary:
	var holder := _holder()
	if holder == null:
		return {}
	var gun := String(WeaponCatalog.get_weapon(weapon).name).to_upper()
	if holder.has_weapon(weapon):
		if holder.ammo_full(weapon):
			return {"text": "%s  ·  AMMO FULL" % gun, "price": 0, "info": true}
		return {"text": "BUY AMMO  ·  %s" % gun, "price": ammo_price()}
	return {"text": "BUY %s" % gun, "price": price}


func ammo_price() -> int:
	return int(price / 2.0)


## Host: actor buys the gun (or its ammo) with their points.
func interact(actor: Player) -> void:
	var hub := NetGame.instance
	var director := get_tree().get_first_node_in_group(&"round_director") as RoundDirector
	var holder := actor.get_node_or_null(^"AimPivot") as WeaponHolder
	if holder == null or director == null or hub == null:
		return
	if holder.has_weapon(weapon):
		# (A full gun shows "AMMO FULL" on the buyer's screen and is never sent.)
		if (actor.is_local and holder.ammo_full(weapon)) or not director.spend(ammo_price(), actor.peer_id):
			hub.to_owner(actor, &"feedback", [&"ui_error"])
			return
		hub.to_owner(actor, &"refill_weapon", [weapon])
	else:
		if not director.spend(price, actor.peer_id):
			hub.to_owner(actor, &"feedback", [&"ui_error"])
			return
		hub.to_owner(actor, &"give_weapon", [weapon])
	hub.to_owner(actor, &"feedback", [&"ui_buy"])
	_bought()
	if NetGame.online():
		_net_bought.rpc()


@rpc("authority", "call_remote", "reliable")
func _net_bought() -> void:
	_bought()


## The chalk flares and dust falls off the wall.
func _bought() -> void:
	_flash = 1.0
	WeaponFX.dust(global_position + Vector2(0, 10), Vector2.DOWN, 6, 0.35)


func _local_player() -> Player:
	return NetGame.instance.local_player if NetGame.instance else null


## The gun of this copy's player (the prompt is seen from it).
func _holder() -> WeaponHolder:
	var player := _local_player()
	return player.get_node_or_null(^"AimPivot") as WeaponHolder if player else null
