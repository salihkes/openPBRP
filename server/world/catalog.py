"""What the content manifest lists: the shapes, moods and items to wear, and the code packs."""

import json
import re

from server.core.checker import Invalid
from server.core.file_stamp import file_stamp

MANIFEST = "manifest.json"
GROUPS = ("shapes", "moods", "items")
MINIMUM = {"shapes": ["ball"], "moods": ["neutral"], "items": []}
REQUIRED_GROUPS = ("shapes", "moods")
DEFAULT_LOOK = "default_look"
CODE = "code"


class Catalog:
    def __init__(self, assets, rules, default_flag):
        self.path = assets / MANIFEST
        self.rules = rules
        self.default_flag = default_flag
        self.key = re.compile(rules.types["key"]["pattern"])
        self._stamp = None
        self._keys = MINIMUM
        self._slots = {}
        self._look = None
        self._code_packs = frozenset()

    def keys(self):
        """The wearable keys by group, read again whenever the manifest file changes."""
        stamp = file_stamp(self.path)
        if stamp != self._stamp:
            self._stamp = stamp
            manifest = self._manifest()
            listed = manifest.get("catalog")
            listed = listed if isinstance(listed, dict) else {}
            self._keys = self._groups(listed)
            self._slots = self._item_slots(listed.get("items"))
            self._look = self._stated_look(listed)
            self._code_packs = self._packs_of_kind(manifest.get("packs"), CODE)
        return self._keys

    def code_packs(self):
        """The ids of the manifest's packs that hold code."""
        self.keys()
        return self._code_packs

    def default_look(self):
        """What a new player wears: the manifest's default look, else the first of each group."""
        keys = self.keys()
        look = self._look or {
            "flag": self.default_flag,
            "shape": keys["shapes"][0],
            "mood": keys["moods"][0],
            "items": [],
        }
        return {**look, "items": list(look["items"])}

    def allows(self, look, flags):
        return self._offers(look) and (
            look["flag"] == self.default_look()["flag"] or flags.has(look["flag"])
        )

    def _offers(self, look):
        """Whether the catalog offers the look, with each item and slot used at most once."""
        keys = self.keys()
        items = look["items"]
        slots = [self._slots[item] for item in items if item in self._slots]
        return (
            look["shape"] in keys["shapes"]
            and look["mood"] in keys["moods"]
            and len(set(items)) == len(items)
            and len(set(slots)) == len(slots)
            and all(item in keys["items"] for item in items)
        )

    def _item_slots(self, items):
        if isinstance(items, list):
            items = {
                item["id"]: item for item in items
                if isinstance(item, dict) and isinstance(item.get("id"), str)
            }
        if not isinstance(items, dict):
            return {}
        return {
            name: item["slot"] for name, item in items.items()
            if isinstance(item, dict) and isinstance(item.get("slot"), str)
        }

    def _manifest(self):
        """The manifest as an object, or an empty one when there is none to read."""
        try:
            manifest = json.loads(self.path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return {}
        return manifest if isinstance(manifest, dict) else {}

    def _packs_of_kind(self, packs, kind):
        if not isinstance(packs, dict):
            return frozenset()
        return frozenset(
            pack_id for pack_id, pack in packs.items()
            if isinstance(pack, dict) and pack.get("kind") == kind
        )

    def _groups(self, listed):
        keys = {group: self._group(listed.get(group), group) for group in GROUPS}
        for group in REQUIRED_GROUPS:
            keys[group] = keys[group] or MINIMUM[group]
        return keys

    def _group(self, entries, group):
        """The valid keys of one group, whether it is written as an object or as a list."""
        most = self.rules.messages["welcome"]["fields"]["catalog"]["object"][group]["max"]
        if not isinstance(entries, (dict, list)):
            return []
        names = (entry.get("id") if isinstance(entry, dict) else entry for entry in entries)
        valid = [name for name in names if isinstance(name, str) and self.key.fullmatch(name)]
        return valid[:most]

    def _stated_look(self, listed):
        """The manifest's default look if it is one the catalog offers, else None."""
        look = listed.get(DEFAULT_LOOK)
        try:
            self.rules.check("look", look)
        except Invalid:
            return None
        return look if self._offers(look) else None
