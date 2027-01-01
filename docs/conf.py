"""Configuration file for the Sphinx documentation builder.
"""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "_extensions"))

project = "freebsd-installer-bootstrap"
copyright = "2027, Tiara Rodney"
author = "Tiara Rodney"

extensions = [
    "sphinx.ext.todo",
    "githubwiki",
]

exclude_patterns = ["_build"]
githubwiki_outdir = "../build/docs"
markdown_uri_doc_suffix = ""
default_role = "literal"
html_theme = "basic"
todo_include_todos = True
nitpicky = False
