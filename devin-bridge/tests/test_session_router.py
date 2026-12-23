from __future__ import annotations

import re
from pathlib import Path

import pytest

from app.models import SessionCategory
from app.search.normalizer import has_japanese, hamming_distance_hex, normalize_card_number, score_match
from app.search.session_router import DevinSessionRouter

SWIFT_SERVICE = (
    Path(__file__).resolve().parents[2]
    / "PokeVaultUltra" / "Services" / "Scanner" / "DevinCardExpertService.swift"
)


def test_only_fr_jp_categories_exist():
    values = {c.value for c in SessionCategory}
    assert values == {"cards_fr", "cards_jp", "sealed_fr", "sealed_jp", "grading"}
    assert not any("kr" in v for v in values)


@pytest.mark.parametrize(
    ("ocr", "hint", "sealed", "expected"),
    [
        ("Dracaufeu ex 199/165", "FR", False, SessionCategory.cards_fr),
        ("リザードン ex", "", False, SessionCategory.cards_jp),
        ("Display 151", "JP", True, SessionCategory.sealed_jp),
        ("Coffret Ultra Premium", "", True, SessionCategory.sealed_fr),
        ("Pikachu", "jp", False, SessionCategory.cards_jp),
    ],
)
def test_infer_category_routes_fr_and_jp(ocr, hint, sealed, expected):
    assert DevinSessionRouter().infer_category(ocr, hint, sealed) == expected


def test_grading_reuses_fr_session_and_respawn_flag():
    router = DevinSessionRouter()
    assert router.DEFAULT_SESSIONS[SessionCategory.grading] == router.DEFAULT_SESSIONS[SessionCategory.cards_fr]
    for _ in range(39):
        assert router.route(SessionCategory.cards_jp)["needs_respawn"] is False
    last = router.route(SessionCategory.cards_jp)
    assert last["requests_handled"] == 40
    assert last["needs_respawn"] is True


def test_swift_and_python_session_ids_are_identical():
    """The iOS app and the bridge must target the same 4 Devin sessions."""
    source = SWIFT_SERVICE.read_text(encoding="utf-8")
    swift_ids = dict(re.findall(r'case \.(fr|jp|sealedFR|sealedJP): return "([0-9a-f]{32})"', source))
    python_ids = DevinSessionRouter.DEFAULT_SESSIONS
    assert swift_ids == {
        "fr": python_ids[SessionCategory.cards_fr],
        "jp": python_ids[SessionCategory.cards_jp],
        "sealedFR": python_ids[SessionCategory.sealed_fr],
        "sealedJP": python_ids[SessionCategory.sealed_jp],
    }


def test_normalizer_helpers():
    assert normalize_card_number("n° 199 / 165") == "199/165"
    assert normalize_card_number("sv045") == "SV045"
    assert has_japanese("ピカチュウ") is True
    assert has_japanese("Pikachu") is False
    assert hamming_distance_hex("ff", "fe") == 1
    assert hamming_distance_hex("", "ff") == 64
    assert hamming_distance_hex("zz", "ff") == 64


def test_score_match_prefers_exact_name_and_number():
    exact = score_match("Dracaufeu ex", "199/165", "Dracaufeu ex", "199/165")
    partial = score_match("Dracaufeu", "199/165", "Dracaufeu ex", "199/165")
    wrong = score_match("Pikachu", "025/165", "Dracaufeu ex", "199/165")
    assert exact >= partial > wrong
