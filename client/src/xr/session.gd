# The browser's immersive session: whether one can be had, starting it and ending it.
extends RefCounted

signal availability_changed(available: bool)
signal started
signal ended
signal failed(message: String)
signal recentred

enum {IDLE, STARTING, CANCELLED, RUNNING, CLOSING}

const INTERFACE := "WebXR"
const MODE := "immersive-vr"
const SPACES := "bounded-floor, local-floor, local"
const FLOOR_FEATURES := "local-floor, bounded-floor"
const FLOORLESS_SPACE := "local"
const NO_BROWSER := "This browser cannot show virtual reality."
const REFUSED := "The headset would not start virtual reality."
const CLOSING_NOW := "Virtual reality is still closing. Try again in a moment."

var available := false

var _interface: WebXRInterface = XRServer.find_interface(INTERFACE)
var _state := IDLE


func _init() -> void:
	if _interface == null:
		return
	_interface.session_supported.connect(_on_supported)
	_interface.session_started.connect(_on_started)
	_interface.session_ended.connect(_on_ended)
	_interface.session_failed.connect(_on_failed)
	_interface.reference_space_reset.connect(recentred.emit)
	_interface.is_session_supported(MODE)


# Browsers only allow this from inside a button press.
func start() -> void:
	if _state == STARTING or _state == RUNNING:
		return
	if _interface == null or not available:
		failed.emit(NO_BROWSER)
		return
	if _state == CLOSING:
		failed.emit(CLOSING_NOW)
		return
	if _interface.session_started.is_connected(_interface.uninitialize):
		_interface.session_started.disconnect(_interface.uninitialize)
	_interface.session_mode = MODE
	_interface.requested_reference_space_types = SPACES
	_interface.required_features = ""
	_interface.optional_features = FLOOR_FEATURES
	_state = STARTING
	if not _interface.initialize():
		_on_failed("")


# A session still waiting on the browser cannot be recalled; it is ended as soon as it starts,
# even if nothing of the game is left by then to end it.
func stop() -> void:
	if _state == STARTING:
		_state = CANCELLED
		_interface.session_started.connect(_interface.uninitialize, CONNECT_ONE_SHOT)
	if _state != RUNNING:
		return
	_state = CLOSING
	_interface.uninitialize()
	ended.emit()


# False when the headset could only give a space whose origin is the head, not the floor.
func has_floor() -> bool:
	return _interface == null or _interface.reference_space_type != FLOORLESS_SPACE


func _on_supported(mode: String, supported: bool) -> void:
	if mode != MODE or supported == available:
		return
	available = supported
	availability_changed.emit(available)


func _on_started() -> void:
	if _state == CANCELLED:
		_state = CLOSING
		return
	_state = RUNNING
	started.emit()


# Also arrives after stop(), once the browser has let go of the session.
func _on_ended() -> void:
	var was_running := _state == RUNNING
	_state = IDLE
	if was_running:
		ended.emit()


func _on_failed(message: String) -> void:
	var waiting := _state == STARTING
	if waiting or _state == CANCELLED:
		_state = IDLE
	if not waiting:
		return
	if message != "":
		print("xr: ", message)
	failed.emit(REFUSED)
