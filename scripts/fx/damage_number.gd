class_name DamageNumber
extends Label3D
## 떠오르며 사라지는 데미지 숫자. DamageNumber.spawn(parent, 위치, 피해량, 약점 여부)

const RISE: float = 1.2
const DURATION: float = 0.8
const NORMAL_COLOR: Color = Color(1.0, 1.0, 1.0)
const WEAK_COLOR: Color = Color(1.0, 0.8, 0.2)


static func spawn(parent: Node, world_pos: Vector3, amount: float, weak: bool = false) -> DamageNumber:
	var label: DamageNumber = DamageNumber.new()
	label.text = "%d" % roundi(amount)
	label.modulate = WEAK_COLOR if weak else NORMAL_COLOR
	label.font_size = 72 if weak else 56
	label.outline_size = 12
	label.pixel_size = 0.012
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	parent.add_child(label)
	label.global_position = world_pos + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
	label._animate()
	return label


func _animate() -> void:
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", position.y + RISE, DURATION).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(self, "modulate:a", 0.0, DURATION).set_delay(DURATION * 0.4)
	tween.chain().tween_callback(queue_free)
