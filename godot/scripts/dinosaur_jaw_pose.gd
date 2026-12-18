extends SkeletonModifier3D
## The authored mandible bone points forward. Its exported local-X bite track
## pitches into the snout; mirror that pitch for a downward anatomical opening.
## SkeletonModifier3D restores the animation pose after rendering, so the change
## cannot accumulate or alter saved animation / gameplay timing.
var jaw_index := -1
var actor: Node3D
var spine_index := -1
var last_hp := -1.0
var reaction := 0.0
var impulse := 0.0

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton: return
	if jaw_index < 0: jaw_index = skeleton.find_bone("jaw")
	if jaw_index < 0: return
	var rest_rotation := skeleton.get_bone_rest(jaw_index).basis.get_rotation_quaternion()
	var rotation := rest_rotation.inverse() * skeleton.get_bone_pose_rotation(jaw_index)
	var corrected := Quaternion(-rotation.x, rotation.y, rotation.z, rotation.w)
	skeleton.set_bone_pose_rotation(jaw_index, rest_rotation * corrected)
	# Recoil bends only the upper spine, preserving planted feet, aim and the
	# attack/death clip. A second shot during recovery cannot stack the angle.
	if not actor: return
	if actor.health < last_hp and reaction <= 0.0 and actor.is_visible_in_tree():
		impulse = lerpf(0.045, 0.13, clampf((last_hp - actor.health) / actor.max_health * 5.0, 0.0, 1.0))
		reaction = 0.25
	last_hp = actor.health
	if reaction <= 0.0 or actor.health <= 0.0: return
	if spine_index < 0: spine_index = skeleton.find_bone("spine")
	if spine_index < 0: return
	var stage := actor.get_parent()
	if not (stage and stage.has_method("presentation_paused") and stage.presentation_paused()):
		reaction = maxf(0.0, reaction - get_process_delta_time())
	var phase := 1.0 - reaction * 4.0
	var lift := sin(phase * PI * 1.45) * (1.0 - phase) * impulse
	var spine := skeleton.get_bone_pose_rotation(spine_index)
	skeleton.set_bone_pose_rotation(spine_index, spine * Quaternion(Vector3.RIGHT, -lift))
