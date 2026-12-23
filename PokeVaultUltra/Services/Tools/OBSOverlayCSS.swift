import Foundation

extension OBSLocalHTTPServer {
    nonisolated static let verticalOBSOverlayCSS: String = """
      * { box-sizing: border-box; margin: 0; padding: 0; }
      html, body {
        width: 1080px; height: 1920px;
        background: transparent;
        overflow: hidden;
        font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", sans-serif;
      }
      .right-stack {
        position: fixed;
        top: 44px;
        right: 32px;
        width: 356px;
        display: flex;
        flex-direction: column;
        gap: 12px;
      }
      .hud {
        background: rgba(11, 15, 25, 0.84);
        backdrop-filter: blur(14px);
        border: 1.5px solid rgba(255,255,255,0.16);
        border-radius: 20px;
        padding: 16px 18px;
        color: #F4F5F7;
        box-shadow: 0 14px 36px rgba(0,0,0,0.5);
        transition: border-color 0.25s ease, box-shadow 0.25s ease;
      }
      .hud.rentable {
        border-color: rgba(52, 211, 153, 0.85);
        box-shadow: 0 14px 36px rgba(16, 185, 129, 0.28);
      }
      .brand {
        font-size: 13px; font-weight: 800; letter-spacing: 0.8px;
        color: #9CA3B8; text-transform: uppercase;
        display: flex; justify-content: space-between; align-items: center;
        margin-bottom: 10px;
      }
      .pill { font-size: 12px; font-weight: 900; padding: 4px 10px; border-radius: 999px; }
      .pill.ok { background: rgba(52, 211, 153, 0.24); color: #34D399; }
      .pill.ko { background: rgba(248, 113, 113, 0.24); color: #F87171; }
      .row { display: flex; justify-content: space-between; align-items: baseline; font-size: 18px; margin: 4px 0; }
      .label { color: #A0A6B8; font-size: 14px; font-weight: 600; }
      .val { font-weight: 800; font-variant-numeric: tabular-nums; }
      .gauge-wrap { margin: 10px 0 6px; }
      .gauge-head {
        display: flex; justify-content: space-between; font-size: 12px;
        color: #94A3B8; font-weight: 700; margin-bottom: 5px;
      }
      .gauge-track { width: 100%; height: 12px; border-radius: 999px; background: rgba(255,255,255,0.12); overflow: hidden; }
      .gauge-fill {
        height: 100%; width: 0%; border-radius: 999px;
        background: linear-gradient(90deg, #E11D48, #F59E0B);
        transition: width 0.35s cubic-bezier(.22,1,.36,1), background 0.3s ease;
      }
      .gauge-fill.ok { background: linear-gradient(90deg, #10B981, #34D399, #FACC15); }
      .net {
        margin-top: 8px; padding-top: 8px;
        border-top: 1px solid rgba(255,255,255,0.12);
        display: flex; justify-content: space-between; align-items: baseline;
      }
      .net .val { font-size: 24px; }
      .pos { color: #34D399; }
      .neg { color: #F87171; }
      .card-list { display: flex; flex-direction: column; gap: 7px; }
      .card-pill {
        display: flex; justify-content: space-between; align-items: center;
        background: rgba(11, 15, 25, 0.80);
        border: 1px solid rgba(255,255,255,0.14);
        border-radius: 14px;
        padding: 9px 13px;
        color: #F8FAFC;
        font-size: 15px; font-weight: 700;
        animation: slideIn 0.28s ease-out;
      }
      .card-pill.gros { border-color: rgba(250, 204, 21, 0.75); background: rgba(45, 32, 8, 0.88); }
      .card-pill.maxi {
        border-color: #FACC15;
        background: linear-gradient(135deg, rgba(225,29,72,0.92), rgba(245,158,11,0.92));
        box-shadow: 0 0 24px rgba(250,204,21,0.55);
      }
      .card-name { max-width: 220px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
      .card-price { font-weight: 900; color: #FACC15; font-variant-numeric: tabular-nums; }
      .card-pill.maxi .card-price { color: #FFFFFF; }
      .alert-banner {
        position: fixed;
        top: 420px; left: 50%;
        transform: translateX(-50%) scale(0.85);
        opacity: 0; pointer-events: none;
        padding: 22px 34px; border-radius: 26px;
        text-align: center; color: #FFFFFF;
        transition: all 0.3s cubic-bezier(.22,1,.36,1);
        z-index: 999;
      }
      .alert-banner.show { opacity: 1; transform: translateX(-50%) scale(1); }
      .alert-banner.gros { background: linear-gradient(135deg, #D97706, #FACC15); color: #0B0F19; box-shadow: 0 0 50px rgba(250,204,21,0.65); }
      .alert-banner.maxi {
        background: linear-gradient(135deg, #E11D48, #F59E0B, #FACC15);
        border: 3px solid #FFFFFF;
        box-shadow: 0 0 70px rgba(250,204,21,0.9);
      }
      .alert-tag { font-size: 20px; font-weight: 900; letter-spacing: 3px; text-transform: uppercase; }
      .alert-card { font-size: 38px; font-weight: 900; margin-top: 6px; }
      .alert-val { font-size: 46px; font-weight: 900; margin-top: 4px; }
      @keyframes slideIn {
        from { opacity: 0; transform: translateX(24px); }
        to { opacity: 1; transform: translateX(0); }
      }
    """
}
