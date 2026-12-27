extends MeshInstance3D


func _ready() -> void:
	# Keep the spawn spheres visible in the editor, but hide their meshes during gameplay.
	visible = false
