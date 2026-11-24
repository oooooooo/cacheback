"""Cut every $( ... ) of a bash script the way bash 3.2 does, and print the ones that do not parse.

bash 3.2 finds the end of a command substitution by counting parentheses and quotes, without
parsing what is inside: a case pattern's ")" ends it early, and a quote inside a here-document
in it is read as a quote. bash 4+ parses the inside, so its own -n misses both. Each cut body is
given to `bash -n`; a body cut in the wrong place does not parse. Prints "LINE: message" per
problem and exits 1 if there is any.
"""
import re
import subprocess
import sys

HEREDOC = re.compile(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\1")


def spans(src):
    """(start, end) of each $( ... ), found as bash 3.2 finds them.

    The stack holds what is open: "$(", "$((" (arithmetic), "(" and '"'. Inside double quotes
    only "$(", "$((", the closing quote and backslashes count.
    """
    out, stack, i, n = [], [], 0, len(src)
    while i < n:
        c = src[i]
        top = stack[-1][0] if stack else None
        if c == "\\":
            i += 2
            continue
        if top == '"':
            if c == '"':
                stack.pop()
            elif src.startswith("$((", i):
                stack.append(("$((", i)); i += 3; continue
            elif src.startswith("$(", i):
                stack.append(("$(", i)); i += 2; continue
            i += 1
            continue
        if c == "'":
            j = src.find("'", i + 1)
            i = (j if j >= 0 else n) + 1
            if j < 0:
                stack.append(("'", i))
            continue
        if c == '"':
            stack.append(('"', i))
        elif src.startswith("<<", i) and not any(k == "$(" for k, _ in stack):
            # Outside $( ) bash 3.2 reads a here-document body as text: skip it. Inside, it
            # does not, which is the bug this check is for.
            m = HEREDOC.match(src, i)
            if m:
                end = re.compile(r"^\t*" + re.escape(m.group(2)) + r"$", re.M).search(src, src.find("\n", i) + 1)
                if end:
                    i = end.end()
                    continue
        elif c == "#" and (i == 0 or src[i - 1] in " \t\n;"):
            j = src.find("\n", i)
            i = j if j >= 0 else n
            continue
        elif src.startswith("$((", i):
            stack.append(("$((", i)); i += 3; continue
        elif src.startswith("$(", i):
            stack.append(("$(", i)); i += 2; continue
        elif c == "(":
            stack.append(("(", i))
        elif c == ")" and stack:
            kind, start = stack.pop()
            if kind == "$((":
                i += 2
                continue
            if kind == "$(":
                out.append((start, i))
        i += 1
    return out, stack


def main(path):
    src = open(path).read()
    line = lambda p: src.count("\n", 0, p) + 1
    found, stack = spans(src)
    bad = 0
    for start, end in found:
        body = src[start + 2:end]
        r = subprocess.run(["bash", "-n", "-c", body], capture_output=True, text=True)
        if r.returncode != 0:
            bad += 1
            msg = r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "does not parse"
            print(f"{line(start)}: $( ) cut at line {line(end)} does not parse: {msg}")
    if stack:
        bad += 1
        where = stack[-1][1] if stack else 0
        print(f"{line(where)}: a $( ) or quote is never closed when read as bash 3.2 reads it")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
