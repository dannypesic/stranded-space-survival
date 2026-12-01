extends Control

signal finished(food_cooked: float)

const SHIFT_SECONDS: float = 35.0
const START_ZONE_WIDTH: float = 1.2
const END_ZONE_WIDTH: float = 0.55
const START_MIN_SPEED: float = 0.65
const START_MAX_SPEED: float = 1.8
const END_MIN_SPEED: float = 1.8
const END_MAX_SPEED: float = 4.8
const BURN_AT: float = 6.5
const FOOD_PER_TICK: float = 2.0
const FOOD_CHANCE: float = 0.25

var _started: bool = false
var _remaining: float = SHIFT_SECONDS
var _selected: int = 0
var _food: float = 0.0
var _sides: Array[int] = [0, 0]
var _heat: Array[float] = [0.0, 0.0]
var _speeds: Array[float] = [1.0, 1.0]
var _restart_delays: Array[float] = [0.0, 0.0]
var _zone_start: Array[float] = [4.0, 4.0]
var _zone_end: Array[float] = [5.0, 5.0]

@onready var cooking_sound: AudioStreamPlayer = $CookingSound
@onready var hit_sound: AudioStreamPlayer = $HitSound
@onready var miss_sound: AudioStreamPlayer = $MissSound
@onready var pans: Array[Button] = [%Pan1, %Pan2]
@onready var tracks: Array[ColorRect] = [%Track1, %Track2]


func _ready() -> void:
	# Water uses the same buzzer on a loop; cooking needs a separate one-shot.
	miss_sound.stream = miss_sound.stream.duplicate()
	miss_sound.stream.loop = false
	cooking_sound.stream.loop = true
	visibility_changed.connect(_on_visibility_changed)
	pans[0].pressed.connect(_select_pan.bind(0))
	pans[1].pressed.connect(_select_pan.bind(1))


func start() -> void:
	_stop_sounds()
	_started = true
	_remaining = SHIFT_SECONDS
	_selected = 0
	_food = 0.0
	for i in range(2):
		_sides[i] = 0
		_heat[i] = 0.0
		_restart_delays[i] = randf_range(0.5, 1.5)
	show()
	_update_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1:
				_select_pan(0)
			KEY_2:
				_select_pan(1)
			KEY_SPACE:
				_use_pan()
			_:
				return
		get_viewport().set_input_as_handled()


func _select_pan(index: int) -> void:
	_selected = index
	_update_ui()


func _use_pan() -> void:
	var i: int = _selected
	if _sides[i] == 0:
		return

	if _heat[i] >= _zone_start[i] and _heat[i] <= _zone_end[i]:
		hit_sound.pitch_scale = 1.0
		if randf() < FOOD_CHANCE:
			_food += FOOD_PER_TICK
			hit_sound.pitch_scale = 1.25
		miss_sound.stop()
		hit_sound.play()
	else:
		hit_sound.stop()
		miss_sound.play()
	if _sides[i] == 1:
		_sides[i] = 2
		_start_side(i)
	else:
		_sides[i] = 0
		_restart_delays[i] = randf_range(0.5, 1.5)
	_update_ui()


func _start_side(index: int) -> void:
	_heat[index] = 0.0
	var difficulty: float = 1.0 - _remaining / SHIFT_SECONDS
	# Roll once per ticker; its speed stays fixed until the next side.
	_speeds[index] = randf_range(
		lerpf(START_MIN_SPEED, END_MIN_SPEED, difficulty),
		lerpf(START_MAX_SPEED, END_MAX_SPEED, difficulty),
	)
	var width: float = lerpf(START_ZONE_WIDTH, END_ZONE_WIDTH, difficulty)
	_zone_start[index] = randf_range(2.0, 4.8)
	_zone_end[index] = _zone_start[index] + width


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not _started:
		return
	_remaining = maxf(0.0, _remaining - delta)
	for i in range(2):
		if _sides[i] == 0:
			_restart_delays[i] -= delta
			if _restart_delays[i] <= 0.0 and _remaining > 0.0:
				_sides[i] = 1
				_start_side(i)
			continue
		_heat[i] += delta * _speeds[i]
		if _heat[i] >= BURN_AT:
			miss_sound.play()
			_sides[i] = 0
			_restart_delays[i] = randf_range(0.5, 1.5)
	_update_ui()
	if _remaining <= 0.0:
		_started = false
		finished.emit(_food)


func _update_ui() -> void:
	if is_visible_in_tree() and _started and (_sides.has(1) or _sides.has(2)):
		if not cooking_sound.playing:
			cooking_sound.play()
	else:
		cooking_sound.stop()
	%Summary.text = "%ds        Food: %d" % [ceili(_remaining), roundi(_food)]
	for i in range(2):
		pans[i].set_pressed_no_signal(i == _selected)
		var track: ColorRect = tracks[i]
		var zone: ColorRect = track.get_node("ReadyZone")
		zone.visible = _sides[i] != 0
		# Keep a side's target fixed until the next flip or new meal.
		zone.anchor_left = _zone_start[i] / BURN_AT
		zone.anchor_right = _zone_end[i] / BURN_AT
		track.get_node("Marker").visible = _sides[i] != 0
		track.get_node("Marker").position.x = (track.size.x - 4.0) * clampf(_heat[i] / BURN_AT, 0.0, 1.0)


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_stop_sounds()


func _stop_sounds() -> void:
	cooking_sound.stop()
	hit_sound.stop()
	miss_sound.stop()
