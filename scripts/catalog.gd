extends RefCounted
# Per-game metadata. `guide_ja` / `guide_en` are the short in-play tilt hints;
# `axes` picks which drawn arrows accompany them ("x", "y" or "xy").
# Japanese strings must only use glyphs bundled in assets/fonts/TiltUIJP.otf.
const GAMES = [
 {"id":"log","ja":"丸太バランス","en":"Log Balance","desc":"川の丸太で重心を保ち、落ちないように","de":"Balance on a drifting log","mode":"fixed","land":true,"unit":"time","color":"#75b7a0","axes":"xy","guide_ja":"左右に傾けてバランス","guide_en":"Tilt left / right to balance"},
 {"id":"surf","ja":"巨大波サーフィン","en":"Wave Surfing","desc":"波の斜面を左右に滑り、障害物をかわそう","de":"Carve along the wave face and avoid obstacles","mode":"follow","land":true,"unit":"distance","color":"#58bde4","axes":"xy","guide_ja":"左右に傾けて進路をかえる","guide_en":"Tilt left / right to carve"},
 {"id":"glass","ja":"グラス運び","en":"Glass Carry","desc":"左右に進路を変え、水をこぼさず運ぼう","de":"Carry water without spilling it","mode":"follow","land":false,"unit":"water","color":"#75d9d6","axes":"x","guide_ja":"左右に傾けて水を運ぶ","guide_en":"Tilt left / right to carry"},
 {"id":"ski","ja":"雪山スキー","en":"Snow Ski","desc":"左右に旋回、前後で加速・減速しよう","de":"Turn left/right; tilt forward/back to vary speed","mode":"follow","land":false,"unit":"distance","color":"#a9c7f5","axes":"xy","guide_ja":"左右で旋回、前後で加減速","guide_en":"Tilt left / right to turn, fore / back to speed"},
 {"id":"bird","ja":"鳥の自由飛行","en":"Bird Flight","desc":"左右に旋回、前に傾けて降下、手前で上昇","de":"Bank left/right, tilt forward to dive/back to climb","mode":"follow","land":true,"unit":"rings","color":"#e0bd73","axes":"xy","guide_ja":"左右で旋回、上下で昇降","guide_en":"Tilt left / right to steer, up / down to climb / dive"},
 {"id":"pan","ja":"フライパン","en":"Pan Flip","desc":"手前へ一度傾け、水平に戻して食材を返そう","de":"Tilt back once, then level to catch","mode":"fixed","land":false,"unit":"count","color":"#f3a877","axes":"xy","guide_ja":"手前へ傾けて返す・水平に戻す","guide_en":"Tilt back to flip, then level to catch"},
 {"id":"tower","ja":"人間タワー","en":"Human Tower","desc":"揺れと逆方向に傾け、人間タワーを支えよう","de":"Balance a growing tower","mode":"zoom","land":false,"unit":"count","color":"#e599ac","axes":"xy","guide_ja":"揺れと逆に傾けて支える","guide_en":"Tilt against the sway to balance"},
 {"id":"space","ja":"宇宙飛行","en":"Space Flight","desc":"上下左右にスラスターを操り隕石を回避","de":"Tilt in two axes to steer around asteroids","mode":"follow","land":true,"unit":"distance","color":"#b3a6fa","axes":"xy","guide_ja":"上下左右に傾けてスラスター","guide_en":"Tilt in all directions to steer"},
 {"id":"sky","ja":"スカイダイビング","en":"Skydiving","desc":"リングを通り、自動パラシュートで着地","de":"Pass rings, then steer the automatic chute to land","mode":"follow","land":true,"unit":"rings","color":"#85cbe9","axes":"xy","guide_ja":"傾けてリングを通り、着地へ","guide_en":"Tilt through the rings, steer to land"},
 {"id":"maze","ja":"重力迷路","en":"Gravity Maze","desc":"傾きで鉄球を緑のゴールへ。迷路は毎回変化","de":"Tilt the ball towards the green goal; a new maze each run","mode":"fixed","land":false,"unit":"maze","color":"#e2cb99","axes":"xy","guide_ja":"傾けて鉄球をゴールへ","guide_en":"Tilt to roll the ball to the goal"}
]
