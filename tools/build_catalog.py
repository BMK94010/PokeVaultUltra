#!/usr/bin/env python3
"""KARDS Data Engine: builds the offline FR/KR card catalog with consensus quotes.

Output (in --out dir): kards_catalog.sqlite, kards_catalog.sqlite.zz (raw DEFLATE), manifest.json
Sources: TCGdex (cards + Cardmarket/TCGplayer price guide), PokeAPI CSV (localized Pokemon names),
Frankfurter (USD->EUR).
"""
import argparse, csv, hashlib, io, json, os, re, sqlite3, statistics, sys, time, zlib
import urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone

API = "https://api.tcgdex.net/v2"
UA = {"User-Agent": "KARDS-DataEngine/13.0 (+https://github.com/BMK94010/PokeVaultUltra)"}
FR_PREFIXES = ("30th", "me", "sv", "sm", "xy", "g1", "dc1", "bw", "dv1")
KR_PREFIXES = ("SM", "SV")
SCHEMA_VERSION = 3

# Share of the Japanese Cardmarket quote used to ESTIMATE a Korean print (no free KR price feed exists).
KR_RATIO = {"common": 0.50, "holo": 0.45, "art": 0.42, "chase": 0.52, "promo": 0.60}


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


def rarity_bucket(rarity, is_promo):
    r = (rarity or "").lower()
    if is_promo:
        return "promo"
    if any(k in r for k in ("special illustration", "illustration spéciale", "hyper", "secret", "gold",
                            "shiny ultra", "mega hyper")):
        return "chase"
    if "illustration" in r or "art rare" in r:
        return "art"
    if any(k in r for k in ("double", "ultra", "holo", "rare")):
        return "holo"
    return "common"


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
    return out  # language ids: 3 = Korean, 5 = French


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


KR_OFFICIAL_IMAGES = "https://pokemoncard.co.kr/public-assets/home/data/cards.image_www/data/wmimages"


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
    """Fills `image_source` for every card and finds a picture for the cards that have none.
    - Korean cards: the official Korean scan from pokemoncard.co.kr when it exists ("kr-official"),
      otherwise the Japanese print from TCGdex ("ja").
    - French cards without a scan: the same card in another language from TCGdex ("alt:en", "alt:es"...)."""
    for r in rows:
        r["image_source"] = ("ja" if r["image_url"] else "") if r["language"] == "kr" else ""

    def kr_block(set_id):
        if set_id.startswith("SV"):
            return "SV"
        if set_id.startswith("SM"):
            return "SM"
        return "S" if set_id.startswith("S") else "MEGA"

    def probe(r):
        number = r["local_id"].zfill(3) if r["local_id"].isdigit() else r["local_id"]
        url = f"{KR_OFFICIAL_IMAGES}/{kr_block(r['set_id'])}/{r['set_id']}/{r['set_id']}_{number}.webp"
        return r, url, url_exists(url)

    kr = [r for r in rows if r["language"] == "kr"]
    with ThreadPoolExecutor(max_workers=min(workers, 8)) as pool:
        for r, url, ok in pool.map(probe, kr):
            if ok:
                r["image_url"], r["image_source"] = url, "kr-official"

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


