extends Node2D

const RESOURCE_CAP: float = 100.0
const ACTIVITY_MINUTES_PER_SECOND: float = 8.0
const STARTING_DISTANCE_MILES: float = 50_000_000.0
const BASE_ACCELERATION_MPH_PER_DAY: float = 1.0
const MAX_FUEL_GALLONS_PER_HOUR: int = 5
const HOURS_PER_DAY: float = float(DayClock.MINUTES_PER_DAY) / DayClock.MINUTES_PER_HOUR
var _clock_was_paused: bool = false
var _dead: bool = false
var _engine_started_minutes: float = 0.0
var _fuel_gallons_per_hour: int = 0:
	set(value):
		_fuel_gallons_per_hour = clampi(value, 0, MAX_FUEL_GALLONS_PER_HOUR)

var resources: Dictionary[StringName, float] = {
	&"food": 80.0,
	&"water": 80.0,
	&"integrity": 100.0,
}

@onready var clock: DayClock = $DayClock
@onready var cooking_activity = $HUD.get_node("%CookingActivity")
@onready var water_activity = $HUD.get_node("%WaterActivity")
@onready var ship_console: Control = $HUD.get_node("%ShipConsole")
@onready var flight_readout: Label = $HUD.get_node("%FlightReadout")
@onready var close_ship_console: Button = $HUD.get_node("%CloseShipConsole")
@onready var fuel_generator_menu: Control = $HUD.get_node("%FuelGeneratorMenu")
@onready var engine_readout: Label = $HUD.get_node("%EngineReadout")
@onready var activate_engine_button: Button = $HUD.get_node("%ActivateEngine")
@onready var close_fuel_generator: Button = $HUD.get_node("%CloseFuelGenerator")
@onready var death_screen: Control = $HUD.get_node("%DeathScreen")
@onready var resource_labels: Dictionary[StringName, Label] = {
	&"food": $HUD.get_node("%FoodLabel"),
	&"water": $HUD.get_node("%WaterLabel"),
	&"integrity": $HUD.get_node("%IntegrityLabel"),
}


func _ready() -> void:
	clock.time_changed.connect(_update_time)
	clock.day_changed.connect(_consume_daily_resources)
	$World/ShipRoom/WaterStation.interacted.connect(_open_water_station)
	water_activity.finished.connect(_complete_water)
	$World/ShipRoom/CookingStation.interacted.connect(_open_cooking_station)
	cooking_activity.finished.connect(_complete_cooking)
	$World/ShipRoom/ShipConsole.interacted.connect(_open_ship_console)
	close_ship_console.pressed.connect(_close_ship_console)
	$World/ShipRoom/FuelGenerator.interacted.connect(_open_fuel_generator)
	activate_engine_button.pressed.connect(_activate_engine)
	close_fuel_generator.pressed.connect(_close_fuel_generator)
	death_screen.get_node("%Restart").pressed.connect(_restart)
	_update_time(clock.day, clock.hour, clock.minute)
	_update_resources()


func _unhandled_input(event: InputEvent) -> void:
	if _dead:
		return
	if cooking_activity.visible and event.is_action_pressed("ui_cancel"):
		_close_cooking_station()
		get_viewport().set_input_as_handled()
	elif water_activity.visible and event.is_action_pressed("ui_cancel"):
		_close_water_station()
		get_viewport().set_input_as_handled()
	elif ship_console.visible and event.is_action_pressed("ui_cancel"):
		_close_ship_console()
		get_viewport().set_input_as_handled()
	elif fuel_generator_menu.visible and event.is_action_pressed("ui_cancel"):
		_close_fuel_generator()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _dead and (water_activity.visible or cooking_activity.visible):
		clock.advance_minutes(delta * ACTIVITY_MINUTES_PER_SECOND)


func _can_open_station() -> bool:
	return not (
		_dead or water_activity.visible or cooking_activity.visible
		or ship_console.visible or fuel_generator_menu.visible
	)


func _open_water_station() -> void:
	if not _can_open_station():
		return
	$World/Player.movement_enabled = false
	$World/Player.velocity = Vector2.ZERO
	_clock_was_paused = clock.paused
	clock.paused = true
	water_activity.start()


func _complete_water(water_collected: float) -> void:
	if not $HUD.get_node("%WaterActivity").visible:
		return
	change_resource(&"water", water_collected)
	_close_water_station()


func _close_water_station() -> void:
	$HUD.get_node("%WaterActivity").hide()
	$World/Player.movement_enabled = true
	clock.paused = _clock_was_paused


func _open_cooking_station() -> void:
	if not _can_open_station():
		return
	$World/Player.movement_enabled = false
	$World/Player.velocity = Vector2.ZERO
	_clock_was_paused = clock.paused
	clock.paused = true
	cooking_activity.start()


func _complete_cooking(food_cooked: float) -> void:
	if not cooking_activity.visible:
		return
	change_resource(&"food", food_cooked)
	_close_cooking_station()


func _close_cooking_station() -> void:
	cooking_activity.hide()
	$World/Player.movement_enabled = true
	clock.paused = _clock_was_paused


