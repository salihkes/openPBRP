"""Reports where the code departs from docs/CODING_STYLE.md beyond what the linters check."""
import ast
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FOLDERS = ["client/src", "client/plugins", "client/tools", "client/tests", "client/addons",
           "server", "tools", "web/shell"]
SKIPPED_PARTS = {".godot", "__pycache__", "sources", "data"}
COMMENT_MARKS = {".gd": "#", ".py": "#", ".sh": "#", ".ps1": "#", ".gdshader": "//",
                 ".gdshaderinc": "//", ".js": "//", ".css": "/*"}
MAX_COLUMNS = 100
MAX_FUNCTION_LINES = 50
MAX_DEPTH = 3
MAX_LOCALS = 10
MAX_COMMENT_RUN = 2
TAB_WIDTH = 4
HISTORY = re.compile(
    r"\b(used to|previously|no longer|was changed|we tried|formerly|TODO|FIXME|HACK|XXX)\b",
    re.IGNORECASE,
)
DEAD_CODE = re.compile(r"^\s*#\s*(var |func |if .*:$|for .*:$|return\b|print\(|[a-z_.]+ = \S)")
GD_FUNCTION = re.compile(r"^(static )?func (\w+)")
PRIVATE_REACH = re.compile(r"([A-Za-z_]\w*|[\])])\._[a-z]\w*")
OWN = {"self", "super"}
PY_NESTING = (ast.If, ast.For, ast.AsyncFor, ast.While, ast.With, ast.AsyncWith, ast.Try,
              ast.Match)


def is_source(path):
    return path.suffix in COMMENT_MARKS and not SKIPPED_PARTS & set(path.parts)


def source_files():
    for folder in FOLDERS:
        yield from filter(is_source, sorted((ROOT / folder).rglob("*")))


def width(line):
    return len(line.expandtabs(TAB_WIDTH))


def header_problems(path, lines):
    mark = COMMENT_MARKS[path.suffix]
    body = [line for line in lines if not line.startswith("#!")]
    first = next((line for line in body if line.strip()), "")
    is_docstring = path.suffix == ".py" and first.startswith('"""')
    if not (first.startswith(mark) or is_docstring):
        return ["no header line saying what the file is for"]
    if is_docstring and first.count('"""') < 2:
        return ["header is more than one line"]
    after = body[body.index(first) + 1] if body.index(first) + 1 < len(body) else ""
    if first.startswith(mark) and after.startswith(mark) and not is_docstring:
        return ["header is more than one line"]
    return []


def comment_problems(path, lines):
    mark = COMMENT_MARKS[path.suffix]
    problems = []
    run = 0
    for number, line in enumerate(lines, 1):
        text = line.strip()
        is_comment = text.startswith(mark) and number > 2
        run = run + 1 if is_comment else 0
        if run == MAX_COMMENT_RUN + 1:
            problems.append(f"{number}: comment longer than {MAX_COMMENT_RUN} lines")
        if is_comment and HISTORY.search(text):
            problems.append(f"{number}: comment tells history or leaves a note")
        if is_comment and path.suffix in (".gd", ".py") and DEAD_CODE.match(line):
            problems.append(f"{number}: commented-out code")
    return problems


def line_problems(lines):
    return [f"{n}: line is {width(line)} columns" for n, line in enumerate(lines, 1)
            if width(line) > MAX_COLUMNS]


def gd_functions(lines):
    start = None
    for number, line in enumerate(lines + ["end"], 1):
        top_level = line and not line[0].isspace() and not line.startswith("#")
        if top_level and start is not None:
            yield start, lines[start[0]:number - 1]
            start = None
        match = GD_FUNCTION.match(line)
        if match:
            start = (number, match.group(2))


def gd_depth(body):
    deepest = 0
    open_brackets = 0
    for line in body:
        text = line.strip()
        if text and not text.startswith("#") and open_brackets == 0:
            deepest = max(deepest, len(line) - len(line.lstrip("\t")))
        open_brackets += sum(text.count(c) for c in "([{") - sum(text.count(c) for c in ")]}")
        open_brackets = max(open_brackets, 0)
    return deepest


def reach_problems(lines):
    problems = []
    for number, line in enumerate(lines, 1):
        code = line.split("#")[0]
        reaches = [m for m in PRIVATE_REACH.finditer(code) if m.group(1) not in OWN]
        if reaches:
            problems.append(f"{number}: reaches into another object's private member")
    return problems


def gd_problems(lines):
    problems = reach_problems(lines)
    for (number, name), body in gd_functions(lines):
        length = sum(1 for line in body if line.strip())
        locals_count = sum(1 for line in body if line.strip().startswith("var "))
        if length > MAX_FUNCTION_LINES:
            problems.append(f"{number}: {name}() is {length} lines")
        if gd_depth(body) > MAX_DEPTH:
            problems.append(f"{number}: {name}() nests {gd_depth(body)} levels")
        if locals_count > MAX_LOCALS:
            problems.append(f"{number}: {name}() has {locals_count} locals")
    return problems


def py_depth(node, depth=1):
    deepest = depth
    for child in ast.iter_child_nodes(node):
        if isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef, ast.Lambda)):
            continue
        step = 1 if isinstance(child, PY_NESTING) else 0
        deepest = max(deepest, py_depth(child, depth + step))
    return deepest


def py_locals(function):
    names = set()
    for node in ast.walk(function):
        if isinstance(node, ast.Name) and isinstance(node.ctx, ast.Store):
            names.add(node.id)
    return len(names)


def py_problems(text):
    problems = []
    for node in ast.walk(ast.parse(text)):
        if not isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            continue
        length = node.end_lineno - node.lineno + 1
        if length > MAX_FUNCTION_LINES:
            problems.append(f"{node.lineno}: {node.name}() is {length} lines")
        if py_depth(node) > MAX_DEPTH:
            problems.append(f"{node.lineno}: {node.name}() nests {py_depth(node)} levels")
        if py_locals(node) > MAX_LOCALS:
            problems.append(f"{node.lineno}: {node.name}() has {py_locals(node)} locals")
    return problems


def problems_in(path):
    text = path.read_text(encoding="utf-8")
    lines = text.split("\n")
    found = header_problems(path, lines) + comment_problems(path, lines) + line_problems(lines)
    if path.suffix == ".gd":
        found += gd_problems(lines)
    if path.suffix == ".py":
        found += py_problems(text)
    return found


def kind_of(problem):
    return re.sub(r"^\d+: ", "", re.sub(r"\w+\(\) ", "function ", problem)).split(" is ")[0]


def is_wanted(path, wanted):
    return not wanted or any(path == choice or choice in path.parents for choice in wanted)


def print_counts(title, counts):
    print(title)
    for name, count in counts:
        print(f"  {count:5}  {name}")


def main():
    wanted = [Path(arg).resolve() for arg in sys.argv[1:] if not arg.startswith("--")]
    quiet = "--summary" in sys.argv
    by_folder = Counter()
    by_kind = Counter()
    for path in source_files():
        if not is_wanted(path, wanted):
            continue
        relative = path.relative_to(ROOT)
        found = problems_in(path)
        by_kind.update(kind_of(problem) for problem in found)
        by_folder["/".join(relative.parts[:3])] += len(found)
        if not quiet:
            print("".join(f"{relative}:{problem}\n" for problem in found), end="")
    print_counts("\nby kind:", by_kind.most_common())
    print_counts("by folder:", [item for item in sorted(by_folder.items()) if item[1]])
    sys.exit(1 if by_kind else 0)


if __name__ == "__main__":
    main()
