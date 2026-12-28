#!/usr/bin/env python3
"""KARDS Data Engine: builds the offline FR/JP card catalog with consensus quotes.

Output (in --out dir): kards_catalog.sqlite, kards_catalog.sqlite.zz (raw DEFLATE), manifest.json
Sources: TCGdex (cards + Cardmarket price guide), TCGplayer via tcgcsv.com (Japanese prices + scans),
PokeAPI CSV (localized Pokemon names), Frankfurter (USD->EUR).
"""
import argparse, csv, hashlib, io, json, os, re, sqlite3, statistics, sys, time, zlib
import urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone

API = "https://api.tcgdex.net/v2"
UA = {"User-Agent": "KARDS-DataEngine/13.0 (+https://github.com/BMK94010/PokeVaultUltra)"}
FR_PREFIXES = ("30th", "me", "sv", "sm", "xy", "g1", "dc1", "bw", "dv1")
# Japanese catalog: TCGdex series "M" (Mega Evolution era).
JA_SERIES = "M"
TCGPLAYER_JAPAN = 85
SCHEMA_VERSION = 3



def get(url, tries=5):
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, timeout=40) as r:
                return json.loads(r.read())
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            time.sleep(1.5 * (i + 1))
        except Exception:
            time.sleep(1.5 * (i + 1))
    return None


