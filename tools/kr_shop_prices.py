"""Live Korean singles price harvester from verified Shopify boutiques.

Used by tools/build_catalog.py (daily GitHub Actions catalog refresh) and can also
patch an existing kards_catalog.sqlite.zz in place.
"""
import hashlib
import json
import os
import re
import sqlite3
import ssl
import statistics
import urllib.request
import zlib
from collections import defaultdict
from datetime import datetime, timezone

CTX = ssl.create_default_context()
CTX.check_hostname = False
CTX.verify_mode = ssl.CERT_NONE
HEADERS = {"User-Agent": "KARDSCatalog/1.0 (+https://github.com/BMK94010/PokeVaultUltra)"}

# Approximate EUR conversion rates for non-EUR shops
FX_TO_EUR = {"EUR": 1.0, "GBP": 1.18, "USD": 0.92}

# Verified accessible Shopify Korean-singles collections
KR_SHOPIFY_SHOPS = [
    ("Pikadisplay", "https://pikadisplay.com/collections/cartes-a-l-unites-pokemon-coreen/products.json", "EUR"),
    ("PramsTCG", "https://pramstcg.fr/collections/cartes/products.json", "EUR"),
    ("Quest Corner", "https://questcorner.fr/collections/cartes-pokemon-coreennes-a-l-unite/products.json", "EUR"),
    ("PBCards", "https://pbcards.fr/collections/pokemon-kr/products.json", "EUR"),
    ("RareCards", "https://rarecards.nl/collections/koreaanse-pokemon-kaarten/products.json", "EUR"),
    ("Castle of Cards", "https://castleofcards.nl/collections/singles-koreaans/products.json", "EUR"),
    ("Japan2UK", "https://www.japan2uk.com/collections/pokemon-korean-single-cards/products.json", "GBP"),
    ("CardXchange", "https://www.cardxchange.uk/collections/pokemon-singles-korean/products.json", "GBP"),
    ("Total Cards", "https://totalcards.net/collections/pokemon-korean/products.json", "GBP"),
    ("Kim's TCG Store", "https://kimstcgstore.com/collections/pokemon/products.json", "USD"),
    ("TCG Korea", "https://tcg-korea.com/collections/single-cards/products.json", "USD"),
    ("Rio TCG", "https://riotcg.shop/collections/collections-pokemon-tcg-singles/products.json", "USD"),
]

SET_ALIASES = {
    "151": "sv2a", "pokemon 151": "sv2a", "set_151kr": "sv2a",
    "scarlet ex": "sv1s", "violet ex": "sv1v", "triplet beat": "sv1a",
    "snow hazard": "sv2p", "clay burst": "sv2d",
    "ruler of the black flame": "sv3", "raging surf": "sv3a",
    "ancient roar": "sv4k", "future flash": "sv4m", "shiny treasure": "sv4a",
    "wild force": "sv5k", "cyber judge": "sv5m", "crimson haze": "sv5a",
    "mask of change": "sv6",
    "tag all stars": "sm12a", "tag bolt": "sm9", "dream league": "sm11b",
    "alter genesis": "sm12", "miracle twin": "sm11", "remix bout": "sm11a",
    "double blaze": "sm10", "gg end": "sm10a", "sky legend": "sm10b",
    "night unison": "sm9a", "full metal wall": "sm9b",
    "super-burst impact": "sm8", "dark order": "sm8a", "gx ultra shiny": "sm8b",
}

SET_PAT = re.compile(r"\b(sm\d+[a-z]?|sv\d+[a-z]?)\b", re.I)
NUM_PAT = re.compile(r"\b0*(\d{1,3})\s*/\s*0*(\d{2,3})\b")
SET_NUM_PAT = re.compile(r"\b(sm\d+[a-z]?|sv\d+[a-z]?)\s*[-# ]?\s*0*(\d{1,3})\b", re.I)
SKIP_PAT = re.compile(
    r"\b(booster|box|display|etb|elite trainer|tin|coffret|pack|case|bundle|"
    r"psa|bgs|cgc|brg|sfg|pca|ace|graded|slab|gradée)\b",
    re.I,
)


def _fetch_shop_products(base_url, max_pages=15):
    products = []
    for page in range(1, max_pages + 1):
        url = f"{base_url}?limit=250&page={page}"
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=12, context=CTX) as resp:
                chunk = json.loads(resp.read().decode("utf-8", "ignore")).get("products", [])
                if not chunk:
                    break
                products.extend(chunk)
                if len(chunk) < 250:
                    break
        except Exception:
            break
    return products


