# One shared allowance of slow work per frame, so a browser without threads never stalls.
extends RefCounted

const ALLOWANCE_USEC := 4000
# Behind the loading screen arriving soon matters more than a smooth picture.
const COVERED_ALLOWANCE_USEC := 25000

static var is_covered := false

static var _frame := -1
static var _started := 0


# True while this frame's allowance lasts; the first caller in a frame starts the clock.
static func remains() -> bool:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_started = Time.get_ticks_usec()
	var allowance := COVERED_ALLOWANCE_USEC if is_covered else ALLOWANCE_USEC
	return Time.get_ticks_usec() - _started < allowance


# Waits for the next frame once this frame's allowance is spent; call it inside long loops.
static func rest_if_spent() -> void:
	if not remains():
		await Engine.get_main_loop().process_frame
