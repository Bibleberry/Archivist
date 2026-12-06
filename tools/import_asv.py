#!/usr/bin/env python3
"""Import the 1901 American Standard Version from eBible.org into Archivist.

Reads the eBible.org `eng-asv` USFX archive (eng-asv_usfx.zip) and writes the
indexed corpus `content/scripture/asv_1901.json` (docs/schema.md section 2). The
same edition's USFM archive and verse-per-line (VPL) archive, when given, are parsed
independently and compared verse by verse with the imported text. Python 3.9+,
standard library only; nothing is fetched from the network.

    python3 tools/import_asv.py --usfx eng-asv_usfx.zip --retrieved 2026-12-06 \
        --usfm eng-asv_usfm.zip --vpl eng-asv_vpl.zip

Add `--check` to compare a fresh import with the committed file instead of writing
it (exit status 1 if they differ). Any parse anomaly, unexpected markup, gap in the
numbering, empty verse without the edition's note, or disagreement with the other
distributions stops the import with a message and exit status 1. Nothing is ever
filled in, renumbered or substituted.

What is kept from the USFX (see docs/schema.md section 2 for the output format):
- the 66 canonical books, in order, under the documented book keys; the front
  matter (FRT) and the 1901 preface (INT) are not Scripture text and are skipped;
- every chapter and verse number exactly as the source numbers it;
- the verse text with its wording and punctuation; line breaks of poetry and of
  paragraphs that begin inside a verse; whether a verse begins a paragraph or stanza;
- words the edition supplies in italics (`add`) as character spans;
- unnumbered headings before a verse: Psalm titles (`d`), the five book divisions
  of the Psalms (`ms`) and the Hebrew letters of Psalm 119 (`qc`);
- the source's notes (`f`) on 16 verses that the ASV omits from its text: such a
  verse keeps its number, has empty text and is marked omitted, with the note.
Strong's numbers (`w s=`) are a modern addition by the distributor and are dropped.
"""

import argparse
import datetime
import hashlib
import io
import json
import re
import sys
import xml.etree.ElementTree as ET
import zipfile

SCHEMA_VERSION = 1
CORPUS_ID = "scripture_asv_1901"
TRANSLATION = "ASV_1901"
DEFAULT_OUTPUT = "content/scripture/asv_1901.json"
USFX_MEMBER = "eng-asv_usfx.xml"
VPL_MEMBER = "eng-asv_vpl.xml"

