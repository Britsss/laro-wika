extends TextureRect
## Loop the illustration independently of the lesson controls.

const HOLD_SECONDS := [1.8, 0.55, 0.9]

var poses: Array[Texture2D] = []
var _step := 0
var _delay := Timer.new()
var _suspended := false


func _ready() -> void:
	_delay.one_shot = true
	add_child(_delay)
	_delay.timeout.connect(_advance)
	Motion.preference_changed.connect(_sync)
	_sync()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_suspended = true
			_sync()
		NOTIFICATION_APPLICATION_RESUMED:
			_suspended = false
			_sync.call_deferred()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_hold_still()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_sync.call_deferred()


func _sync() -> void:
	if not _delay.is_inside_tree():
		return
	if _suspended or Motion.reduced() or not Motion.active:
		_hold_still()
	elif _delay.is_stopped():
		_show_pose()


func _hold_still() -> void:
	if not _delay.is_inside_tree():
		return
	_delay.stop()
	_step = 0
	texture = poses[0]


func _advance() -> void:
	if _suspended or Motion.reduced() or not Motion.active:
		_hold_still()
		return
	_step = (_step + 1) % poses.size()
	_show_pose()


func _show_pose() -> void:
	texture = poses[_step]
	_delay.start(HOLD_SECONDS[_step])
