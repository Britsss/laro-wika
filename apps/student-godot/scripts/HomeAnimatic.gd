extends Node
## Only the Home character textures change. The clock survives workspace redraws.

# Seconds, Addie pose, courtyard pose. An empty pose uses that layer's still art.
const POSES := [
	[0.85, "", ""],
	[0.75, "addie-trace", ""],
	[0.70, "addie-notice", ""],
	[1.30, "addie-bookmark", ""],
	[0.70, "addie-tuck", ""],
	[0.60, "addie-settled", ""],
	[2.50, "", ""],
	[0.40, "", "courtyard-nod"],
	[0.70, "", ""],
	[0.90, "", "courtyard-turn"],
	[5.00, "", ""],
]
const COURTYARD_FIRST_POSE := 7
# These two drawings share the point pose's registration. Bound their changes
# to Jeremiah's reaction and Irah's arm and book respectively.
const COURTYARD_CHANGES := {
	"courtyard-nod": Rect2i(240, 0, 205, 183),
	"courtyard-turn": Rect2i(83, 145, 238, 94),
}
const EDGE_BLEND := 7.0

static var _courtyard_poses: Dictionary = {}

var _delay := Timer.new()
var _step := 0
var _app_paused := false
var _addie: TextureRect
var _cast: TextureRect
var _addie_still: Texture2D
var _cast_still: Texture2D
var _texture: Callable


func _ready() -> void:
	_delay.one_shot = true
	add_child(_delay)
	_delay.timeout.connect(_advance)
	Motion.preference_changed.connect(_sync_playback)


func bind(cast: TextureRect, addie: TextureRect, texture_loader: Callable) -> void:
	_cast = cast
	_addie = addie
	_cast_still = cast.texture
	_addie_still = addie.texture if is_instance_valid(addie) else null
	_texture = texture_loader
	_sync_playback()


func clear() -> void:
	_reset()
	_cast = null
	_addie = null
	_cast_still = null
	_addie_still = null
	_texture = Callable()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_reset()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_sync_playback.call_deferred()
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_reset()
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
			_sync_playback.call_deferred()


func _sync_playback() -> void:
	if not is_instance_valid(_cast) or not _cast.is_inside_tree():
		return
	if _app_paused or Motion.reduced() or not Motion.active:
		_reset()
		return
	if _delay.is_stopped():
		_step = 0
		_delay.start(POSES[0][0])
	_show_step()


func _reset() -> void:
	_delay.stop()
	_step = 0
	_show_step()


func _advance() -> void:
	if not is_instance_valid(_cast) or not _cast.is_inside_tree():
		return
	if _app_paused or Motion.reduced() or not Motion.active:
		_reset()
		return
	_step = (_step + 1) % POSES.size()
	if not is_instance_valid(_addie) and _step == 1:
		_step = COURTYARD_FIRST_POSE
	_show_step()
	_delay.start(POSES[_step][0])


func _show_step() -> void:
	var pose: Array = POSES[_step]
	if is_instance_valid(_addie):
		_addie.texture = _pose_texture(pose[1], _addie_still)
	if is_instance_valid(_cast):
		_cast.texture = _courtyard_pose(pose[2])


func _pose_texture(name: String, still: Texture2D) -> Texture2D:
	return still if name.is_empty() else _texture.call("workspace/home/" + name + ".png")


func _courtyard_pose(name: String) -> Texture2D:
	if name.is_empty():
		return _cast_still
	if not _courtyard_poses.has(name):
		var source: Texture2D = _texture.call("workspace/home/" + name + ".png")
		var pose := source.get_image()
		var canvas := _cast_still.get_image()
		var bounds: Rect2i = COURTYARD_CHANGES[name]
		for y in range(bounds.position.y, bounds.end.y):
			for x in range(bounds.position.x, bounds.end.x):
				var edge := mini(x - bounds.position.x, bounds.end.x - 1 - x)
				edge = mini(edge, bounds.end.y - 1 - y)
				var weight := clampf(edge / EDGE_BLEND, 0.0, 1.0)
				canvas.set_pixel(x, y, canvas.get_pixel(x, y).lerp(pose.get_pixel(x, y), weight))
		canvas.generate_mipmaps()
		_courtyard_poses[name] = ImageTexture.create_from_image(canvas)
	return _courtyard_poses[name]
