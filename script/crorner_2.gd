extends Sprite2D

func _ready():
	var img := texture.get_image()
	var bm := BitMap.new()
	bm.create_from_image_alpha(img, 0.1)
	var polys := bm.opaque_to_polygons(Rect2i(Vector2i.ZERO, img.get_size()), 3.0)

	var body := StaticBody2D.new()
	add_child(body)
	var shift := -img.get_size() / 2.0 if centered else Vector2.ZERO

	for p in polys:
		var cp := CollisionPolygon2D.new()
		var pts := PackedVector2Array()
		for v in p:
			pts.append(v + shift)
		cp.polygon = pts
		body.add_child(cp)