def build(out_dir, workers, limit_sets, priority_json=None):
    os.makedirs(out_dir, exist_ok=True)
    now = datetime.now(timezone.utc)
    names = load_species_names()
    rows, stats = [], {"fr": 0, "kr": 0, "kr_native": 0, "sets_fr": 0, "sets_kr": 0, "kr_sets_missing": []}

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

    # ---------- Korean: KR print where TCGdex has it, else the mirrored Japanese set ----------
    ko_sets = [s for s in get(f"{API}/ko/sets") if s["id"].upper().startswith(KR_PREFIXES)]
    if limit_sets:
        ko_sets = ko_sets[:limit_sets]
    for s in ko_sets:
        sid = urllib.parse.quote(s["id"])
        ko_sd = get(f"{API}/ko/sets/{sid}") or {}
        ko_ids = [c["id"] for c in ko_sd.get("cards") or []]
        ja_sd = get(f"{API}/ja/sets/{sid}") or {}
        ja_ids = [c["id"] for c in ja_sd.get("cards") or []]
        if not ko_ids and not ja_ids:
            stats["kr_sets_missing"].append(s["id"])
            continue
        stats["sets_kr"] += 1
        ko_by_local = {d.get("localId"): d for d in fetch_details("ko", ko_ids, workers)}
        ja_by_local = {d.get("localId"): d for d in fetch_details("ja", ja_ids, workers)}
        official = (s.get("cardCount") or {}).get("official") or 0
        for local in sorted(set(ko_by_local) | set(ja_by_local)):
            ko, ja = ko_by_local.get(local), ja_by_local.get(local)
            base = ko or ja
            dex = (base.get("dexId") or [None])[0] if len(base.get("dexId") or []) == 1 else None
            native = ko.get("name") if ko else localized_name(ja, names, 3)
            name_fr = localized_name(base, names, 5) or ""
            ja_cm = ((ja or {}).get("pricing") or {}).get("cardmarket") or {}
            c = consensus(ja_cm)
            is_promo = s["id"].upper().startswith(("SMP", "SVP"))
            ratio = KR_RATIO[rarity_bucket(base.get("rarity"), is_promo)]
            rows.append({
                "card_id": f"{s['id']}-{local}", "language": "kr", "canonical_id": f"dex{dex}" if dex else "",
                "block_id": (ko_sd.get("serie") or ja_sd.get("serie") or {}).get("id", ""),
                "set_id": s["id"], "set_code": s["id"].upper(), "set_name": s["name"], "set_total": official,
                "local_id": local or "", "normalized_number": norm_number(local),
                "name": native or (ja or {}).get("name") or "", "name_fr": name_fr,
                "name_native": 1 if native else 0,
                "category": base.get("category") or "", "rarity": base.get("rarity") or "",
                "variants": variants_of(base), "illustrator": base.get("illustrator") or "",
                "dex_id": dex, "image_url": image_of(ja) if ja else "",
                "price_low": c and round(c["low"] * ratio, 2), "price_market": c and round(c["market"] * ratio, 2),
                "price_mint": c and round(c["mint"] * ratio, 2), "price_reverse": None,
                "confidence": "C" if c else "", "liquidity": 0,
                "price_source": f"estimate:ja-cardmarket x{ratio:.2f}" if c else "",
                "price_updated": ja_cm.get("updated") or "",
            })
            stats["kr"] += 1
            stats["kr_native"] += 1 if native else 0
        print(f"[kr] {s['id']:10s} ko={len(ko_ids):3d} ja={len(ja_ids):3d}", flush=True)

    enrich_images(rows, workers)
    try:
        from kr_shop_prices import apply_kr_shop_prices
        apply_kr_shop_prices(rows, now)
    except Exception as e:
        print(f"[kr-shops] skipped: {e}", flush=True)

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
                 "cards_fr": stats["fr"], "cards_kr": stats["kr"]}.items():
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
        "cards_fr": stats["fr"], "cards_kr": stats["kr"], "sets_fr": stats["sets_fr"], "sets_kr": stats["sets_kr"],
        "kr_native_names": stats["kr_native"], "kr_sets_missing": stats["kr_sets_missing"],
        "priced_fr": priced("fr"), "priced_fr_A": priced("fr", "A"), "priced_fr_B": priced("fr", "B"),
        "priced_kr_estimated": priced("kr"),
        "sealed": len(sealed), "priced_sealed": sum(1 for r in sealed if r["price_market"]),
        "sealed_with_image": sum(1 for r in sealed if r["image_url"]),
        "sealed_with_exact_image": sum(1 for r in sealed if r["image_exact"]),
        "fr_without_image": sum(1 for r in rows if r["language"] == "fr" and not r["image_url"]),
        "kr_without_image": sum(1 for r in rows if r["language"] == "kr" and not r["image_url"]),
        "kr_official_images": sum(1 for r in rows if r["image_source"] == "kr-official"),
    }
    json.dump(manifest, open(os.path.join(out_dir, "manifest.json"), "w"), indent=2)
    print(json.dumps(manifest, indent=2))
    if priority_json:
        export_priority_json(rows, priority_json)
    if stats["fr"] < 1000 and not limit_sets:
        sys.exit("catalog suspiciously small, refusing to publish")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="build/catalog")
    ap.add_argument("--workers", type=int, default=24)
    ap.add_argument("--limit-sets", type=int, default=0, help="debug: only the first N sets per language")
    ap.add_argument("--priority-json", help="also rewrite the bundled PriorityBlocksCatalog.json at this path")
    a = ap.parse_args()
    build(a.out, a.workers, a.limit_sets, a.priority_json)
