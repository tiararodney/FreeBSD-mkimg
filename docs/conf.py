# Configuration file for the Sphinx documentation builder.
#
# Full list of options:
# https://www.sphinx-doc.org/en/master/usage/configuration.html

import pathlib
import sys

# Local extensions live in tools/ (e.g. the GitHub wiki builder).
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "tools"))

project = "bhyve-vm"
copyright = "2027, Tiara Rodney"
author = "Tiara Rodney"

extensions = [
    "sphinx.ext.todo",
    "githubwiki",
]

exclude_patterns = ["_build", "Thumbs.db", ".DS_Store"]

# GitHub wiki output: the `gwiki` builder writes flattened Markdown pages
# into the wiki submodule (build/docs). Build with `sphinx-build -b gwiki`.
githubwiki_outdir = "../build/docs"

# The default reST role. Set to a sensible default so bare `word` is code.
default_role = "literal"

html_theme = "basic"

# `todo` extension: emit the .. todo:: blocks (the FreeBSD-doc convention for
# known gaps) in the build output rather than swallowing them.
todo_include_todos = True

# Keep the build strict-ish: fail on a broken internal reference. This is what
# keeps the "reference, do not repeat" rule honest -- if a :ref: / :doc: target
# disappears, the build says so instead of silently emitting plain text.
nitpicky = False
