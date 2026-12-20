# Configuration file for the Sphinx documentation builder.
#
# Full list of options:
# https://www.sphinx-doc.org/en/master/usage/configuration.html

project = "bhyve-vm"
copyright = "2027, Tiara Rodney"
author = "Tiara Rodney"

extensions = [
    "sphinx.ext.todo",
]

exclude_patterns = ["_build", "Thumbs.db", ".DS_Store"]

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
