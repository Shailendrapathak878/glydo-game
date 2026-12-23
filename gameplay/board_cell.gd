class_name BoardCell
extends TextureRect
## One wooden floor tile. Variation comes from flipping the shared tile texture.

static var _variants: Array[Texture2D] = []

static func _tiles() -> Array[Texture2D]:
	if _variants.is_empty():
		var base: Texture2D = GpTheme.tex("board/wood_tile")
		_variants = [base, GpTheme.flipped(base, true, false), GpTheme.flipped(base, false, true), GpTheme.flipped(base, true, true)]
	return _variants

func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(col: int, row: int) -> void:
	texture = _tiles()[(col * 7 + row * 13) % 4]