func _open_ship_console() -> void:
	if not _can_open_station():
		return
	$World/Player.movement_enabled = false
	$World/Player.velocity = Vector2.ZERO
	_update_flight_readout()
	ship_console.show()
	close_ship_console.grab_focus()


func _close_ship_console() -> void:
	ship_console.hide()
	$World/Player.movement_enabled = true


func _open_fuel_generator() -> void:
	if not _can_open_station():
		return
	$World/Player.movement_enabled = false
	$World/Player.velocity = Vector2.ZERO
	_update_engine_readout()
	fuel_generator_menu.show()
	if activate_engine_button.visible:
		activate_engine_button.grab_focus()
	else:
		close_fuel_generator.grab_focus()


func _close_fuel_generator() -> void:
	fuel_generator_menu.hide()
	$World/Player.movement_enabled = true


func _activate_engine() -> void:
	if _dead or _fuel_gallons_per_hour > 0:
		return
	_engine_started_minutes = clock.elapsed_minutes
	_fuel_gallons_per_hour = 1
	_update_engine_readout()
	close_fuel_generator.grab_focus()


func _update_engine_readout() -> void:
	var active: bool = _fuel_gallons_per_hour > 0
	var status: String = "Engine activated" if active else "Engine deactivated"
	engine_readout.text = "%s\nOutput: %d gal per hour" % [status, _fuel_gallons_per_hour]
	activate_engine_button.visible = not active


func change_resource(resource: StringName, amount: float) -> void:
	if _dead:
		return
	if not resources.has(resource):
		push_warning("Unknown resource: %s" % resource)
		return
	resources[resource] = clampf(resources[resource] + amount, 0.0, RESOURCE_CAP)
	_update_resources()
	if resources[resource] <= 0.0:
		var reason: String = "Ran out of %s." % resource
		if resource == &"integrity":
			reason = "Ship integrity reached zero."
		_die(reason)


func _die(reason: String) -> void:
	if _dead:
		return
	_dead = true
	clock.paused = true
	$World/Player.movement_enabled = false
	$World/Player.velocity = Vector2.ZERO
	water_activity.hide()
	cooking_activity.hide()
	ship_console.hide()
	fuel_generator_menu.hide()
	death_screen.get_node("%DeathReason").text = reason
	death_screen.show()
	death_screen.get_node("%Restart").grab_focus()


func _restart() -> void:
	get_tree().reload_current_scene()


func _consume_daily_resources(_day: int) -> void:
	change_resource(&"food", -20.0)
	change_resource(&"water", -30.0)
	change_resource(&"integrity", -12.0)


func _update_resources() -> void:
	for resource in resources:
		resource_labels[resource].text = "%s: %d / %d" % [
			String(resource).capitalize(), roundi(resources[resource]), int(RESOURCE_CAP),
		]


func _update_time(current_day: int, current_hour: int, current_minute: int) -> void:
	$HUD.get_node("%DayLabel").text = "Day %d" % current_day
	$HUD.get_node("%TimeLabel").text = "%02d:%02d" % [current_hour, current_minute]
	if ship_console.visible:
		_update_flight_readout()


func _update_flight_readout() -> void:
	var acceleration: float = BASE_ACCELERATION_MPH_PER_DAY * _fuel_gallons_per_hour
	var velocity: float = 0.0
	var distance: int = roundi(STARTING_DISTANCE_MILES)
	var eta_text: String = "Engine deactivated"
	if acceleration > 0.0:
		var trip_days: float = sqrt(2.0 * STARTING_DISTANCE_MILES / (acceleration * HOURS_PER_DAY))
		var trip_minutes: float = trip_days * DayClock.MINUTES_PER_DAY
		var elapsed_minutes: float = clampf(clock.elapsed_minutes - _engine_started_minutes, 0.0, trip_minutes)
		var elapsed_days: float = elapsed_minutes / DayClock.MINUTES_PER_DAY
		var eta_minutes: int = ceili(trip_minutes - elapsed_minutes)
		velocity = acceleration * elapsed_days
		var miles_traveled: float = 0.5 * velocity * elapsed_days * HOURS_PER_DAY
		distance = roundi(STARTING_DISTANCE_MILES - miles_traveled)
		if eta_minutes == 0:
			velocity = 0.0
			acceleration = 0.0
		var days: int = floori(float(eta_minutes) / DayClock.MINUTES_PER_DAY)
		var hours: int = floori(float(eta_minutes % DayClock.MINUTES_PER_DAY) / DayClock.MINUTES_PER_HOUR)
		var minutes: int = eta_minutes % DayClock.MINUTES_PER_HOUR
		eta_text = "%s days, %d hours, %d minutes" % [_with_commas(days), hours, minutes]

	flight_readout.text = (
		"Distance to Earth: %s miles\nVelocity: %.2f mph\nAcceleration: %s mph/day\n"
		+ "Time to Earth: %s"
	) % [
		_with_commas(distance), velocity, String.num(acceleration, 2).trim_suffix(".0"), eta_text,
	]


func _with_commas(number: int) -> String:
	var digits: String = str(number)
	for index in range(digits.length() - 3, 0, -3):
		digits = digits.insert(index, ",")
	return digits