# USFX book code -> (canonical book key, display name, testament, chapters).
# Chapter counts are the standard 66-book Protestant canon, an inventory that does
# not come from this distribution and is checked against it.
BOOKS = [
    ("GEN", "genesis", "Genesis", "old", 50), ("EXO", "exodus", "Exodus", "old", 40),
    ("LEV", "leviticus", "Leviticus", "old", 27), ("NUM", "numbers", "Numbers", "old", 36),
    ("DEU", "deuteronomy", "Deuteronomy", "old", 34), ("JOS", "joshua", "Joshua", "old", 24),
    ("JDG", "judges", "Judges", "old", 21), ("RUT", "ruth", "Ruth", "old", 4),
    ("1SA", "1samuel", "1 Samuel", "old", 31), ("2SA", "2samuel", "2 Samuel", "old", 24),
    ("1KI", "1kings", "1 Kings", "old", 22), ("2KI", "2kings", "2 Kings", "old", 25),
    ("1CH", "1chronicles", "1 Chronicles", "old", 29), ("2CH", "2chronicles", "2 Chronicles", "old", 36),
    ("EZR", "ezra", "Ezra", "old", 10), ("NEH", "nehemiah", "Nehemiah", "old", 13),
    ("EST", "esther", "Esther", "old", 10), ("JOB", "job", "Job", "old", 42),
    ("PSA", "psalms", "Psalms", "old", 150), ("PRO", "proverbs", "Proverbs", "old", 31),
    ("ECC", "ecclesiastes", "Ecclesiastes", "old", 12), ("SNG", "songofsolomon", "Song of Solomon", "old", 8),
    ("ISA", "isaiah", "Isaiah", "old", 66), ("JER", "jeremiah", "Jeremiah", "old", 52),
    ("LAM", "lamentations", "Lamentations", "old", 5), ("EZK", "ezekiel", "Ezekiel", "old", 48),
    ("DAN", "daniel", "Daniel", "old", 12), ("HOS", "hosea", "Hosea", "old", 14),
    ("JOL", "joel", "Joel", "old", 3), ("AMO", "amos", "Amos", "old", 9),
    ("OBA", "obadiah", "Obadiah", "old", 1), ("JON", "jonah", "Jonah", "old", 4),
    ("MIC", "micah", "Micah", "old", 7), ("NAM", "nahum", "Nahum", "old", 3),
    ("HAB", "habakkuk", "Habakkuk", "old", 3), ("ZEP", "zephaniah", "Zephaniah", "old", 3),
    ("HAG", "haggai", "Haggai", "old", 2), ("ZEC", "zechariah", "Zechariah", "old", 14),
    ("MAL", "malachi", "Malachi", "old", 4),
    ("MAT", "matthew", "Matthew", "new", 28), ("MRK", "mark", "Mark", "new", 16),
    ("LUK", "luke", "Luke", "new", 24), ("JHN", "john", "John", "new", 21),
    ("ACT", "acts", "Acts", "new", 28), ("ROM", "romans", "Romans", "new", 16),
    ("1CO", "1corinthians", "1 Corinthians", "new", 16), ("2CO", "2corinthians", "2 Corinthians", "new", 13),
    ("GAL", "galatians", "Galatians", "new", 6), ("EPH", "ephesians", "Ephesians", "new", 6),
    ("PHP", "philippians", "Philippians", "new", 4), ("COL", "colossians", "Colossians", "new", 4),
    ("1TH", "1thessalonians", "1 Thessalonians", "new", 5), ("2TH", "2thessalonians", "2 Thessalonians", "new", 3),
    ("1TI", "1timothy", "1 Timothy", "new", 6), ("2TI", "2timothy", "2 Timothy", "new", 4),
    ("TIT", "titus", "Titus", "new", 3), ("PHM", "philemon", "Philemon", "new", 1),
    ("HEB", "hebrews", "Hebrews", "new", 13), ("JAS", "james", "James", "new", 5),
    ("1PE", "1peter", "1 Peter", "new", 5), ("2PE", "2peter", "2 Peter", "new", 3),
    ("1JN", "1john", "1 John", "new", 5), ("2JN", "2john", "2 John", "new", 1),
    ("3JN", "3john", "3 John", "new", 1), ("JUD", "jude", "Jude", "new", 1),
    ("REV", "revelation", "Revelation", "new", 22),
]
SKIPPED_BOOKS = {"FRT", "INT"}
# How one chapter of the book is named in a reference ("Psalm 23", "Genesis 1").
CHAPTER_LABELS = {"PSA": "Psalm"}

# Private-use sentinels marking structure while text is accumulated; whitespace is
# collapsed afterwards and the sentinels become line breaks and italic spans.
LINE = "\ue000"
ITALIC_ON = "\ue001"
ITALIC_OFF = "\ue002"

# Markup the importer understands. Anything else stops the import.
PARAGRAPH_STYLES = {"p", "m", "pi1", "nb"}
BOOK_TITLE_STYLES = {"mt", "mt1", "mt2", "mt3", "mt4"}
HEADING_STYLES = {"ms1": "division", "qc": "section"}


class ImportError_(Exception):
    pass


def fail(message):
    raise ImportError_(message)


