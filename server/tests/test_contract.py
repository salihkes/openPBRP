"""Tests the validator against every type the contract uses."""

import json
import unittest

from server.core import checker, contract
from server.core.paths import Folders

ACCEPTED = {
    "id": [1, 2147483647],
    "key": ["a", "ball_2", "x" * 32],
    "name": ["abc", "A_b_9", "x" * 20],
    "shown_name": ["abc", "x" * 20, "abc@p8", "x" * 20 + "@planet"],
    "password": ["x" * 12, "x" * 128, "pässword with späces"],
    "recovery_code": ["abcd-efgh", "a2c4-e6g8-i0kl-mnop"],
    "text": ["a", "x" * 220],
    "vec3": [[0, 0, 0], [1.5, -2.5, 100000]],
    "yaw": [0, -7, 7, 3.14],
    "state": [0, 255],
    "look": [{"flag": "blank", "shape": "ball", "mood": "neutral", "items": []},
             {"flag": "a", "shape": "b", "mood": "c", "items": ["d", "e", "f", "g", "h", "i"]}],
    "move_row": [[1, 2.0, 3.0, 4.0, 0.5, 1]],
    "engine": [{"lights_per_object": 8, "renderable_lights": 32},
               {"lights_per_object": 64, "renderable_lights": 128}],
}
REJECTED = {
    "id": [0, -1, 2147483648, 1.0, "1", True, None],
    "key": ["", "A", "a b", "x" * 33, "a\n", 5],
    "name": ["ab", "x" * 21, "a b c", "abc\n", "naïve", None],
    "shown_name": ["ab", "x" * 21, "abc@", "abc@P8", "abc@toolong1", "ab@p8", "a@b@c",
                   "abc@p8\n", None],
    "password": ["x" * 11, "x" * 129, 123456789012],
    "recovery_code": ["short", "ABCD-EFGH", "x" * 25],
    "text": ["", "x" * 221, 5],
    "vec3": [[0, 0], [0, 0, 0, 0], [0, 0, "0"], [0, 0, 100001], [0, 0, float("nan")],
             [0, 0, float("inf")], [0, 0, True], "000"],
    "yaw": [7.1, -7.1, float("nan"), "0", False],
    "state": [-1, 256, 1.0, True],
    "look": [{"flag": "blank", "shape": "ball", "mood": "neutral"},
             {"flag": "blank", "shape": "ball", "mood": "neutral", "items": [], "extra": 1},
             {"flag": "blank", "shape": "ball", "mood": "neutral", "items": ["a"] * 7},
             {"flag": "Blank", "shape": "ball", "mood": "neutral", "items": []},
             []],
    "move_row": [[1, 2, 3, 4, 5], [1, 2, 3, 4, 5, "6"], [1, 2, 3, 4, 5, 10 ** 400]],
    "engine": [{"lights_per_object": 7, "renderable_lights": 32},
               {"lights_per_object": 65, "renderable_lights": 32},
               {"lights_per_object": 8, "renderable_lights": 31},
               {"lights_per_object": 8, "renderable_lights": 129},
               {"lights_per_object": 32.0, "renderable_lights": 64},
               {"lights_per_object": "32", "renderable_lights": 64},
               {"lights_per_object": True, "renderable_lights": 64},
               {"lights_per_object": 32},
               {"lights_per_object": 32, "renderable_lights": 64, "physics_ticks": 120},
               {}, [32, 64], None],
}


SENDERS = (contract.FROM_CLIENT, contract.FROM_SERVER, contract.FROM_BOTH)


def nested(depth):
    """An object holding an object, and so on, `depth` objects in all."""
    value = {}
    for _ in range(depth - 1):
        value = {"inner": value}
    return value


class ContractTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rules = contract.Contract(Folders().contract)

    def assert_invalid(self, spec, value):
        with self.assertRaises(contract.Invalid, msg=f"{spec}: {value!r}"):
            self.rules.check(spec, value)

    def test_every_named_type_is_covered(self):
        self.assertEqual(set(ACCEPTED) | {"player"}, set(self.rules.types))
        self.assertEqual(set(REJECTED) | {"player"}, set(self.rules.types))

    def test_named_types_accept_valid_values(self):
        for name, values in ACCEPTED.items():
            for value in values:
                self.rules.check(name, value)

    def test_named_types_reject_invalid_values(self):
        for name, values in REJECTED.items():
            for value in values:
                self.assert_invalid(name, value)

    def test_player_type(self):
        player = {"id": 1, "name": "abc", "role": "player", "look": ACCEPTED["look"][0],
                  "p": [0, 0, 0], "yaw": 0, "s": 0}
        self.rules.check("player", player)
        self.assert_invalid("player", {**player, "id": 0})
        self.assert_invalid("player", {**player, "look": {}})
        self.assert_invalid("player", {key: player[key] for key in player if key != "s"})

    def test_bare_types(self):
        self.rules.check("int", -5)
        self.rules.check("float", 2)
        self.rules.check("float", 2.5)
        self.rules.check("bool", True)
        for spec, value in (("int", 1.0), ("int", True), ("float", "1"), ("float", True),
                            ("float", float("inf")), ("bool", 1), ("bool", None)):
            self.assert_invalid(spec, value)

    def test_written_types(self):
        self.rules.check({"int": [1, 3]}, 3)
        self.rules.check({"float": [0, 1]}, 0.5)
        self.rules.check({"str": 3, "min": 2, "pattern": "^[a-c]+$"}, "abc")
        self.rules.check({"array": "int", "max": 2}, [1, 2])
        self.rules.check({"array": {"int": [0, 1]}, "len": 2}, [0, 1])
        self.rules.check({"object": {"a": "int", "b": {"array": "bool"}}}, {"a": 1, "b": [True]})
        for spec, value in (
            ({"int": [1, 3]}, 4),
            ({"float": [0, 1]}, 1.5),
            ({"str": 3, "min": 2}, "a"),
            ({"str": 3}, "abcd"),
            ({"str": 3, "pattern": "^[a-c]+$"}, "abd"),
            ({"array": "int", "max": 2}, [1, 2, 3]),
            ({"array": "int", "len": 2}, [1]),
            ({"array": "int"}, [1, "2"]),
            ({"object": {"a": "int"}}, {"a": 1, "b": 2}),
            ({"object": {"a": "int"}}, {}),
            ({"object": {"a": "int"}}, [1]),
            ({"nothing": 1}, 1),
            ("nothing", 1),
        ):
            self.assert_invalid(spec, value)

    def test_free_object_accepts_any_json_object(self):
        for value in (
            {},
            {"a": 1, "b": 2.5, "c": "text", "d": None, "e": True, "f": [1, [2, {"g": []}]]},
            {"": {"nested": {"deeper": [{"x": -1e300}]}}},
            nested(checker.FREE_DEPTH),
            {"many": list(range(checker.FREE_VALUES - 2))},
        ):
            self.rules.check("object", value)

    def test_free_object_refuses_what_json_cannot_say(self):
        for value in (
            [], "text", 5, None, True,
            {"a": float("nan")},
            {"a": [1, {"b": float("inf")}]},
            {"a": -float("inf")},
            {"a": 10 ** 400},
            {1: "a"},
            {"a": {2: "b"}},
            {"a": (1, 2)},
            {"a": {1, 2}},
            {"a": b"bytes"},
            {"a": object()},
            nested(checker.FREE_DEPTH + 1),
            {"many": list(range(checker.FREE_VALUES))},
        ):
            self.assert_invalid("object", value)

    def test_free_object_inside_other_types(self):
        spec = {"object": {"id": "key", "data": "object", "list": {"array": "object", "max": 2}}}
        self.rules.check(spec, {"id": "a", "data": {"x": 1}, "list": [{}, {"y": [None]}]})
        self.assert_invalid(spec, {"id": "a", "data": {"x": float("nan")}, "list": []})
        self.assert_invalid(spec, {"id": "a", "data": {}, "list": [{}, []]})

    def test_overflowing_number_inside_plugin_data_is_refused(self):
        text = '{"t":"plugin","id":"a","name":"b","data":{"deep":[{"x":1e999}]}}'
        with self.assertRaises(contract.Invalid):
            self.rules.frame(text, contract.FROM_CLIENT)
        with self.assertRaises(contract.Invalid):
            self.rules.frame(text.replace("1e999", "NaN"), contract.FROM_CLIENT)

    def test_message_from_both_sides(self):
        text = '{"t":"plugin","id":"a","name":"b","data":{"x":[1,2]}}'
        for sender in (contract.FROM_CLIENT, contract.FROM_SERVER):
            self.assertEqual(self.rules.frame(text, sender)["data"], {"x": [1, 2]})
        for broken in (text.replace('"a"', '"A"'), text.replace('{"x":[1,2]}', "[]"),
                       text.replace('"name":"b",', "")):
            with self.assertRaises(contract.Invalid, msg=broken):
                self.rules.frame(broken, contract.FROM_CLIENT)

    def test_malformed_types_are_refused(self):
        for spec in (
            "nothing",
            {"int": [1]},
            {"int": [1, 2.5]},
            {"int": None},
            {"float": [0, "1"]},
            {"float": [0, float("inf")]},
            {"str": "long"},
            {"str": -1},
            {"str": 5, "min": "2"},
            {"str": 5, "pattern": "("},
            {"str": 5, "max": 3},
            {"array": "nothing"},
            {"array": "int", "len": -1},
            {"array": "int", "most": 3},
            {"object": ["a"]},
            {"object": {"a": "nothing"}},
            {"object": {"a": {"int": [1, 2], "str": 3}}},
            {"int": [1, 2], "float": [1, 2]},
            {},
            5,
            None,
        ):
            with self.assertRaises(contract.Invalid, msg=repr(spec)):
                self.rules.lint(spec)
        for spec in ("int", "object", "look", {"array": {"object": {"a": "key"}}, "max": 3},
                     {"str": 5, "min": 1, "pattern": "^a+$"}, {"float": [-1, 1.5]}):
            self.rules.lint(spec)

    def test_types_that_refer_to_themselves_are_refused(self):
        for types in (
            {"a": {"array": "a"}},
            {"a": {"object": {"b": "b"}}, "b": {"array": "a"}},
            {"a": "a"},
            {"a": "nothing"},
            {"int": {"str": 3}},
        ):
            with self.assertRaises(contract.Invalid, msg=repr(types)):
                checker.Checker(types)
        checker.Checker({"a": {"array": "b"}, "b": {"object": {"c": "c"}}, "c": "int"})

    def test_parse_refuses_what_json_does_not_allow(self):
        self.assertEqual(contract.parse('{"a": 1}'), {"a": 1})
        for text in ("NaN", "[Infinity]", "-Infinity", "{", "", "[" * 100000, b"\xff\xfe"):
            with self.assertRaises(contract.Invalid):
                contract.parse(text)

    def test_overflowing_number_is_refused(self):
        with self.assertRaises(contract.Invalid):
            self.rules.frame('{"t":"move","p":[1e999,0,0],"yaw":0,"s":0}', contract.FROM_CLIENT)

    def test_frames(self):
        frame = self.rules.frame('{"t":"chat","text":"hi"}', contract.FROM_CLIENT)
        self.assertEqual(frame["text"], "hi")
        for text in (
            '{"t":"chat","text":"hi","more":1}',
            '{"t":"chat"}',
            '{"t":"nothing"}',
            '{"t":"said","id":1,"name":"abc","text":"hi"}',
            '{"text":"hi"}',
            '{"t":5}',
            '["chat"]',
            '{"t":"ping","n":1.5}',
        ):
            with self.assertRaises(contract.Invalid, msg=text):
                self.rules.frame(text, contract.FROM_CLIENT)

    def test_every_message_and_call_is_readable(self):
        for message in self.rules.messages.values():
            self.assertIn(message["from"], SENDERS)
            with self.assertRaises(contract.Invalid):
                self.rules.check({"object": message["fields"]}, None)
        for call in self.rules.http.values():
            with self.assertRaises(contract.Invalid):
                self.rules.check(call["reply"], None)

    def test_every_server_message_can_be_encoded(self):
        text = contract.encode("pong", {"n": 1, "clock": 2.5})
        self.assertEqual(json.loads(text), {"t": "pong", "n": 1, "clock": 2.5})
        with self.assertRaises(ValueError):
            contract.encode("pong", {"n": 1, "clock": float("nan")})


if __name__ == "__main__":
    unittest.main()
