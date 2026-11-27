"""Normalize math delimiters before handing Markdown to Pandoc."""

import re

# Protect code and escaped characters before looking for dollar delimiters.
TOKENS = re.compile(
    r"(?P<fence>^ {0,3}(?P<marker>`{3,}|~{3,})[^\n]*\n"
    r"[\s\S]*?(?:^ {0,3}(?P=marker)[`~]*[ \t]*(?=\n|\Z)|\Z))"
    r"|^(?: {4}|\t)[^\n]*"
    r"|(?P<ticks>`+)(?!`)[\s\S]*?(?<!`)(?P=ticks)(?!`)"
    r"|\\[^\n]"
    r"|(?<!\$)\$\$(?!\$)(?P<block>(?:\\.|[^$\\]|\$(?!\$))+?)\$\$(?!\$)"
    r"|(?<!\$)\$(?!\$)(?P<formula>(?:\\[^\n]|[^$\\\n])+?)\$(?![\d$])",
    re.MULTILINE,
)
YAML_HEADER = re.compile(r"\A---[ \t]*\n[\s\S]*?^(?:---|\.\.\.)[ \t]*(?=\n|\Z)", re.MULTILINE)


def normalize_markdown(text: str) -> str:
    text = text.replace("\r\n", "\n").replace("\r", "\n")

    def normalize(match: re.Match[str]) -> str:
        formula = (match.group("formula") or "").strip()
        if formula:
            return f"${formula}$"

        block = (match.group("block") or "").strip()
        if block:
            before = text[max(0, match.start() - 2):match.start()]
            after = text[match.end():match.end() + 2]
            prefix = "\n" * (2 - len(before) + len(before.rstrip("\n"))) if before else ""
            suffix = "\n" * (2 - len(after) + len(after.lstrip("\n"))) if after else ""
            return prefix + "$$\n" + block + "\n$$" + suffix

        return match.group()

    metadata = YAML_HEADER.match(text)
    pieces = []
    cursor = 0
    for match in TOKENS.finditer(text, metadata.end() if metadata else 0):
        pieces.extend((text[cursor:match.start()], normalize(match)))
        cursor = match.end()
    pieces.append(text[cursor:])
    return "".join(pieces)
