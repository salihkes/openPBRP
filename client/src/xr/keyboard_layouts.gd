# The floating keyboard's layouts as data: which keys sit where and what the working keys say.
extends RefCounted

const SHIFT := "shift"
const BACK := "back"
const ENTER := "enter"
const SPACE := "space"
const HIDE := "hide"
const SYMBOLS := "symbols"
const LETTERS := "letters"
const NEXT := "next"
const LEFT := "left"
const RIGHT := "right"
## Keys that do something rather than type what is written on them.
const WORKING := [SHIFT, BACK, ENTER, SPACE, HIDE, SYMBOLS, LETTERS, NEXT, LEFT, RIGHT]
## How many ordinary keys wide a working key is.
const WIDTHS := {
	SHIFT: 1.6, BACK: 1.7, ENTER: 1.7, SPACE: 4.6, HIDE: 1.6, SYMBOLS: 1.5, LETTERS: 1.5, NEXT: 1.5,
}
const ARROWS := {LEFT: "←", RIGHT: "→"}
const LOWER := "lower"
const UPPER := "upper"
const SYMBOL := "symbol"
const TAG := "tag"
const LABELS := "labels"
const LETTER_FOOT := [SYMBOLS, NEXT, SPACE, LEFT, RIGHT, HIDE]
const SYMBOL_FOOT := [LETTERS, NEXT, SPACE, LEFT, RIGHT, HIDE]
## Each row lists runs of characters, one key apiece, and working keys by name.
const SYMBOL_ROWS := [
	["1234567890", BACK],
	["@#$%&*()[]{}"],
	["-_+=|\\~`\"'", ENTER],
	["<>,.;:!?/€£"],
]
## The first layout is the one a new keyboard starts on; TAG is what the switching key says.
const LAYOUTS := [
	{
		TAG: "EN",
		LABELS: {
			SHIFT: "Shift", BACK: "Delete", ENTER: "Enter", SPACE: "Space", HIDE: "Hide",
			SYMBOLS: "123", LETTERS: "abc",
		},
		LOWER: [
			["1234567890-", BACK],
			["qwertyuiop'"],
			["asdfghjkl;", ENTER],
			[SHIFT, "zxcvbnm,.?"],
		],
		UPPER: [
			["!@#$%^&*()_", BACK],
			["QWERTYUIOP\""],
			["ASDFGHJKL:", ENTER],
			[SHIFT, "ZXCVBNM<>/"],
		],
	},
	{
		TAG: "TR",
		LABELS: {
			SHIFT: "Üst", BACK: "Sil", ENTER: "Giriş", SPACE: "Boşluk", HIDE: "Gizle",
			SYMBOLS: "123", LETTERS: "abc",
		},
		LOWER: [
			["1234567890*-", BACK],
			["qwertyuıopğü"],
			["asdfghjklşi,", ENTER],
			[SHIFT, "zxcvbnmöç."],
		],
		UPPER: [
			["!'^+%&/()=?_", BACK],
			["QWERTYUIOPĞÜ"],
			["ASDFGHJKLŞİ;", ENTER],
			[SHIFT, "ZXCVBNMÖÇ:"],
		],
	},
]
