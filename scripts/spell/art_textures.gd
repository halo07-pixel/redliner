class_name ArtTextures
extends RefCounted
## Nạp texture hoa văn kèm mipmap (file .import không lưu trong repo nên mipmap bật ở lúc chạy).
## Không có mipmap thì vòng nhỏ ở xa lấp lánh nhiễu. Có bộ nhớ đệm theo đường dẫn.

static var _cache: Dictionary = {}


static func load_mipped(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var source := load(path) as Texture2D
	if source == null:
		return null
	var image := source.get_image()
	if image == null:
		return source
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	var tex := ImageTexture.create_from_image(image)
	_cache[path] = tex
	return tex
