"""Adapt the GitHub-flavored pages in docs/ to the documentation site."""
import re

REPO = "https://github.com/companyjupiter/zig-aws-lib/blob/main/"
SWITCH = re.compile(r"(?m)^(English · \[한국어\]|\[English\])\([^)]*\)( · 한국어)?\n")


def on_page_markdown(markdown, page, **_):
    # The site has its own language switcher.
    markdown = SWITCH.sub("", markdown, count=1)
    # Files outside docs/ are not part of the site, so link to them on GitHub.
    return re.sub(r"\]\(\.\./", "](" + REPO, markdown)