def get_text(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8")


def pos(v):
    return float(v) if isinstance(v, (int, float)) and v > 0 else None


def consensus(cm, suffix=""):
    """Outlier-clamped weighted consensus of the Cardmarket price guide.
    Returns dict(low, market, mint, sources, spread) or None."""
    if not cm:
        return None
    raw = [(pos(cm.get("avg7" + suffix)), 0.45), (pos(cm.get("trend" + suffix)), 0.35),
           (pos(cm.get("avg30" + suffix)), 0.20)]
    vals = [(v, w) for v, w in raw if v]
    if not vals:
        single = pos(cm.get("avg" + suffix)) or pos(cm.get("avg1" + suffix))
        if not single:
            return None
        vals = [(single, 1.0)]
    med = statistics.median(v for v, _ in vals)
    kept = [(v, w) for v, w in vals if abs(v - med) <= 0.65 * med] or vals
    market = sum(v * w for v, w in kept) / sum(w for _, w in kept)
    hi, lo = max(v for v, _ in kept), min(v for v, _ in kept)
    floor = pos(cm.get("low" + suffix))
    quick = min(max(floor or 0.8 * market, 0.6 * market), 0.9 * market)
    mint = max(hi, 1.15 * market)
    return {"low": quick, "market": market, "mint": mint, "sources": len(kept),
            "spread": (hi - lo) / market if market else 0.0}


def grade(c, cm, now):
    """A: 3 agreeing sources refreshed < 7 days. B: direct Cardmarket quote. C: estimate."""
    if not c:
        return "C", 0
    fresh = False
    try:
        upd = datetime.fromisoformat(cm["updated"].replace("Z", "+00:00"))
        fresh = (now - upd).days < 7
    except Exception:
        pass
    liq = 0
    liq += 40 if pos(cm.get("avg1")) else 0      # sold within the last day
    liq += 30 if pos(cm.get("avg7")) else 0
    liq += 15 if pos(cm.get("avg30")) else 0
    liq += 15 if c["spread"] <= 0.25 else 0
    if c["sources"] >= 3 and c["spread"] <= 0.25 and fresh:
        return "A", liq
    return "B", liq


def variants_of(card):
    v = card.get("variants") or {}
    flags = [k for k in ("normal", "reverse", "holo", "firstEdition", "wPromo") if v.get(k)]
    return ",".join(flags)


LATIN_SUFFIX = re.compile(r"\s*((?:ex|EX|GX|V|VMAX|VSTAR|V-UNION|BREAK|LV\.X|◇)(?:\s*δ)?)$")


def localized_name(card, names, lang_id):
    """Pokemon name in the target language from the Pokedex id, keeping the mechanic suffix."""
    dex = card.get("dexId") or []
    if card.get("category") != "Pokemon" or len(dex) != 1:
        return None
    base = names.get((dex[0], lang_id))
    if not base:
        return None
    m = LATIN_SUFFIX.search(card.get("name") or "")
    sep = "-" if lang_id == 5 else ""
    return base + (sep + m.group(1) if m else "")


def load_species_names():
    url = "https://raw.githubusercontent.com/PokeAPI/pokeapi/master/data/v2/csv/pokemon_species_names.csv"
    out = {}
    for row in csv.DictReader(io.StringIO(get_text(url))):
        out[(int(row["pokemon_species_id"]), int(row["local_language_id"]))] = row["name"]
    return out  # language ids: 5 = French


def fetch_details(lang, ids, workers):
    def one(cid):
        return get(f"{API}/{lang}/cards/{urllib.parse.quote(cid)}")
    with ThreadPoolExecutor(max_workers=workers) as ex:
        return [d for d in ex.map(one, ids) if d]


CM_FILES = "https://downloads.s3.cardmarket.com/productCatalog"
SEALED_CATEGORIES = {
    "Pokémon Booster": "booster", "Pokémon Display": "display", "Pokémon Elite Trainer Boxes": "etb",
    "Pokémon Tins": "pokebox", "Pokémon Blisters": "blister", "Pokémon Box Set": "coffret",
    "Pokémon Theme Decks": "other", "Pokémon Trainer Kits": "other",
}


def sealed_category(name, cm_category):
    cat = SEALED_CATEGORIES.get(cm_category)
    low = name.lower()
    if cat == "display" and "bundle" in low:
        return "bundle"
    if cat == "blister" and "3-pack" in low:
        return "tripack"
    if cat == "blister" and "2-pack" in low:
        return "duopack"
    return cat


TCGCSV = "https://tcgcsv.com/tcgplayer"
_IMG_SYNONYMS = [
    (r"\bbooster pack\b", "booster"), (r"\bbooster box\b", "display"), (r"\bbooster display\b", "display"),
    (r"\belite trainer box\b", "etb"), (r"\bpokemon center\b", "pc"), (r"\bexclusive\b", ""),
    (r"\bcollection box\b", "collection"), (r"\bthree\b", "3"), (r"\bblister pack\b", "blister"),
]
_IMG_STOP = {"the", "pokemon", "tcg", "of", "and", "a", "box", "pack", "set", "version"}


def image_key(name):
    """Order-insensitive product name key shared by Cardmarket and TCGplayer wording."""
    n = name.lower().replace("é", "e").replace("&", " and ")
    n = re.sub(r"[\[\]\(\):,'’\.\-/!]", " ", n)
    n = re.sub(r"(\d)[ -]pack", r"\1pack", n)
    for pattern, repl in _IMG_SYNONYMS:
        n = re.sub(pattern, repl, n)
    return frozenset(t for t in n.split() if t not in _IMG_STOP)


def load_sealed_images(workers):
    """Product photo URLs from TCGplayer's public catalog (tcgcsv.com mirror): 3 = Pokémon, 85 = Pokémon Japan.
    Only exact name-key matches are kept, a wrong photo being worse than none."""
    index = {}
    for category in (3, 85):
        groups = (get(f"{TCGCSV}/{category}/groups") or {}).get("results") or []

        def fetch(group, category=category):
            return (get(f"{TCGCSV}/{category}/{group['groupId']}/products") or {}).get("results") or []

        with ThreadPoolExecutor(max_workers=min(workers, 6)) as pool:
            for products in pool.map(fetch, groups):
                for p in products:
                    fields = {e.get("name") for e in p.get("extendedData") or []}
                    if "Number" in fields or "Rarity" in fields:
                        continue  # single card
                    key = image_key(p.get("cleanName") or p.get("name") or "")
                    if key and p.get("productId"):
                        index.setdefault(key, f"https://tcgplayer-cdn.tcgplayer.com/product/{p['productId']}_in_1000x1000.jpg")
    return index


# Words that must be identical on both sides for an approximate photo match.
_IMG_STRICT = {"booster", "display", "etb", "tin", "blister", "collection", "bundle", "deck", "case", "3pack", "2pack",
               "1pack", "premium", "binder", "poster", "mini", "kit", "stadium", "battle", "build", "sleeved",
               "limited", "jumbo", "half", "pc", "ultra", "super", "special", "figure", "pin", "playmat", "coin"}


class SealedImageMatcher:
    """Exact name-key match first; otherwise the closest TCGplayer product with the same product-type words and
    the same numbers, when at least 70 % of the words overlap. Approximate matches are flagged as such."""

    def __init__(self, index):
        self.index = index
        self.by_token = {}
        for key, url in index.items():
            for token in key:
                if token not in _IMG_STRICT:
                    self.by_token.setdefault(token, []).append((key, url))

    @staticmethod
    def _numbers(key):
        return {t for t in key if any(ch.isdigit() for ch in t)}

    def match(self, name):
        key = image_key(name)
        if key in self.index:
            return self.index[key], 1
        if len(key) < 2:
            return "", 0
        best, best_score = "", 0.0
        seen = set()
        for token in key:
            for other, url in self.by_token.get(token, ()):
                if other in seen:
                    continue
                seen.add(other)
                if (key & _IMG_STRICT) != (other & _IMG_STRICT) or self._numbers(key) != self._numbers(other):
                    continue
                score = len(key & other) / len(key | other)
                if score > best_score:
                    best, best_score = url, score
        return (best, 0) if best_score >= 0.7 else ("", 0)


def url_exists(url):
    for attempt in range(3):
        try:
            req = urllib.request.Request(url, headers=UA, method="HEAD")
            with urllib.request.urlopen(req, timeout=20) as r:
                return r.status == 200 and "image" in (r.headers.get("content-type") or "")
        except urllib.error.HTTPError as e:
            if e.code in (403, 404):
                return False
            time.sleep(1 + attempt)
        except Exception:
            time.sleep(1 + attempt)
    return False


def enrich_images(rows, workers):
    """Finds a picture for the French cards without a scan: the same card in another language from TCGdex
    ("alt:en", "alt:es"...). Japanese pictures are resolved in `build` (TCGdex, TCGplayer, then the FR twin)."""
    missing = {}
    for r in rows:
        if r["language"] == "fr" and not r["image_url"]:
            missing.setdefault(r["set_id"], []).append(r)
    for set_id, cards in missing.items():
        for lang in ("en", "es", "it", "de", "pt"):
            todo = [r for r in cards if not r["image_url"]]
            if not todo:
                break
            detail = get(f"{API}/{lang}/sets/{urllib.parse.quote(set_id)}") or {}
            images = {c.get("localId"): c.get("image") for c in detail.get("cards") or [] if c.get("image")}
            for r in todo:
                if r["local_id"] in images:
                    r["image_url"], r["image_source"] = images[r["local_id"]] + "/high.webp", f"alt:{lang}"


def load_sealed(now, workers=8):
    """Real sealed products and quotes from Cardmarket's public daily catalog files (all languages pooled)."""
    products = get(f"{CM_FILES}/productList/products_nonsingles_6.json")
    guide = get(f"{CM_FILES}/priceGuide/price_guide_6.json")
    if not products or not guide:
        return []
    try:
        updated = datetime.strptime(guide["createdAt"], "%Y-%m-%dT%H:%M:%S%z").astimezone(timezone.utc) \
            .strftime("%Y-%m-%dT%H:%M:%S.000Z")
    except Exception:
        updated = ""
    prices = {g["idProduct"]: g for g in guide["priceGuides"]}
    by_exp = {}
    for p in products["products"]:
        by_exp.setdefault(p["idExpansion"], []).append(p)
    exp_names = {}
    for exp, items in by_exp.items():
        boosters = sorted((i["name"] for i in items if i["name"].endswith(" Booster")), key=len)
        if boosters:
            exp_names[exp] = boosters[0][: -len(" Booster")]
        else:
            exp_names[exp] = os.path.commonprefix([i["name"] for i in items]).strip(" :-") if len(items) > 1 else ""
    matcher = SealedImageMatcher(load_sealed_images(workers))
    out = []
    for p in products["products"]:
        cat = sealed_category(p["name"], p.get("categoryName"))
        if not cat:
            continue
        cm = dict(prices.get(p["idProduct"]) or {})
        cm["updated"] = updated
        c = consensus(cm)
        g, liq = grade(c, cm, now)
        image_url, image_exact = matcher.match(p["name"])
        out.append({
            "product_id": p["idProduct"], "name": p["name"], "category": cat,
            "expansion_id": p["idExpansion"], "expansion_name": exp_names.get(p["idExpansion"], ""),
            "price_low": c and round(c["low"], 2), "price_market": c and round(c["market"], 2),
            "price_mint": c and round(c["mint"], 2), "confidence": g if c else "", "liquidity": liq,
            "price_updated": updated, "date_added": (p.get("dateAdded") or "")[:10],
            "image_url": image_url, "image_exact": image_exact,
        })
    return out


def norm_number(local_id):
    s = (local_id or "").upper().strip()
    return s.lstrip("0") or "0" if s.isdigit() else s


def image_of(card):
    img = card.get("image")
    return f"{img}/high.webp" if img else ""


def export_priority_json(rows, path):
    """Regenerates the compact French catalog bundled in the app for the scanner (every card, not only ultra rares)."""
    try:
        codes = {e["s"]: e.get("sc") for e in json.load(open(path)) if e.get("sc")}
    except Exception:
        codes = {}
    out = []
    for r in rows:
        if r["language"] != "fr":
            continue
        img = r["image_url"][: -len("/high.webp")] if r["image_url"].endswith("/high.webp") else r["image_url"]
        out.append({"i": r["card_id"], "n": r["name"], "l": r["local_id"], "s": r["set_id"], "sn": r["set_name"],
                    "img": img or None, "r": r["rarity"] or None, "off": r["set_total"] or None,
                    "sc": codes.get(r["set_id"])})
    json.dump(out, open(path, "w"), ensure_ascii=False, separators=(",", ":"))
    print(f"priority json: {len(out)} cards -> {path}")


def usd_to_eur():
    rate = ((get("https://api.frankfurter.dev/v1/latest?from=USD&to=EUR") or {}).get("rates") or {}).get("EUR")
    return float(rate) if rate else None


def load_tcgplayer_japan(workers):
    """TCGplayer Japan market prices and scans (tcgcsv.com mirror), keyed by lower-case set code then number."""
    groups = (get(f"{TCGCSV}/{TCGPLAYER_JAPAN}/groups") or {}).get("results") or []
    groups = [g for g in groups if (g.get("abbreviation") or "").upper().startswith("M")]

    def fetch(group):
        gid = group["groupId"]
        products = (get(f"{TCGCSV}/{TCGPLAYER_JAPAN}/{gid}/products") or {}).get("results") or []
        prices = (get(f"{TCGCSV}/{TCGPLAYER_JAPAN}/{gid}/prices") or {}).get("results") or []
        by_product = {}
        for p in prices:
            if p.get("marketPrice") and (p["productId"] not in by_product or p.get("subTypeName") == "Holofoil"):
                by_product[p["productId"]] = p
        cards = {}
        for p in products:
            number = next((e.get("value") for e in p.get("extendedData") or [] if e.get("name") == "Number"), None)
            if not number:
                continue
            key = norm_number(number.split("/")[0])
            pr = by_product.get(p["productId"]) or {}
            image = (p.get("imageUrl") or "").replace("_200w.jpg", "_in_1000x1000.jpg")
            cards.setdefault(key, {"market": pos(pr.get("marketPrice")), "low": pos(pr.get("lowPrice")),
                                   "mid": pos(pr.get("midPrice")), "image": image})
        return group["abbreviation"].lower(), cards

    out = {}
    with ThreadPoolExecutor(max_workers=min(workers, 6)) as pool:
        for code, cards in pool.map(fetch, groups):
            out.setdefault(code, {}).update(cards)
    return out


def build(out_dir, workers, limit_sets, priority_json=None):
    os.makedirs(out_dir, exist_ok=True)
    now = datetime.now(timezone.utc)
    names = load_species_names()
    rows, stats = [], {"fr": 0, "jp": 0, "jp_linked_fr": 0, "sets_fr": 0, "sets_jp": 0, "jp_sets_missing": []}

    # ---------- French: every card of every present block ----------
    fr_sets = [s for s in get(f"{API}/fr/sets") if s["id"].lower().startswith(FR_PREFIXES)]
    if limit_sets:
        fr_sets = fr_sets[:limit_sets]
    for s in fr_sets:
        sd = get(f"{API}/fr/sets/{urllib.parse.quote(s['id'])}") or {}
        ids = [c["id"] for c in sd.get("cards") or []]
        if not ids:
            continue
        stats["sets_fr"] += 1
        serie = (sd.get("serie") or {}).get("id", "")
        official = (sd.get("cardCount") or {}).get("official") or 0
        for d in fetch_details("fr", ids, workers):
            cm = (d.get("pricing") or {}).get("cardmarket") or {}
            c = consensus(cm)
            rv = consensus(cm, "-holo")
            g, liq = grade(c, cm, now)
            dex = (d.get("dexId") or [None])[0] if len(d.get("dexId") or []) == 1 else None
            rows.append({
                "card_id": d["id"], "language": "fr", "canonical_id": f"dex{dex}" if dex else "",
                "block_id": serie, "set_id": s["id"], "set_code": (sd.get("tcgOnline") or s["id"]).upper(),
                "set_name": sd.get("name") or s["name"], "set_total": official,
                "local_id": d.get("localId") or "", "normalized_number": norm_number(d.get("localId")),
                "name": d.get("name") or "", "name_fr": d.get("name") or "", "name_native": 1,
                "category": d.get("category") or "", "rarity": d.get("rarity") or "",
                "variants": variants_of(d), "illustrator": d.get("illustrator") or "",
                "dex_id": dex, "image_url": image_of(d),
                "price_low": c and round(c["low"], 2), "price_market": c and round(c["market"], 2),
                "price_mint": c and round(c["mint"], 2),
                "price_reverse": rv and round(rv["market"], 2),
                "confidence": g if c else "", "liquidity": liq, "price_source": "cardmarket" if c else "",
                "price_updated": cm.get("updated") or "",
            })
            stats["fr"] += 1
        print(f"[fr] {s['id']:10s} {len(ids):4d} cards", flush=True)

    # ---------- Japanese: Mega Evolution era (series M), linked to its French twin ----------
    rate = usd_to_eur()
    fr_twins = {}
    for r in rows:
        if r["language"] == "fr" and r["dex_id"] and r["illustrator"]:
            key = (r["dex_id"], r["illustrator"])
            if key not in fr_twins or r["set_id"].startswith("me"):
                fr_twins[key] = r
    tcgp = load_tcgplayer_japan(workers)
    ja_sets = (get(f"{API}/ja/series/{JA_SERIES}") or {}).get("sets") or []
    if limit_sets:
        ja_sets = ja_sets[:limit_sets]
    for s in ja_sets:
        sd = get(f"{API}/ja/sets/{urllib.parse.quote(s['id'])}") or {}
        ids = [c["id"] for c in sd.get("cards") or []]
        if not ids:
            stats["jp_sets_missing"].append(s["id"])
            continue
        stats["sets_jp"] += 1
        official = (sd.get("cardCount") or {}).get("official") or 0
        tp_cards = tcgp.get(s["id"].lower(), {})
        for d in fetch_details("ja", ids, workers):
            local = d.get("localId") or ""
            dex = (d.get("dexId") or [None])[0] if len(d.get("dexId") or []) == 1 else None
            twin = fr_twins.get((dex, d.get("illustrator") or "")) if dex else None
            tp = tp_cards.get(norm_number(local)) or {}
            cm = (d.get("pricing") or {}).get("cardmarket") or {}
            price, source, conf, liq, updated = None, "", "", 0, ""
            if tp.get("market") and rate:
                usd = tp["market"]
                low = tp.get("low") or usd
                price = {"low": low * rate, "market": usd * rate, "mint": max(usd, tp.get("mid") or usd) * rate}
                source, conf, updated = "tcgplayer-usd", "B", now.strftime("%Y-%m-%d")
            else:
                c = consensus(cm)
                if c:
                    price = c
                    conf, liq = grade(c, cm, now)
                    source, updated = "cardmarket-jp", cm.get("updated") or ""
            image, image_source = image_of(d), ""
            if not image and tp.get("image"):
                image, image_source = tp["image"], "tcgplayer"
            if not image and twin and twin["image_url"]:
                image, image_source = twin["image_url"], "fr"
            rows.append({
                "card_id": d["id"], "language": "jp", "canonical_id": f"dex{dex}" if dex else "",
                "block_id": JA_SERIES, "set_id": s["id"], "set_code": s["id"].upper(),
                "set_name": sd.get("name") or s["name"], "set_total": official,
                "local_id": local, "normalized_number": norm_number(local),
                "name": d.get("name") or "",
                "name_fr": (twin or {}).get("name") or localized_name(d, names, 5) or "",
                "name_native": 1,
                "category": d.get("category") or "", "rarity": d.get("rarity") or "",
                "variants": variants_of(d), "illustrator": d.get("illustrator") or "",
                "dex_id": dex, "image_url": image, "image_source": image_source,
                "price_low": price and round(price["low"], 2), "price_market": price and round(price["market"], 2),
                "price_mint": price and round(price["mint"], 2), "price_reverse": None,
                "confidence": conf, "liquidity": liq, "price_source": source, "price_updated": updated,
            })
            stats["jp"] += 1
            stats["jp_linked_fr"] += 1 if twin else 0
        print(f"[jp] {s['id']:10s} {len(ids):4d} cards", flush=True)

    for r in rows:
        r.setdefault("image_source", "")
    enrich_images(rows, workers)

    # ---------- SQLite + FTS5 ----------
    db_path = os.path.join(out_dir, "kards_catalog.sqlite")
    if os.path.exists(db_path):
        os.remove(db_path)
    db = sqlite3.connect(db_path)
    cols = list(rows[0].keys())
    db.executescript(f"""
        CREATE TABLE cards (
            card_id TEXT NOT NULL, language TEXT NOT NULL, canonical_id TEXT NOT NULL DEFAULT '',
            block_id TEXT, set_id TEXT NOT NULL, set_code TEXT, set_name TEXT, set_total INTEGER,
            local_id TEXT, normalized_number TEXT, name TEXT NOT NULL, name_fr TEXT, name_native INTEGER,
            category TEXT, rarity TEXT, variants TEXT, illustrator TEXT, dex_id INTEGER, image_url TEXT,
            price_low REAL, price_market REAL, price_mint REAL, price_reverse REAL,
            confidence TEXT, liquidity INTEGER, price_source TEXT, price_updated TEXT, image_source TEXT,
            PRIMARY KEY (card_id, language));
        CREATE INDEX idx_cards_number ON cards(normalized_number);
        CREATE INDEX idx_cards_set ON cards(set_id, language);
        CREATE INDEX idx_cards_canonical ON cards(canonical_id);
        CREATE VIRTUAL TABLE cards_fts USING fts5(
            name, name_fr, set_name, set_code, local_id,
            content='cards', content_rowid='rowid', tokenize='unicode61 remove_diacritics 2');
        CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT);
        CREATE TABLE sealed (
            product_id INTEGER PRIMARY KEY, name TEXT NOT NULL, category TEXT NOT NULL,
            expansion_id INTEGER, expansion_name TEXT,
            price_low REAL, price_market REAL, price_mint REAL, confidence TEXT, liquidity INTEGER,
            price_updated TEXT, date_added TEXT, image_url TEXT, image_exact INTEGER);
        CREATE INDEX idx_sealed_exp ON sealed(expansion_id);
        CREATE VIRTUAL TABLE sealed_fts USING fts5(
            name, expansion_name, content='sealed', content_rowid='product_id',
            tokenize='unicode61 remove_diacritics 2');
    """)
    sealed = load_sealed(now, workers)
    if sealed:
        scols = list(sealed[0].keys())
        db.executemany(f"INSERT INTO sealed ({','.join(scols)}) VALUES ({','.join('?' * len(scols))})",
                       [[r[c] for c in scols] for r in sealed])
        db.execute("INSERT INTO sealed_fts(rowid, name, expansion_name) "
                   "SELECT product_id, name, expansion_name FROM sealed")
    db.executemany(f"INSERT OR REPLACE INTO cards ({','.join(cols)}) VALUES ({','.join('?' * len(cols))})",
                   [[r[c] for c in cols] for r in rows])
    db.execute("INSERT INTO cards_fts(rowid, name, name_fr, set_name, set_code, local_id) "
               "SELECT rowid, name, name_fr, set_name, set_code, local_id FROM cards")
    generated = now.strftime("%Y-%m-%dT%H:%M:%SZ")
    for k, v in {"schema_version": SCHEMA_VERSION, "generated_at": generated,
                 "cards_fr": stats["fr"], "cards_jp": stats["jp"]}.items():
        db.execute("INSERT INTO meta VALUES (?, ?)", (k, str(v)))
    db.commit()
    db.execute("VACUUM")
    db.close()

    raw = open(db_path, "rb").read()
    comp = zlib.compressobj(9, zlib.DEFLATED, -15)
    packed = comp.compress(raw) + comp.flush()
    open(db_path + ".zz", "wb").write(packed)
    priced = lambda lang, g=None: sum(1 for r in rows if r["language"] == lang and r["price_market"]
                                      and (g is None or r["confidence"] == g))
    manifest = {
        "schema_version": SCHEMA_VERSION, "generated_at": generated,
        "sha256": hashlib.sha256(packed).hexdigest(), "bytes": len(packed), "raw_bytes": len(raw),
        "cards_fr": stats["fr"], "cards_jp": stats["jp"], "sets_fr": stats["sets_fr"], "sets_jp": stats["sets_jp"],
        "jp_linked_fr": stats["jp_linked_fr"], "jp_sets_missing": stats["jp_sets_missing"],
        "priced_fr": priced("fr"), "priced_fr_A": priced("fr", "A"), "priced_fr_B": priced("fr", "B"),
        "priced_jp": priced("jp"),
        "priced_jp_tcgplayer": sum(1 for r in rows if r["price_source"] == "tcgplayer-usd"),
        "sealed": len(sealed), "priced_sealed": sum(1 for r in sealed if r["price_market"]),
        "sealed_with_image": sum(1 for r in sealed if r["image_url"]),
        "sealed_with_exact_image": sum(1 for r in sealed if r["image_exact"]),
        "fr_without_image": sum(1 for r in rows if r["language"] == "fr" and not r["image_url"]),
        "jp_without_image": sum(1 for r in rows if r["language"] == "jp" and not r["image_url"]),
        # Still required (non-optional) by KardsCatalogManifest in the shipped app.
        "cards_kr": 0, "sets_kr": 0, "priced_kr_estimated": 0,
    }
    json.dump(manifest, open(os.path.join(out_dir, "manifest.json"), "w"), indent=2)
    print(json.dumps(manifest, indent=2))
    if priority_json:
        export_priority_json(rows, priority_json)
    if (stats["fr"] < 1000 or stats["jp"] < 500) and not limit_sets:
        sys.exit("catalog suspiciously small, refusing to publish")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="build/catalog")
    ap.add_argument("--workers", type=int, default=24)
    ap.add_argument("--limit-sets", type=int, default=0, help="debug: only the first N sets per language")
    ap.add_argument("--priority-json", help="also rewrite the bundled PriorityBlocksCatalog.json at this path")
    a = ap.parse_args()
    build(a.out, a.workers, a.limit_sets, a.priority_json)