def sha256_of(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def read_member(zip_path, suffix):
    with zipfile.ZipFile(zip_path) as archive:
        names = [name for name in archive.namelist() if name.endswith(suffix)]
        if len(names) != 1:
            fail("%s: expected exactly one member ending %s, found %s" % (zip_path, suffix, names))
        return names[0], archive.read(names[0]).decode("utf-8-sig")


def normalize(raw):
    """Collapses XML whitespace and turns sentinels into line breaks and spans."""
    text = re.sub(r"[ \t\r\n]+", " ", raw)
    text = text.replace(ITALIC_ON + " ", " " + ITALIC_ON).replace(" " + ITALIC_OFF, ITALIC_OFF + " ")
    text = re.sub(r" ?" + LINE + r"[ " + LINE + r"]*", LINE, text)
    text = text.strip(" " + LINE)
    text = re.sub(r" {2,}", " ", text)
    plain = []
    spans = []
    start = None
    for char in text:
        if char == ITALIC_ON:
            if start is not None:
                fail("nested italic span")
            start = len(plain)
        elif char == ITALIC_OFF:
            if start is None:
                fail("italic span closed twice")
            if len(plain) > start:
                spans.append([start, len(plain) - start])
            start = None
        elif char == LINE:
            plain.append("\n")
        else:
            plain.append(char)
    if start is not None:
        fail("italic span not closed")
    result = "".join(plain)
    for offset, length in spans:
        segment = result[offset:offset + length]
        if segment != segment.strip() or "\n" in segment:
            fail("italic span %r has surrounding space or a line break" % segment)
    return result, spans


class Book:
    def __init__(self, code):
        self.code = code
        self.chapters = []  # list of lists of verse dicts


class Parser:
    """Walks the USFX tree in document order, keeping verse boundaries."""

    def __init__(self):
        self.books = []
        self.book = None
        self.verse = None  # dict being filled, or None between verses
        self.raw = []  # raw text pieces of the open verse
        self.notes = []
        self.pending_headings = []
        self.pending_paragraph = False
        self.pending_poetry = False
        self.in_poetry_line = False
        self.where = ""

    # --- Events -------------------------------------------------------------------

    def run(self, root):
        if root.tag != "usfx":
            fail("root element is <%s>, not <usfx>" % root.tag)
        for child in root:
            if child.tag == "languageCode":
                if (child.text or "").strip() != "eng":
                    fail("language code is %r, not eng" % child.text)
            elif child.tag == "book":
                self.read_book(child)
            else:
                fail("unexpected top-level <%s>" % child.tag)
            self.check_tail(child)

    def read_book(self, element):
        code = element.get("id")
        if code in SKIPPED_BOOKS:
            return
        if code not in {entry[0] for entry in BOOKS}:
            fail("unknown book %r" % code)
        self.book = Book(code)
        self.books.append(self.book)
        self.where = code
        for child in element:
            self.read_block(child)
            self.check_tail(child)
        self.close_verse()
        if self.pending_headings:
            fail("%s ends with headings that precede no verse: %r" % (code, self.pending_headings))
        self.book = None

    def read_block(self, element):
        tag = element.tag
        style = element.get("style", "")
        if tag in ("id", "h", "toc"):
            return
        if tag == "c":
            self.start_chapter(element.get("id"))
        elif tag == "p" and style in BOOK_TITLE_STYLES:
            if self.book.chapters:
                fail("%s: book title after chapter 1" % self.where)
        elif tag == "p" and style in HEADING_STYLES:
            self.heading(HEADING_STYLES[style], element)
        elif tag == "p" and style in PARAGRAPH_STYLES:
            self.line_block(paragraph=style != "nb", poetry=False)
            self.read_inline(element)
        elif tag == "q" and style in ("q1", "q2", "q3"):
            self.line_block(paragraph=False, poetry=True)
            self.read_inline(element)
        elif tag == "b":
            if list(element) or (element.text or "").strip():
                fail("%s: blank line with content" % self.where)
            self.close_line_context()
            self.pending_paragraph = True
        elif tag == "d":
            if self.verse is not None and self.raw_has_text():
                # A title inside a verse (Habakkuk 3:19): part of the verse's text.
                self.raw.append(LINE)
                self.read_inline(element)
            else:
                self.heading("title", element)
        elif tag == "v":
            self.start_verse(element)
        elif tag == "ve":
            self.close_verse()
        else:
            fail("%s: unexpected <%s style=%r>" % (self.where, tag, style))

    def line_block(self, paragraph, poetry):
        """A new paragraph or poetry line begins."""
        if self.verse is not None and self.raw_has_text():
            self.raw.append(LINE)
            if paragraph:
                self.verse.setdefault("_breaks", 0)
        else:
            if paragraph:
                self.pending_paragraph = True
            self.pending_poetry = poetry
        self.in_poetry_line = poetry

    def close_line_context(self):
        self.in_poetry_line = False

    def read_inline(self, element):
        if element.text:
            self.text(element.text)
        for child in element:
            self.read_inline_child(child)
            if child.tail:
                self.text(child.tail)

    def read_inline_child(self, element):
        tag = element.tag
        if tag == "v":
            self.start_verse(element)
        elif tag == "ve":
            self.close_verse()
        elif tag == "w":
            if list(element):
                fail("%s: nested markup in <w>" % self.where)
            self.text(element.text or "")
        elif tag == "add":
            if list(element):
                fail("%s: nested markup in <add>" % self.where)
            self.require_verse("supplied words")
            self.raw.append(ITALIC_ON)
            self.text(element.text or "")
            self.raw.append(ITALIC_OFF)
        elif tag == "qs":
            if any(child.tag != "w" or list(child) for child in element):
                fail("%s: unexpected markup in <qs>" % self.where)
            self.require_verse("Selah")
            self.raw.append(" ")
            self.text("".join(element.itertext()))
        elif tag == "f":
            self.footnote(element)
        else:
            fail("%s: unexpected inline <%s>" % (self.where, tag))

    def text(self, text):
        if not text.strip():
            if self.verse is not None:
                self.raw.append(text)
            return
        self.require_verse("text %r" % text.strip()[:40])
        self.raw.append(text)

    def require_verse(self, what):
        if self.verse is None:
            fail("%s: %s outside any verse" % (self.where, what))

    def raw_has_text(self):
        return any(piece.strip() and piece not in (LINE, ITALIC_ON, ITALIC_OFF) for piece in self.raw)

    def heading(self, kind, element):
        if self.verse is not None:
            fail("%s: %s heading inside a verse" % (self.where, kind))
        pieces = [element.text or ""]
        for child in element:
            if list(child) or child.tag not in ("w", "add"):
                fail("%s: unexpected <%s> in a heading" % (self.where, child.tag))
            if child.tag == "add":
                pieces += [ITALIC_ON, child.text or "", ITALIC_OFF]
            else:
                pieces.append(child.text or "")
            pieces.append(child.tail or "")
        try:
            text, spans = normalize("".join(pieces))
        except ImportError_ as problem:
            fail("%s: heading: %s" % (self.where, problem))
        if not text or "\n" in text:
            fail("%s: empty or broken %s heading" % (self.where, kind))
        heading = {"kind": kind, "text": text}
        if spans:
            heading["italic"] = spans
        self.pending_headings.append(heading)

    def footnote(self, element):
        """A source note, kept apart from the verse text: its parts in order, each
        the note's own words ("text") or the reading it quotes ("alternative")."""
        self.require_verse("a note")
        note = {"parts": []}
        for child in element:
            text = re.sub(r"\s+", " ", "".join(child.itertext())).strip()
            if child.tag == "fr":
                note["ref"] = text
            elif child.tag in ("ft", "fqa"):
                note["parts"].append({"kind": "text" if child.tag == "ft" else "alternative", "text": text})
            else:
                fail("%s: unexpected <%s> in a note" % (self.where, child.tag))
            if (child.tail or "").strip():
                fail("%s: text between note parts" % self.where)
        if (element.text or "").strip() or not any(part["kind"] == "text" for part in note["parts"]):
            fail("%s: malformed note" % self.where)
        self.notes.append(note)

    def check_tail(self, element):
        if (element.tail or "").strip():
            fail("%s: text outside any block after <%s>: %r" % (self.where, element.tag, element.tail.strip()[:40]))

    # --- Structure ----------------------------------------------------------------

    def start_chapter(self, number):
        self.close_verse()
        expected = len(self.book.chapters) + 1
        if number != str(expected):
            fail("%s: chapter %r where %d was expected" % (self.book.code, number, expected))
        self.book.chapters.append([])
        self.where = "%s %s" % (self.book.code, number)

    def start_verse(self, element):
        self.close_verse()
        if not self.book.chapters:
            fail("%s: verse before chapter 1" % self.book.code)
        chapter = self.book.chapters[-1]
        number = element.get("id")
        expected = len(chapter) + 1
        if number != str(expected):
            fail("%s: verse %r where %d was expected (no verse may be skipped, bridged or renumbered)" % (
                self.where, number, expected))
        bcv = element.get("bcv")
        if bcv != "%s.%d.%d" % (self.book.code, len(self.book.chapters), expected):
            fail("%s:%s: bcv attribute %r does not match" % (self.where, number, bcv))
        self.verse = {"v": expected}
        if self.pending_paragraph or expected == 1:
            self.verse["para"] = True
        if self.pending_poetry or self.in_poetry_line:
            self.verse["poetry"] = True
        if self.pending_headings:
            self.verse["before"] = self.pending_headings
        self.pending_headings = []
        self.pending_paragraph = False
        self.pending_poetry = False
        self.raw = []
        self.notes = []
        chapter.append(self.verse)

    def close_verse(self):
        if self.verse is None:
            return
        where = "%s:%d" % (self.where, self.verse["v"])
        try:
            text, spans = normalize("".join(self.raw))
        except ImportError_ as problem:
            fail("%s: %s" % (where, problem))
        self.verse.pop("_breaks", None)
        if text:
            self.verse["text"] = text
            if spans:
                self.verse["italic"] = spans
            if self.notes:
                fail("%s: a note on a verse with text (not expected in this edition; handle it explicitly)" % where)
        else:
            # The edition omits this verse from its text and explains why in a note.
            if not self.notes:
                fail("%s: empty verse with no note" % where)
            self.verse["text"] = ""
            self.verse["omitted"] = True
            self.verse.pop("poetry", None)
        if self.notes:
            for note in self.notes:
                expected_ref = "%d:%d" % (len(self.book.chapters), self.verse["v"])
                if note.get("ref") != expected_ref:
                    fail("%s: note refers to %r" % (where, note.get("ref")))
                note.pop("ref")
            self.verse["notes"] = self.notes
        # Key order for a stable file.
        ordered = {key: self.verse[key] for key in ("v", "text", "italic", "para", "poetry", "before", "omitted", "notes")
                   if key in self.verse}
        self.verse.clear()
        self.verse.update(ordered)
        self.verse = None
        self.raw = []
        self.notes = []


def parse_usfx(xml_text):
    try:
        root = ET.fromstring(xml_text)
    except ET.ParseError as problem:
        fail("USFX is not well-formed XML: %s" % problem)
    parser = Parser()
    parser.run(root)
    by_code = {book.code: book for book in parser.books}
    expected = [entry[0] for entry in BOOKS]
    found = [book.code for book in parser.books]
    if found != expected:
        missing = [code for code in expected if code not in by_code]
        fail("books are not the 66-book canon in order (missing %s; found %s)" % (missing, found))
    for code, _key, _name, _testament, chapters in BOOKS:
        if len(by_code[code].chapters) != chapters:
            fail("%s has %d chapters; the canon has %d" % (code, len(by_code[code].chapters), chapters))
        for index, chapter in enumerate(by_code[code].chapters):
            if not chapter:
                fail("%s %d has no verses" % (code, index + 1))
    return parser.books


# --- Independent readings of the same edition ------------------------------------

def verse_as_plain(verse, brackets=True):
    """One verse as plain running text, as the other distributions give it: line
    breaks as spaces, and supplied words in [brackets] (USFM) or unmarked (VPL XML)."""
    text = verse["text"]
    if brackets:
        for offset, length in reversed(verse.get("italic", [])):
            text = text[:offset] + "[" + text[offset:offset + length] + "]" + text[offset + length:]
    return re.sub(r"\s+", " ", text).strip()


def compare_vpl(books, vpl_xml):
    """VPL (the XML file, with standard book codes): one <v b c v> element per verse,
    Psalm titles prefixed to verse 1, supplied words not marked, square brackets
    removed (the edition's own "[Selah" included), so brackets are not compared."""
    try:
        root = ET.fromstring(vpl_xml)
    except ET.ParseError as problem:
        fail("VPL XML is not well-formed: %s" % problem)
    theirs = [("%s %s:%s" % (v.get("b"), v.get("c"), v.get("v")), re.sub(r"\s+", " ", v.text or "").strip())
              for v in root.iter("v")]
    ours = []
    for book in books:
        for c, chapter in enumerate(book.chapters, 1):
            for verse in chapter:
                titles = [verse_as_plain(h, False) for h in verse.get("before", []) if h["kind"] == "title"]
                plain = " ".join(titles + [verse_as_plain(verse, False)]).strip()
                ours.append(("%s %d:%d" % (book.code, c, verse["v"]), plain))
    if len(theirs) != len(ours):
        fail("VPL has %d verses; the USFX import has %d" % (len(theirs), len(ours)))
    differences = []
    for (their_ref, their_text), (reference, plain) in zip(theirs, ours):
        if their_ref != reference:
            fail("VPL has %s where %s was expected" % (their_ref, reference))
        # The VPL XML drops square brackets, including the edition's own "[Selah".
        if their_text != plain.replace("[", "").replace("]", ""):
            differences.append("%s\n    USFX: %s\n    VPL:  %s" % (reference, plain, their_text))
    return len(ours), differences


USFM_MARKUP = [
    (re.compile(r"\\f .*?\\f\*"), ""),
    (re.compile(r"\\\+?w ([^|\\]*)\|[^\\]*\\\+?w\*"), r"\1"),
    (re.compile(r"\\add (.*?)\\add\*"), r"[\1]"),
    (re.compile(r"\\qs (.*?)\\qs\*"), r"\1"),
]


def parse_usfm(zip_path):
    """Verse texts from the USFM archive: {code: [[verse text, ...] per chapter]}."""
    books = {}
    codes = {entry[0] for entry in BOOKS}
    with zipfile.ZipFile(zip_path) as archive:
        for name in sorted(archive.namelist()):
            if not name.endswith(".usfm"):
                continue
            text = archive.read(name).decode("utf-8-sig")
            match = re.match(r"\\id (\S+)", text)
            if not match:
                fail("%s: no \\id" % name)
            code = match.group(1)
            if code in SKIPPED_BOOKS:
                continue
            if code not in codes or code in books:
                fail("%s: unexpected book %s" % (name, code))
            chapters = []
            verse = None
            for raw_line in text.splitlines():
                line = raw_line.strip()
                marker = re.match(r"\\(\w+)\s?(.*)", line)
                if not marker:
                    if line and verse is not None:
                        verse.append(line)
                    continue
                tag, rest = marker.group(1), marker.group(2)
                if tag == "c":
                    if int(rest.split()[0]) != len(chapters) + 1:
                        fail("%s: chapter %s out of order" % (code, rest))
                    chapters.append([])
                    verse = None
                elif tag == "v":
                    number, _, body = rest.partition(" ")
                    if int(number) != len(chapters[-1]) + 1:
                        fail("%s %d: verse %s out of order in the USFM" % (code, len(chapters), number))
                    verse = [body]
                    chapters[-1].append(verse)
                elif tag in ("d", "ms1", "qc", "mt1", "mt2", "mt3", "mt4", "h", "toc1", "toc2", "toc3", "id", "ide"):
                    # Headings: a Psalm title inside a verse (Habakkuk 3:19) stays in it.
                    if tag == "d" and verse is not None and "".join(verse).strip():
                        verse.append(rest)
                elif tag in ("p", "m", "nb", "pi", "pi1", "q", "q1", "q2", "q3", "b"):
                    if rest and verse is not None:
                        verse.append(rest)
                    elif rest:
                        fail("%s: text outside a verse: %r" % (code, rest[:40]))
                else:
                    fail("%s: unexpected USFM marker \\%s" % (code, tag))
            books[code] = [[" ".join(parts) for parts in chapter] for chapter in chapters]
    plain = {}
    for code, chapters in books.items():
        plain[code] = []
        for chapter in chapters:
            texts = []
            for body in chapter:
                for pattern, replacement in USFM_MARKUP:
                    body = pattern.sub(replacement, body)
                if "\\" in body:
                    fail("%s: unhandled USFM markup in %r" % (code, body[:60]))
                texts.append(re.sub(r"\s+", " ", body).strip())
            plain[code].append(texts)
    return plain


def compare_usfm(books, usfm):
    differences = []
    compared = 0
    for book in books:
        theirs = usfm.get(book.code)
        if theirs is None:
            fail("the USFM archive has no %s" % book.code)
        if [len(chapter) for chapter in theirs] != [len(chapter) for chapter in book.chapters]:
            fail("%s: the USFM verse inventory differs from the USFX" % book.code)
        for c, chapter in enumerate(book.chapters, 1):
            for verse in chapter:
                compared += 1
                plain = verse_as_plain(verse)
                if theirs[c - 1][verse["v"] - 1] != plain:
                    differences.append("%s %d:%d\n    USFX: %s\n    USFM: %s" % (
                        book.code, c, verse["v"], plain, theirs[c - 1][verse["v"] - 1]))
    return compared, differences


# --- Output ---------------------------------------------------------------------

def build_corpus(books, source):
    by_code = {book.code: book for book in books}
    out_books = []
    totals = {"books": 0, "chapters": 0, "verses": 0, "omitted_verses": 0, "headings": 0, "italic_spans": 0}
    for code, key, name, testament, _chapters in BOOKS:
        book = by_code[code]
        entry = {"key": key, "name": name, "code": code, "testament": testament}
        if code in CHAPTER_LABELS:
            entry["chapter_label"] = CHAPTER_LABELS[code]
        entry["chapters"] = book.chapters
        out_books.append(entry)
        totals["books"] += 1
        for chapter in book.chapters:
            totals["chapters"] += 1
            for verse in chapter:
                totals["verses"] += 1
                totals["omitted_verses"] += 1 if verse.get("omitted") else 0
                totals["headings"] += len(verse.get("before", []))
                totals["italic_spans"] += len(verse.get("italic", []))
    return {
        "schema_version": SCHEMA_VERSION,
        "id": CORPUS_ID,
        "translation": TRANSLATION,
        "title": "American Standard Version (1901)",
        "source": source,
        "counts": totals,
        "books": out_books,
    }


def render(corpus):
    """JSON with one verse per line, so changes review well."""
    head = {key: value for key, value in corpus.items() if key != "books"}
    lines = ["{"]
    for key, value in head.items():
        lines.append("  %s: %s," % (json.dumps(key), json.dumps(value, ensure_ascii=False, indent=None)))
    lines.append('  "books": [')
    for b, book in enumerate(corpus["books"]):
        meta = {key: value for key, value in book.items() if key != "chapters"}
        lines.append("    {" + json.dumps(meta, ensure_ascii=False)[1:-1] + ', "chapters": [')
        for c, chapter in enumerate(book["chapters"]):
            lines.append("      [")
            for v, verse in enumerate(chapter):
                comma = "," if v < len(chapter) - 1 else ""
                lines.append("        " + json.dumps(verse, ensure_ascii=False) + comma)
            lines.append("      ]" + ("," if c < len(book["chapters"]) - 1 else ""))
        lines.append("    ]}" + ("," if b < len(corpus["books"]) - 1 else ""))
    lines.append("  ]")
    lines.append("}")
    return "\n".join(lines) + "\n"


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--usfx", required=True, help="eng-asv_usfx.zip from eBible.org")
    parser.add_argument("--retrieved", required=True, help="date the archive was downloaded, YYYY-MM-DD")
    parser.add_argument("--usfm", help="eng-asv_usfm.zip, compared verse by verse")
    parser.add_argument("--vpl", help="eng-asv_vpl.zip, compared verse by verse")
    parser.add_argument("--expect-sha256", help="refuse an archive with another SHA-256")
    parser.add_argument("--output", default=DEFAULT_OUTPUT)
    parser.add_argument("--check", action="store_true", help="compare with --output instead of writing it")
    args = parser.parse_args(argv)
    try:
        datetime.date.fromisoformat(args.retrieved)
        digest = sha256_of(args.usfx)
        if args.expect_sha256 and digest != args.expect_sha256.lower():
            fail("%s has SHA-256 %s, not the expected %s" % (args.usfx, digest, args.expect_sha256))
        member, xml_text = read_member(args.usfx, USFX_MEMBER)
        source_date = None
        with zipfile.ZipFile(args.usfx) as archive:
            info = archive.getinfo(member)
            source_date = "%04d-%02d-%02d" % info.date_time[:3]
        books = parse_usfx(xml_text)
        source = {
            "distributor": "eBible.org",
            "edition": "eng-asv (American Standard Version (1901))",
            "details_url": "https://ebible.org/find/details.php?id=eng-asv",
            "archive_url": "https://ebible.org/Scriptures/eng-asv_usfx.zip",
            "archive_sha256": digest,
            "archive_member": member,
            "archive_member_date": source_date,
            "retrieved": args.retrieved,
            "rights": "Public domain. The distributor states: \"The American Standard Version of the Holy Bible is in the Public Domain. Copy freely.\" The 1901 edition's copyright (Thomas Nelson & Sons) has expired.",
            "importer": "tools/import_asv.py",
            "omitted_from_import": "Front matter (FRT) and the 1901 preface (INT); Strong's numbers added by the distributor.",
            "limitations": "Transcription by the distributor, not checked here against a printed 1901 page. The 1901 marginal notes are not in this distribution except the 16 notes on verses the text omits. Supplied words are marked as italic spans.",
        }
        corpus = build_corpus(books, source)
        counts = corpus["counts"]
        print("Imported %(books)d books, %(chapters)d chapters, %(verses)d verses "
              "(%(omitted_verses)d omitted by the edition, with its note), %(headings)d headings, "
              "%(italic_spans)d italic spans." % counts)
        print("Source archive SHA-256: %s (%s, dated %s)" % (digest, member, source_date))
        problems = []
        if args.usfm:
            compared, differences = compare_usfm(books, parse_usfm(args.usfm))
            print("USFM comparison: %d verses compared, %d differ." % (compared, len(differences)))
            problems += ["USFM differs: " + d for d in differences]
        if args.vpl:
            _name, vpl_text = read_member(args.vpl, VPL_MEMBER)
            compared, differences = compare_vpl(books, vpl_text)
            print("VPL comparison: %d verses compared, %d differ." % (compared, len(differences)))
            problems += ["VPL differs: " + d for d in differences]
        if problems:
            for problem in problems[:20]:
                print(problem, file=sys.stderr)
            fail("%d verses differ between distributions of the same edition" % len(problems))
        text = render(corpus)
        json.loads(text)
        if args.check:
            with open(args.output, encoding="utf-8") as handle:
                existing = handle.read()
            if existing != text:
                fail("%s differs from a fresh import" % args.output)
            print("%s matches a fresh import (SHA-256 %s)." % (args.output, hashlib.sha256(text.encode("utf-8")).hexdigest()))
        else:
            with open(args.output, "w", encoding="utf-8", newline="\n") as handle:
                handle.write(text)
            print("Wrote %s (%d bytes, SHA-256 %s)." % (args.output, len(text.encode("utf-8")),
                                                        hashlib.sha256(text.encode("utf-8")).hexdigest()))
    except ImportError_ as problem:
        print("IMPORT FAILED: %s" % problem, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