def harvest_kr_shop_prices(kr_rows):
    """Returns dict[card_id] = dict(low, market, mint, confidence, liquidity, source)."""
    by_set_num = {}
    by_total_num = defaultdict(list)
    for r in kr_rows:
        if r.get("language") != "kr":
            continue
        sid = (r.get("set_id") or "").lower()
        num = (r.get("local_id") or "").lstrip("0") or "0"
        cid = r["card_id"]
        by_set_num[(sid, num)] = cid
        tot = r.get("set_total") or 0
        if tot:
            by_total_num[(int(tot), num)].append((cid, (r.get("name_fr") or "").lower()))

    quotes_by_card = defaultdict(list)  # cid -> [(shop, eur)]
    shop_hits = {}

    for shop_name, url, ccy in KR_SHOPIFY_SHOPS:
        rate = FX_TO_EUR[ccy]
        hits = 0
        for p in _fetch_shop_products(url):
            title = p.get("title") or ""
            tags = " ".join(p.get("tags") or []) if isinstance(p.get("tags"), list) else str(p.get("tags") or "")
            blob = f"{title} {tags}"
            if SKIP_PAT.search(blob):
                continue
            blob_l = blob.lower()

            sm = SET_PAT.search(blob)
            sid = sm.group(1).lower() if sm else None
            if not sid:
                for alias, target in SET_ALIASES.items():
                    if alias in blob_l:
                        sid = target
                        break

            nm = NUM_PAT.search(blob)
            num = nm.group(1) if nm else None
            tot = int(nm.group(2)) if nm else None
            if not (sid and num):
                m2 = SET_NUM_PAT.search(blob)
                if m2:
                    sid = m2.group(1).lower()
                    num = m2.group(2)

            cid = None
            if sid and num and (sid, num) in by_set_num:
                cid = by_set_num[(sid, num)]
            elif tot and num and (tot, num) in by_total_num:
                cands = by_total_num[(tot, num)]
                if len(cands) == 1:
                    cid = cands[0][0]
                else:
                    for c_id, name_fr in cands:
                        if name_fr and len(name_fr) >= 4 and name_fr in blob_l:
                            cid = c_id
                            break

            if not cid:
                continue

            prices = []
            for v in p.get("variants") or []:
                try:
                    pr = float(v.get("price") or 0)
                    if 0.10 <= pr * rate <= 5000:
                        prices.append(round(pr * rate, 2))
                except Exception:
                    pass
            if prices:
                quotes_by_card[cid].append((shop_name, min(prices)))
                hits += 1
        shop_hits[shop_name] = hits

    results = {}
    for cid, entries in quotes_by_card.items():
        # Deduplicate per shop (keep lowest listing per shop)
        per_shop = {}
        for shop, price in entries:
            per_shop[shop] = min(per_shop.get(shop, price), price)
        vals = sorted(per_shop.values())
        if not vals:
            continue
        med = statistics.median(vals)
        # Drop extreme outliers (>3x median) when 3+ shops
        if len(vals) >= 3:
            filtered = [v for v in vals if 0.3 * med <= v <= 3.0 * med]
            if filtered:
                vals = filtered
                med = statistics.median(vals)
        low = round(min(vals), 2)
        market = round(med, 2)
        mint = round(max(max(vals), market * 1.15), 2)
        shops = sorted(per_shop.keys())
        conf = "A" if len(shops) >= 3 else "B"
        results[cid] = {
            "price_low": low,
            "price_market": market,
            "price_mint": mint,
            "confidence": conf,
            "liquidity": len(shops),
            "price_source": f"kr-shops({len(shops)}):{','.join(shops[:3])}",
        }
    return results, shop_hits


def apply_kr_shop_prices(rows, now=None):
    """Mutates KR rows in place with real shop consensus prices when available."""
    updated = (now or datetime.now(timezone.utc)).strftime("%Y-%m-%dT%H:%M:%S.000Z")
    results, shop_hits = harvest_kr_shop_prices(rows)
    applied = 0
    for r in rows:
        if r.get("language") == "kr" and r["card_id"] in results:
            q = results[r["card_id"]]
            r["price_low"] = q["price_low"]
            r["price_market"] = q["price_market"]
            r["price_mint"] = q["price_mint"]
            r["confidence"] = q["confidence"]
            r["liquidity"] = q["liquidity"]
            r["price_source"] = q["price_source"]
            r["price_updated"] = updated
            applied += 1
    print(f"[kr-shops] upgraded {applied} KR cards ({shop_hits})", flush=True)
    return applied, shop_hits


def patch_bundled_sqlite(zz_path, manifest_path):
    """Patches the bundled compressed SQLite catalog with fresh KR shop prices."""
    with open(zz_path, "rb") as f:
        raw = zlib.decompress(f.read(), -15)
    tmp_db = "/tmp/kards_catalog_kr_patch.sqlite"
    with open(tmp_db, "wb") as f:
        f.write(raw)

    con = sqlite3.connect(tmp_db)
    con.row_factory = sqlite3.Row
    kr_rows = [dict(r) for r in con.execute("SELECT card_id, language, set_id, local_id, set_total, name_fr FROM cards WHERE language='kr'")]
    results, shop_hits = harvest_kr_shop_prices(kr_rows)
    updated = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")

    for cid, q in results.items():
        con.execute(
            """UPDATE cards SET price_low=?, price_market=?, price_mint=?,
               confidence=?, liquidity=?, price_source=?, price_updated=?
               WHERE card_id=? AND language='kr'""",
            (q["price_low"], q["price_market"], q["price_mint"],
             q["confidence"], q["liquidity"], q["price_source"], updated, cid),
        )
    con.execute("INSERT OR REPLACE INTO meta VALUES ('kr_shops_updated', ?)", (updated,))
    con.execute("INSERT OR REPLACE INTO meta VALUES ('kr_shops_upgraded', ?)", (str(len(results)),))
    con.commit()
    con.execute("VACUUM")
    con.close()

    with open(tmp_db, "rb") as f:
        patched = f.read()
    comp = zlib.compressobj(level=9, wbits=-15)
    zz = comp.compress(patched) + comp.flush()
    with open(zz_path, "wb") as f:
        f.write(zz)
    os.remove(tmp_db)

    if os.path.exists(manifest_path):
        m = json.load(open(manifest_path))
        m["generated_at"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        m["sha256_zz"] = hashlib.sha256(zz).hexdigest()
        m["size_zz"] = len(zz)
        m["kr_real_shop_quotes"] = len(results)
        json.dump(m, open(manifest_path, "w"), indent=2)

    return len(results), shop_hits


if __name__ == "__main__":
    n, hits = patch_bundled_sqlite(
        "PokeVaultUltra/Resources/kards_catalog.sqlite.zz",
        "PokeVaultUltra/Resources/kards_catalog_manifest.json",
    )
    print(f"Patched bundled catalog: {n} KR cards upgraded to real shop prices. Hits: {hits}")
