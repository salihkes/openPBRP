# Turns metres, days and other figures into short text for the map.
extends RefCounted

const SpaceMath := preload("res://src/galaxy/space_math.gd")

const SMALLEST_LIGHT_YEARS := 0.1
const SMALLEST_AU := 0.01
const DAYS_PER_YEAR := 365.25
const ROUND_STEPS := [1.0, 2.0, 5.0, 10.0]
# A span of time is told in the largest unit it fills at least this many times.
const UNIT_FILLS := 2.0
const SMALLEST_LENGTH := 1e-30


# A length in the unit that suits it: km, AU or light-years.
static func distance(metres: float) -> String:
	var unit := _unit(metres)
	return "%s %s" % [figure(metres / unit[0]), unit[1]]


# The nearest 1, 2 or 5 times a power of ten in the unit that suits a length.
static func round_length(metres: float) -> float:
	var unit: float = _unit(metres)[0]
	var value := maxf(metres / unit, SMALLEST_LENGTH)
	var decade := pow(10.0, floorf(log(value) / log(10.0)))
	var best: float = ROUND_STEPS[0]
	for step: float in ROUND_STEPS:
		if absf(step * decade - value) < absf(best * decade - value):
			best = step
	return best * decade * unit


# A number to about three significant figures, with thousands separated.
static func figure(value: float) -> String:
	var size := absf(value)
	if size >= 1000.0:
		return _grouped(roundi(value))
	if size >= 100.0 or is_equal_approx(value, roundf(value)):
		return "%d" % roundi(value)
	if size >= 10.0:
		return "%.1f" % value
	if size >= 0.1:
		return "%.2f" % value
	return "%.4f" % value


static func period(days: float) -> String:
	if days >= UNIT_FILLS * DAYS_PER_YEAR:
		return "%s years" % figure(days / DAYS_PER_YEAR)
	if days >= UNIT_FILLS:
		return "%s days" % figure(days)
	return "%s hours" % figure(days * SpaceMath.HOURS_PER_DAY)


# Mass or size as a multiple of a familiar one, such as "318 times Earth's".
static func multiple(value: float, reference: float, owner: String) -> String:
	return "%s times %s" % [figure(value / reference), owner]


static func _unit(metres: float) -> Array:
	if metres >= SMALLEST_LIGHT_YEARS * SpaceMath.LIGHT_YEAR_M:
		return [SpaceMath.LIGHT_YEAR_M, "ly"]
	if metres >= SMALLEST_AU * SpaceMath.AU_M:
		return [SpaceMath.AU_M, "AU"]
	return [SpaceMath.KILOMETRE, "km"]


static func _grouped(whole: int) -> String:
	var digits := str(absi(whole))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return ("-" if whole < 0 else "") + out
