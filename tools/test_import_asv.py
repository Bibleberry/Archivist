#!/usr/bin/env python3
"""Unit tests for tools/import_asv.py, on small synthetic USFX fragments.

    python3 -I tools/test_import_asv.py

Standard library only; no archive and no network needed. The full import is
checked separately by running the importer with --check (see README).
"""

import os
import sys
import unittest
import xml.etree.ElementTree as ET

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import import_asv as asv  # noqa: E402


def parse(body, code="GEN"):
    """Parses one book's USFX body and returns its chapters."""
    parser = asv.Parser()
    parser.run(ET.fromstring('<usfx><book id="%s">%s</book></usfx>' % (code, body)))
    return parser.books[0].chapters


def verse(number, text, code="GEN", chapter=1):
    return '<v id="%d" bcv="%s.%d.%d"/>%s<ve/>' % (number, code, chapter, number, text)


class NormalizeTests(unittest.TestCase):
    def test_collapses_whitespace_and_keeps_punctuation(self):
        text, spans = asv.normalize("  In the  beginning\n God created, the heavens.  ")
        self.assertEqual(text, "In the beginning God created, the heavens.")
        self.assertEqual(spans, [])

    def test_italic_spans_exclude_surrounding_space(self):
        raw = "and the earth was " + asv.ITALIC_ON + " waste " + asv.ITALIC_OFF + "and void"
        text, spans = asv.normalize(raw)
        self.assertEqual(text, "and the earth was waste and void")
        self.assertEqual([text[s:s + n] for s, n in spans], ["waste"])

    def test_line_breaks_are_kept_once(self):
        text, _ = asv.normalize("First line" + asv.LINE + " " + asv.LINE + "second line")
        self.assertEqual(text, "First line\nsecond line")

    def test_unbalanced_italics_fail(self):
        for raw in (asv.ITALIC_ON + "open", "closed" + asv.ITALIC_OFF, asv.ITALIC_ON + asv.ITALIC_ON + "x"):
            with self.assertRaises(asv.ImportError_):
                asv.normalize(raw)


class ParserTests(unittest.TestCase):
    def test_verses_keep_boundaries_and_order(self):
        chapters = parse('<c id="1"/><p style="p">' + verse(1, "One.") + verse(2, "Two <add>words</add> here.") + "</p>")
        self.assertEqual([v["v"] for v in chapters[0]], [1, 2])
        self.assertEqual(chapters[0][1]["text"], "Two words here.")
        self.assertEqual(chapters[0][1]["italic"], [[4, 5]])
        self.assertTrue(chapters[0][0]["para"])

    def test_strongs_numbers_are_dropped(self):
        chapters = parse('<c id="1"/><p style="p">' + verse(1, '<w s="H7225">In the beginning</w> God.') + "</p>")
        self.assertEqual(chapters[0][0]["text"], "In the beginning God.")

    def test_psalm_title_is_a_heading_before_verse_one(self):
        chapters = parse('<c id="1"/><d>A Psalm of David.</d><q style="q1">' + verse(1, "Jehovah is my shepherd;", "PSA")
                         + "</q>", code="PSA")
        first = chapters[0][0]
        self.assertEqual(first["before"], [{"kind": "title", "text": "A Psalm of David."}])
        self.assertEqual(first["text"], "Jehovah is my shepherd;")
        self.assertTrue(first["poetry"])

    def test_title_inside_a_verse_stays_in_its_text(self):
        chapters = parse('<c id="1"/><q style="q1"><v id="1" bcv="HAB.1.1"/>He maketh my feet.</q>'
                         '<d>For the Chief Musician.</d><ve/>', code="HAB")
        self.assertEqual(chapters[0][0]["text"], "He maketh my feet.\nFor the Chief Musician.")
        self.assertNotIn("before", chapters[0][0])

    def test_selah_bracket_is_kept_literally(self):
        chapters = parse('<c id="1"/><q style="q1">' + verse(1, 'Thy blessing be upon thy people. <qs>[Selah</qs>', "PSA")
                         + "</q>", code="PSA")
        self.assertEqual(chapters[0][0]["text"], "Thy blessing be upon thy people. [Selah")

    def test_omitted_verse_keeps_its_number_and_the_note(self):
        note = ('<f caller="+"><fr>1:2</fr><ft>Many authorities insert v. 2.</ft>'
                '<fqa>An inserted sentence.</fqa></f>')
        chapters = parse('<c id="1"/><p style="p">' + verse(1, "One.", "MAT") + verse(2, note, "MAT") + verse(3, "Three.", "MAT")
                         + "</p>", code="MAT")
        omitted = chapters[0][1]
        self.assertEqual(omitted["v"], 2)
        self.assertEqual(omitted["text"], "")
        self.assertTrue(omitted["omitted"])
        self.assertEqual(omitted["notes"], [{"parts": [
            {"kind": "text", "text": "Many authorities insert v. 2."},
            {"kind": "alternative", "text": "An inserted sentence."}]}])
        self.assertEqual(chapters[0][2]["text"], "Three.")

    def test_book_division_and_section_headings(self):
        chapters = parse('<c id="1"/><p style="ms1">BOOK I</p><p style="qc">ALEPH.</p><q style="q1">'
                         + verse(1, "Blessed.", "PSA") + "</q>", code="PSA")
        self.assertEqual(chapters[0][0]["before"], [{"kind": "division", "text": "BOOK I"},
                                                    {"kind": "section", "text": "ALEPH."}])


