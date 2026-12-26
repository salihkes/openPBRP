"""The contract's type notation: checks values against types written in it."""

import math
import re

FREE_OBJECT = "object"
FREE_DEPTH = 16
FREE_VALUES = 20000
BOUNDED = ("int", "float")
OPTIONS = {"int": (), "float": (), "str": ("min", "pattern"), "array": ("max", "len"), "object": ()}


class Invalid(ValueError):
    pass


def _check_range(value, bounds, where):
    if bounds and not bounds[0] <= value <= bounds[1]:
        raise Invalid(f"{where}: out of range")


def _is_finite(value):
    try:
        return math.isfinite(value)
    except OverflowError:
        return False


def _is_count(value):
    return type(value) is int and value >= 0


class Checker:
    """Checks values against types written in the contract's notation."""

    def __init__(self, types):
        self.types = types
        self._bare = {
            "int": self._check_int,
            "float": self._check_float,
            "bool": self._check_bool,
            FREE_OBJECT: self._check_free_object,
        }
        self._checks = {
            "int": self._check_int,
            "float": self._check_float,
            "str": self._check_str,
            "array": self._check_array,
            "object": self._check_object,
        }
        if types.keys() & self._bare.keys():
            raise Invalid("a named type takes the name of a built-in one")
        for name in types:
            self._lint_named(name, ())

    def check(self, spec, value, where="value"):
        """Raises Invalid unless `value` matches `spec`, a type in the contract's own notation."""
        if isinstance(spec, str):
            self._check_named(spec, value, where)
            return
        kind = self._kind(spec, where)
        self._checks[kind](spec[kind], value, where, spec)

    def check_fields(self, fields, value, where="value"):
        """Checks an object whose fields are given as a name-to-type mapping."""
        self._check_object(fields, value, where, {})

    def lint(self, spec, where="type"):
        """Raises Invalid unless `spec` is itself a well-formed type."""
        self._lint(spec, where, ())

    def _kind(self, spec, where):
        kinds = [kind for kind in spec if kind in self._checks] if isinstance(spec, dict) else []
        if len(kinds) != 1:
            raise Invalid(f"{where}: unreadable type")
        return kinds[0]

    def _check_named(self, name, value, where):
        if name in self.types:
            self.check(self.types[name], value, where)
        elif name in self._bare:
            self._bare[name](None, value, where, {})
        else:
            raise Invalid(f"{where}: unknown type {name}")

    def _check_int(self, bounds, value, where, _spec):
        if type(value) is not int:
            raise Invalid(f"{where}: not an integer")
        _check_range(value, bounds, where)

    def _check_float(self, bounds, value, where, _spec):
        if type(value) not in (int, float) or not _is_finite(value):
            raise Invalid(f"{where}: not a finite number")
        _check_range(value, bounds, where)

    def _check_bool(self, _detail, value, where, _spec):
        if type(value) is not bool:
            raise Invalid(f"{where}: not a boolean")

    def _check_str(self, longest, value, where, spec):
        if not isinstance(value, str):
            raise Invalid(f"{where}: not text")
        if not spec.get("min", 0) <= len(value) <= longest:
            raise Invalid(f"{where}: wrong length")
        if "pattern" in spec and not re.fullmatch(spec["pattern"], value):
            raise Invalid(f"{where}: wrong form")

    def _check_array(self, item, value, where, spec):
        if not isinstance(value, list):
            raise Invalid(f"{where}: not a list")
        if "len" in spec and len(value) != spec["len"]:
            raise Invalid(f"{where}: wrong length")
        if "max" in spec and len(value) > spec["max"]:
            raise Invalid(f"{where}: too long")
        for index, entry in enumerate(value):
            self.check(item, entry, f"{where}[{index}]")

    def _check_object(self, fields, value, where, _spec):
        if not isinstance(value, dict):
            raise Invalid(f"{where}: not an object")
        if value.keys() != fields.keys():
            raise Invalid(f"{where}: wrong fields")
        for key, spec in fields.items():
            self.check(spec, value[key], f"{where}.{key}")

    def _check_free_object(self, _detail, value, where, _spec):
        """Any JSON object: text keys, finite numbers, and neither too deep nor too many values."""
        if not isinstance(value, dict):
            raise Invalid(f"{where}: not an object")
        if self._count_free(value, where, FREE_DEPTH) > FREE_VALUES:
            raise Invalid(f"{where}: too many values")

    def _count_free(self, value, where, depth):
        """How many values `value` holds, itself included; anything JSON cannot say is refused."""
        if value is None or type(value) in (bool, str):
            return 1
        if type(value) in (int, float):
            self._check_float(None, value, where, {})
            return 1
        if depth == 0 or type(value) not in (dict, list):
            raise Invalid(f"{where}: too deep or not JSON")
        if type(value) is dict and not all(type(key) is str for key in value):
            raise Invalid(f"{where}: a key is not text")
        inner = value.values() if type(value) is dict else value
        return 1 + sum(self._count_free(entry, where, depth - 1) for entry in inner)

    def _lint_named(self, name, above):
        """Named types may refer to each other, but never back to themselves."""
        if name in above:
            raise Invalid(f"type {name}: refers to itself")
        if name in self.types:
            self._lint(self.types[name], f"type {name}", (*above, name))
        elif name not in self._bare:
            raise Invalid(f"unknown type {name}")

    def _lint(self, spec, where, above):
        if isinstance(spec, str):
            self._lint_named(spec, above)
            return
        kind = self._kind(spec, where)
        if set(spec) - {kind, *OPTIONS[kind]}:
            raise Invalid(f"{where}: unknown option")
        if not all(_is_count(spec[option]) for option in ("min", "max", "len") if option in spec):
            raise Invalid(f"{where}: a length is not a count")
        self._lint_kind(kind, spec, where, above)

    def _lint_kind(self, kind, spec, where, above):
        detail = spec[kind]
        if kind in BOUNDED:
            self._lint_bounds(kind, detail, where)
            return
        if kind == "str":
            self._lint_str(detail, spec, where)
            return
        if kind == "array":
            self._lint(detail, f"{where}[]", above)
            return
        self._lint_fields(detail, where, above)

    def _lint_bounds(self, kind, bounds, where):
        if not isinstance(bounds, list) or len(bounds) != 2:
            raise Invalid(f"{where}: bounds are not a pair")
        for bound in bounds:
            self._bare[kind](None, bound, where, {})

    def _lint_str(self, longest, spec, where):
        if not _is_count(longest):
            raise Invalid(f"{where}: a length is not a count")
        try:
            re.compile(spec.get("pattern", ""))
        except (re.error, TypeError):
            raise Invalid(f"{where}: unreadable pattern") from None

    def _lint_fields(self, fields, where, above):
        if not isinstance(fields, dict) or not all(isinstance(key, str) for key in fields):
            raise Invalid(f"{where}: fields are not an object")
        for key, spec in fields.items():
            self._lint(spec, f"{where}.{key}", above)
