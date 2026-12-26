# Flags

Drop one PNG per flag into this folder, at any time; the server notices within a second.

- The file name is the flag's key: `poland.png` is the flag `poland`. Lowercase letters,
  digits and underscores only, at most 32 characters.
- At most 2048 pixels per side and 2 MB. Anything else is skipped and named in the server log.
- An optional `labels.json` gives display names, for example `{"united_kingdom": "UK"}`.
  Without it the name is the key in title case.