class AnomalyTests(unittest.TestCase):
    def assertFails(self, body, fragment, code="GEN"):
        with self.assertRaises(asv.ImportError_) as caught:
            parse(body, code)
        self.assertIn(fragment, str(caught.exception))

    def test_skipped_verse(self):
        self.assertFails('<c id="1"/><p style="p">' + verse(1, "One.") + verse(3, "Three.") + "</p>", "where 2 was expected")

    def test_skipped_chapter(self):
        self.assertFails('<c id="2"/><p style="p">' + verse(1, "One.", chapter=2) + "</p>", "chapter '2' where 1 was expected")

    def test_mismatched_bcv(self):
        self.assertFails('<c id="1"/><p style="p"><v id="1" bcv="GEN.2.1"/>One.<ve/></p>', "bcv attribute")

    def test_empty_verse_without_note(self):
        self.assertFails('<c id="1"/><p style="p">' + verse(1, "") + "</p>", "empty verse with no note")

    def test_note_on_a_verse_with_text(self):
        note = '<f caller="+"><fr>1:1</fr><ft>A note.</ft></f>'
        self.assertFails('<c id="1"/><p style="p">' + verse(1, "Text." + note) + "</p>", "a note on a verse with text")

    def test_unknown_markup(self):
        self.assertFails('<c id="1"/><p style="p">' + verse(1, "One <nd>LORD</nd>.") + "</p>", "unexpected inline <nd>")

    def test_unknown_block(self):
        self.assertFails('<c id="1"/><table/>', "unexpected <table")

    def test_text_outside_a_verse(self):
        self.assertFails('<c id="1"/><p style="p">Stray words.' + verse(1, "One.") + "</p>", "outside any verse")

    def test_unknown_book(self):
        with self.assertRaises(asv.ImportError_):
            asv.Parser().run(ET.fromstring('<usfx><book id="XYZ"/></usfx>'))

    def test_incomplete_canon(self):
        with self.assertRaises(asv.ImportError_) as caught:
            asv.parse_usfx('<usfx><book id="GEN"><c id="1"/><p style="p">' + verse(1, "One.") + "</p></book></usfx>")
        self.assertIn("66-book canon", str(caught.exception))


class OutputTests(unittest.TestCase):
    def test_canon_table(self):
        self.assertEqual(len(asv.BOOKS), 66)
        keys = [entry[1] for entry in asv.BOOKS]
        self.assertEqual(len(set(keys)), 66)
        self.assertEqual(keys[0], "genesis")
        self.assertEqual(keys[38], "malachi")
        self.assertEqual(keys[39], "matthew")
        self.assertEqual(sum(entry[4] for entry in asv.BOOKS), 1189)
        for key in keys:
            self.assertRegex(key, r"^[a-z0-9]+$")

    def test_render_is_valid_json_one_verse_per_line(self):
        import json
        book = asv.Book("GEN")
        book.chapters = [[{"v": 1, "text": "One.", "para": True}, {"v": 2, "text": "Two."}]]
        corpus = {"schema_version": 1, "id": "x", "books": [{"key": "genesis", "name": "Genesis", "chapters": book.chapters}]}
        text = asv.render(corpus)
        self.assertEqual(json.loads(text), corpus)
        self.assertIn('        {"v": 2, "text": "Two."}\n', text)


if __name__ == "__main__":
    unittest.main()
