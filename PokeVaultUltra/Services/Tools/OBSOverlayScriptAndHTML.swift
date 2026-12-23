import Foundation

extension OBSLocalHTTPServer {
    nonisolated static func liveCameraOBSHTML() -> String {
        """
        <!DOCTYPE html>
        <html lang="fr">
        <head>
        <meta charset="utf-8" />
        <title>PokéVault Live Camera 9:16</title>
        <style>
          * { margin: 0; padding: 0; box-sizing: border-box; }
          html, body { width: 1080px; height: 1920px; background: #070B14; overflow: hidden; }
          img { width: 1080px; height: 1920px; object-fit: cover; display: block; }
        </style>
        </head>
        <body>
          <img id="cam" src="/stream.mjpg" alt="PokéVault Camera" />
          <script>
            const img = document.getElementById('cam');
            function reconnect() { img.src = '/stream.mjpg?t=' + Date.now(); }
            img.onerror = () => setTimeout(reconnect, 1000);
          </script>
        </body>
        </html>
        """
    }

    nonisolated static func verticalOBSOverlayHTML(tiktokMode: Bool = false) -> String {
        let modeFlag = tiktokMode ? "true" : "false"
        return """
        <!DOCTYPE html>
        <html lang="fr">
        <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        <title>KARDS OBS Overlay 9:16</title>
        <style>
        \(Self.verticalOBSOverlayCSS)
        </style>
        </head>
        <body>
          <div class="right-stack">
            <div id="hud" class="hud">
              <div class="brand">
                <span id="title">BOOSTER</span>
                <span id="badge" class="pill ko">EN COURS</span>
              </div>
              <div class="row"><span class="label">Prix booster</span><span id="cost" class="val">0,00 €</span></div>
              <div class="row"><span class="label">Cotes tirées</span><span id="quotes" class="val">0,00 €</span></div>
              <div class="gauge-wrap">
                <div class="gauge-head">
                  <span>JAUGE RENTABILITÉ</span>
                  <span id="gaugePct">0%</span>
                </div>
                <div class="gauge-track"><div id="gaugeFill" class="gauge-fill"></div></div>
              </div>
              <div class="net">
                <span class="label">Bilan</span>
                <span id="net" class="val neg">0,00 €</span>
              </div>
            </div>
            <div id="cardList" class="card-list"></div>
          </div>

          <div id="alertBanner" class="alert-banner">
            <div id="alertTag" class="alert-tag">GROS HIT</div>
            <div id="alertCard" class="alert-card">Dracaufeu</div>
            <div id="alertVal" class="alert-val">+50,00 €</div>
          </div>

          <script>
            const TIKTOK_MODE = \(modeFlag);
            let lastSeenHitId = null;
            let initialized = false;
            let alertTimer = null;

            function fmt(v) { return (Number(v) || 0).toFixed(2).replace('.', ',') + ' €'; }

            function playGling() {
              try {
                const ctx = new (window.AudioContext || window.webkitAudioContext)();
                const now = ctx.currentTime;
                const osc = ctx.createOscillator();
                const osc2 = ctx.createOscillator();
                const gain = ctx.createGain();
                osc.type = 'sine'; osc2.type = 'triangle';
                osc.frequency.setValueAtTime(1318.5, now);
                osc.frequency.exponentialRampToValueAtTime(1975.5, now + 0.08);
                osc2.frequency.setValueAtTime(2637.0, now);
                gain.gain.setValueAtTime(0.001, now);
                gain.gain.exponentialRampToValueAtTime(0.22, now + 0.015);
                gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.42);
                osc.connect(gain); osc2.connect(gain); gain.connect(ctx.destination);
                osc.start(now); osc2.start(now);
                osc.stop(now + 0.45); osc2.stop(now + 0.45);
              } catch (e) {}
            }

            function playMaxiHit50() {
              try {
                const ctx = new (window.AudioContext || window.webkitAudioContext)();
                const now = ctx.currentTime;
                const notes = [523.25, 659.25, 783.99, 1046.5, 1318.5, 1567.98];
                notes.forEach((freq, i) => {
                  const osc = ctx.createOscillator();
                  const gain = ctx.createGain();
                  osc.type = i >= 3 ? 'triangle' : 'sawtooth';
                  const t = now + i * 0.075;
                  osc.frequency.setValueAtTime(freq, t);
                  gain.gain.setValueAtTime(0.001, t);
                  gain.gain.exponentialRampToValueAtTime(0.20, t + 0.02);
                  gain.gain.exponentialRampToValueAtTime(0.0001, t + 0.55);
                  osc.connect(gain); gain.connect(ctx.destination);
                  osc.start(t); osc.stop(t + 0.6);
                });
              } catch (e) {}
            }

            function triggerHitBanner(name, quote) {
              const el = document.getElementById('alertBanner');
              const isMaxi = quote >= 50;
              document.getElementById('alertTag').textContent = isMaxi ? 'MAXI HIT +50 €' : 'GROS HIT +20 €';
              document.getElementById('alertCard').textContent = name || 'Carte';
              document.getElementById('alertVal').textContent = '+' + fmt(quote);
              el.className = 'alert-banner show ' + (isMaxi ? 'maxi' : 'gros');
              clearTimeout(alertTimer);
              alertTimer = setTimeout(() => { el.className = 'alert-banner'; }, isMaxi ? 4500 : 3200);
            }

            async function poll() {
              try {
                const res = await fetch('/api/state.json', { cache: 'no-store' });
                const s = await res.json();
                const boostersLabel = s.boostersCount > 1 ? (' #' + s.boostersCount) : '';
                document.getElementById('title').textContent = (s.boosterTitle || 'BOOSTER') + boostersLabel;
                document.getElementById('cost').textContent = fmt(s.totalCostEUR);
                document.getElementById('quotes').textContent = fmt(s.totalQuotesEUR);

                const net = Number(s.netProfitEUR) || 0;
                const isOk = net >= 0;
                const pct = Math.min(100, Math.max(0, Math.round((Number(s.progressToBreakEven) || 0) * 100)));

                document.getElementById('hud').className = 'hud' + (isOk ? ' rentable' : '');
                document.getElementById('gaugePct').textContent = pct + '%';
                const fill = document.getElementById('gaugeFill');
                fill.style.width = pct + '%';
                fill.className = 'gauge-fill' + (isOk ? ' ok' : '');

                const netEl = document.getElementById('net');
                netEl.textContent = (net >= 0 ? '+' : '') + fmt(net);
                netEl.className = 'val ' + (isOk ? 'pos' : 'neg');

                const badgeEl = document.getElementById('badge');
                badgeEl.textContent = isOk ? 'RENTABLE' : 'EN COURS';
                badgeEl.className = 'pill ' + (isOk ? 'ok' : 'ko');

                const items = TIKTOK_MODE ? (s.hits || []).slice(0, 6) : (s.topHits || []).slice(0, 3);
                const listEl = document.getElementById('cardList');
                listEl.innerHTML = items.map((h, idx) => {
                  const q = Number(h.quoteEUR) || 0;
                  const cls = q >= 50 ? 'maxi' : (q >= 20 ? 'gros' : '');
                  const prefix = TIKTOK_MODE ? '' : ('#' + (idx + 1) + ' ');
                  return '<div class="card-pill ' + cls + '"><span class="card-name">' + prefix + (h.name || 'Carte') + '</span><span class="card-price">+' + fmt(q) + '</span></div>';
                }).join('');

                if (s.latestHitId && s.latestHitId !== lastSeenHitId) {
                  if (initialized) {
                    const q = Number(s.lastHitQuoteEUR) || 0;
                    if (s.soundEnabled !== false) {
                      if (q >= 50) { playMaxiHit50(); } else { playGling(); }
                    }
                    if (q >= 20) { triggerHitBanner(s.lastHitName, q); }
                  }
                  lastSeenHitId = s.latestHitId;
                }
                initialized = true;
              } catch (e) {}
            }
            poll();
            setInterval(poll, 350);
          </script>
        </body>
        </html>
        """
    }
}
