extends RefCounted
## Shared living-weapon treatment; the catalog and original PNGs stay reusable.

const PRICE := 15_000
const DAMAGE_MULT := 2.0
const COLOR := Color(0.72, 0.32, 1.0)
const CORE := Color(0.96, 0.72, 1.0)
const SHADER := preload("res://assets/shaders/alien_weapon.gdshader")
static var _textures := {}


static func texture(weapon: int) -> Texture2D:
	if _textures.has(weapon):
		return _textures[weapon]
	var source: Image = WeaponCatalog.get_weapon(weapon).texture.get_image()
	if source.is_compressed():
		source.decompress()
	var image := source.duplicate() as Image
	image.convert(Image.FORMAT_RGBA8)
	var used := source.get_used_rect()
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			var original := source.get_pixel(x, y)
			if original.a < 0.05:
				continue
			var shade := original.r * 0.3 + original.g * 0.55 + original.b * 0.15
			var flesh := Color("281537").lerp(Color("a15ec2"), shade)
			var u := float(x - used.position.x) / maxf(used.size.x - 1, 1)
			var trunk := used.position.y + used.size.y * (0.43 + 0.11 * sin(u * 13.0 + weapon))
			var branch := fposmod(x - used.position.x + weapon * 3, 13.0)
			var distance := absf(y - trunk)
			var vein := distance < 0.8 or absf(distance - branch * 0.65) < 0.65
			if vein:
				flesh = Color("ef9fef") if distance < 0.65 else Color("b565ce")
			elif fposmod(x * 11 + y * 7 + weapon * 3, 37.0) < 1.0:
				flesh = Color("774080")
			flesh.a = original.a
			image.set_pixel(x, y, flesh)
	image.generate_mipmaps()
	var result := ImageTexture.create_from_image(image)
	_textures[weapon] = result
	return result


static func material() -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = SHADER
	return result
