"""Modify the synthetic five-slide T06 fixture with an independent OOXML editor."""

import argparse
from hashlib import sha256
from pathlib import Path

from pptx import Presentation
from pptx.chart.data import CategoryChartData


def check(source: Path, destination: Path) -> None:
    original_hash = sha256(source.read_bytes()).digest()
    deck = Presentation(source)
    assert len(deck.slides) == 5
    title = deck.slides[0].shapes[0].text_frame.paragraphs[0].runs[0]
    assert title.text == "Quarterly findings"
    title.text = "Revised field report"
    table = next(s.table for s in deck.slides[1].shapes if s.has_table)
    table.cell(1, 1).text = "21.7"
    chart = next(s.chart for s in deck.slides[3].shapes if s.has_chart)
    edited = CategoryChartData()
    edited.categories = [str(category.label) for category in chart.plots[0].categories]
    assert len(edited.categories) == 2
    edited.add_series(chart.series[0].name, (21.7, 19.3))
    chart.replace_data(edited)
    with destination.open("xb") as out:
        deck.save(out)
    reopened = Presentation(destination)
    assert reopened.slides[0].shapes[0].text == "Revised field report"
    assert next(s.table for s in reopened.slides[1].shapes if s.has_table).cell(1, 1).text == "21.7"
    assert tuple(next(s.chart for s in reopened.slides[3].shapes if s.has_chart).series[0].values) == (21.7, 19.3)
    assert sha256(source.read_bytes()).digest() == original_hash
    print("Five slides reopened. Title, table cell and chart series edits persisted. Source SHA-256 unchanged.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("new_copy", type=Path)
    args = parser.parse_args()
    check(args.source, args.new_copy)
