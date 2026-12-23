from __future__ import annotations

import re
import unicodedata


def normalize_text(raw: str) -> str:
    text = unicodedata.normalize("NFKD", raw or "")
    text = "".join(ch for ch in text if not unicodedata.combining(ch))
    text = re.sub(r"[^a-zA-Z0-9\uAC00-\uD7AF\u3040-\u30FF\u4E00-\u9FFF]+", " ", text)
    return " ".join(text.lower().split())


def normalize_card_number(raw: str) -> str:
    if not raw:
        return ""
    m = re.search(r"([a-zA-Z]{0,4}\d{1,4}\s*/\s*[a-zA-Z]{0,4}\d{1,4}|[a-zA-Z]{1,4}\d{2,4})", raw)
    if not m:
        return re.sub(r"\s+", "", raw).upper()
    return re.sub(r"\s+", "", m.group(1)).upper()


def has_japanese(text: str) -> bool:
    return any(0x3040 <= ord(ch) <= 0x30FF or 0x4E00 <= ord(ch) <= 0x9FFF for ch in (text or ""))


def has_hangul(text: str) -> bool:
    return any(0xAC00 <= ord(ch) <= 0xD7AF or 0x1100 <= ord(ch) <= 0x11FF for ch in (text or ""))


def hamming_distance_hex(h1: str, h2: str) -> int:
    if not h1 or not h2:
        return 64
    try:
        v1 = int(h1.strip(), 16)
        v2 = int(h2.strip(), 16)
        return (v1 ^ v2).bit_count()
    except ValueError:
        return 64


def ocr_cache_key(name: str, number: str) -> str:
    return f"card:ocr:{normalize_text(name)}:{normalize_card_number(number)}"


def score_match(query_name: str, query_number: str, cand_name: str, cand_number: str) -> float:
    qn = normalize_text(query_name)
    cn = normalize_text(cand_name)
    qnum = normalize_card_number(query_number)
    cnum = normalize_card_number(cand_number)

    score = 0.0
    if qnum and cnum:
        if qnum == cnum:
            score += 0.55
        elif qnum.split("/")[0].lstrip("0") == cnum.split("/")[0].lstrip("0"):
            score += 0.42

    if qn and cn:
        if qn == cn:
            score += 0.45
        elif qn in cn or cn in qn:
            score += 0.38
        else:
            q_tokens = set(qn.split())
            c_tokens = set(cn.split())
            if q_tokens and c_tokens:
                overlap = len(q_tokens & c_tokens) / max(len(q_tokens), len(c_tokens))
                score += 0.40 * overlap

    return min(0.99, round(score, 3))
