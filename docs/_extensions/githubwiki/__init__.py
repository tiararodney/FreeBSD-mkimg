"""Sphinx extension: build the docs as a GitHub wiki.

Registers a ``gwiki`` builder that outputs Markdown the way GitHub's wiki
wants it. It extends the ``markdown`` builder from ``sphinx-markdown-builder``
and rewrites the output for the wiki's conventions.

GitHub renders subdirectories oddly in the wiki, so this builder flattens
the Sphinx doc tree into one flat set of ``*.md`` pages at the wiki root:

* Flattens nested names. ``concepts/image`` becomes ``concepts-image.md``.
* Renames the top-level landing page. ``index`` becomes ``Home.md``.
* Rewrites internal links to the flattened names, all at the wiki root.

Enable it in ``conf.py`` and build with ``-b gwiki``:

    import pathlib, sys
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "tools"))
    extensions = ["githubwiki", "sphinx_markdown_builder"]
    githubwiki_outdir = "../build/docs"   # the wiki submodule

Requires ``sphinx-markdown-builder`` (it registers the base ``markdown``
builder this one extends).
"""

from __future__ import annotations

import os
import re
from typing import Set

from docutils import nodes
from sphinx.application import Sphinx
from sphinx import addnodes

__version__ = "1.0.0"

# A generated-page link: [text](path), [text](path.md), or with #anchor.
_LINK_RE = re.compile(r"\]\((?P<target>[^)>\s#]+?)(?P<anchor>#[^)]*)?\)")


def _page(docname: str) -> str:
    """Map a doc name to its wiki page name. GitHub renders subdirectories
    oddly in the wiki, so flatten them with a hyphen: ``concepts/image``
    becomes ``concepts-image``. The top-level ``index`` becomes ``Home``,
    the wiki's landing page.
    """
    if docname == "index":
        return "Home"
    return docname.replace("/", "-")


class _Wiki:
    """Maps source doc names to flat wiki page names and rewrites links."""

    def __init__(self, docnames: Set[str]) -> None:
        self.map = {docname: _page(docname) for docname in docnames}

    def page(self, docname: str) -> str:
        return self.map.get(docname, _page(docname))

    def rewrite(self, text: str) -> str:
        """Point internal links at the flattened wiki page names.

        Every page lives at the wiki root after flattening. GitHub links to
        a wiki page by its name (no ``.md``), so drop the suffix here -- a
        ``.md`` link renders the raw file instead of the page.
        """

        def sub(match: re.Match) -> str:
            target = match.group("target")
            anchor = match.group("anchor") or ""
            if target.startswith(("http://", "https://", "mailto:")):
                return match.group(0)  # external; leave it
            rel = target.lstrip("./")
            if rel.endswith(".md"):
                rel = rel[:-3]
            if rel not in self.map:
                return match.group(0)  # not one of our pages
            return f"]({self.page(rel)}{anchor})"

        return _LINK_RE.sub(sub, text)


def _make_translator():
    from sphinx_markdown_builder.translator import MarkdownTranslator, pushing_context

    class GwikiTranslator(MarkdownTranslator):
        """Markdown translator that renders ``.. todo::`` blocks.

        The base translator has no ``todo_node`` handler, so todos are
        dropped with a warning. Render them as an admonition instead, so
        the known-gap notes survive into the wiki. ``@pushing_context``
        wires the matching ``depart_todo_node`` automatically.
        """

        @pushing_context
        def visit_todo_node(self, node):
            self._push_box("TODO")

    return GwikiTranslator


def _make_builder():
    from sphinx_markdown_builder.builder import MarkdownBuilder

    class GwikiBuilder(MarkdownBuilder):
        name = "gwiki"
        format = "gwiki"
        default_translator_class = _make_translator()

        def init(self):
            super().init()
            self._wiki = _Wiki(set(self.env.found_docs))

        def get_target_uri(self, docname: str, typ: str = None) -> str:
            return f"{self._wiki.page(docname)}{self.config.markdown_uri_doc_suffix}"

        def write_doc(self, docname: str, doctree: nodes.document):
            # Render with the base markdown writer, then write to the flattened
            # filename with internal links rewritten for the wiki.
            from sphinx_markdown_builder.builder import StringOutput

            self.current_doc_name = docname
            self.sec_numbers = self.env.toc_secnumbers.get(docname, {})
            self.writer.write(doctree, StringOutput(encoding="utf-8"))
            text = self._wiki.rewrite(self.writer.output)

            page = self._wiki.page(docname) + self.out_suffix
            out_filename = os.path.join(self.outdir, *page.split("/"))
            os.makedirs(os.path.dirname(out_filename) or ".", exist_ok=True)
            with open(out_filename, "w", encoding="utf-8") as fh:
                fh.write(text)

        def finish(self):
            super().finish()
            self._write_sidebar()

        def _write_sidebar(self):
            """Write ``_Sidebar.md`` so the wiki sidebar shows readable titles

            GitHub builds its sidebar from page filenames (the flattened
            slugs). A ``_Sidebar.md`` page overrides that with custom
            content. Build it from the toctree structure and each page's
            H1 title, grouped by section.
            """
            import io as _io

            # page name -> title (from the first heading in its doctree)
            titles = {}
            for docname in self.env.found_docs:
                doctree = self.env.get_doctree(docname)
                for node in doctree.findall(nodes.title):
                    titles[self._wiki.page(docname)] = node.astext()
                    break

            lines = ["**FreeBSD Installer Image Recipe**", ""]
            self._toc_lines(self.env.config.root_doc, lines, titles, depth=0)
            sidebar = "\n".join(lines).rstrip() + "\n"
            with _io.open(os.path.join(self.outdir, "_Sidebar.md"), "w", encoding="utf-8") as fh:
                fh.write(sidebar)

        def _toc_lines(self, docname, lines, titles, depth):
            """Emit one sidebar bullet per toctree entry (recursively)."""
            doctree = self.env.get_doctree(docname)
            for toctree in doctree.findall(addnodes.toctree):
                for entry in toctree.get("entries", []):
                    # entries are (title, docname) pairs.
                    child = entry[1] if len(entry) > 1 else entry[0]
                    if not child or child not in self._wiki.map:
                        continue
                    page = self._wiki.page(child)
                    title = titles.get(page, page)
                    indent = "  " * depth
                    lines.append(f"{indent}* [{title}]({page})")
                    self._toc_lines(child, lines, titles, depth + 1)

    return GwikiBuilder


def setup(app: Sphinx):
    # The base markdown builder must be loaded so its config values and
    # writer exist. Importing it registers them via its own setup().
    app.setup_extension("sphinx_markdown_builder")
    app.add_config_value("githubwiki_outdir", "../build/docs", "env")
    app.add_builder(_make_builder())
    return {
        "version": __version__,
        "parallel_read_safe": True,
        "parallel_write_safe": True,
    }
