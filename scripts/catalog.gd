extends RefCounted
const GAMES = [
 {"id":"log","ja":"丸太バランス","en":"Log Balance","desc":"川の丸太で重心を保ち、落ちないように","de":"Balance on a drifting log","mode":"fixed","land":true,"unit":"time","color":"#75b7a0"},
 {"id":"surf","ja":"巨大波サーフィン","en":"Wave Surfing","desc":"波の斜面を左右に滑り、障害物をかわそう","de":"Carve along the wave face and avoid obstacles","mode":"follow","land":true,"unit":"distance","color":"#58bde4"},
 {"id":"glass","ja":"グラス運び","en":"Glass Carry","desc":"左右に進路を変え、水をこぼさず運ぼう","de":"Carry water without spilling it","mode":"follow","land":false,"unit":"water","color":"#75d9d6"},
 {"id":"ski","ja":"雪山スキー","en":"Snow Ski","desc":"左右に旋回、前後で加速・減速しよう","de":"Turn left/right; tilt forward/back to vary speed","mode":"follow","land":false,"unit":"distance","color":"#a9c7f5"},
 {"id":"bird","ja":"鳥の自由飛行","en":"Bird Flight","desc":"左右に旋回、前に傾けて降下、手前で上昇","de":"Bank left/right, tilt forward to dive/back to climb","mode":"follow","land":true,"unit":"rings","color":"#e0bd73"},
 {"id":"pan","ja":"フライパン","en":"Pan Flip","desc":"手前へ一度傾け、水平に戻して食材を返そう","de":"Tilt back once, then level to catch","mode":"fixed","land":false,"unit":"count","color":"#f3a877"},
 {"id":"tower","ja":"人間タワー","en":"Human Tower","desc":"揺れと逆方向に傾け、人間タワーを支えよう","de":"Balance a growing tower","mode":"zoom","land":false,"unit":"count","color":"#e599ac"},
 {"id":"space","ja":"宇宙飛行","en":"Space Flight","desc":"上下左右にスラスターを操り隕石を回避","de":"Tilt in two axes to steer around asteroids","mode":"follow","land":true,"unit":"distance","color":"#b3a6fa"},
 {"id":"sky","ja":"スカイダイビング","en":"Skydiving","desc":"リングを通り、自動パラシュートで着地","de":"Pass rings, then steer the automatic chute to land","mode":"follow","land":true,"unit":"rings","color":"#85cbe9"},
 {"id":"maze","ja":"重力迷路","en":"Gravity Maze","desc":"傾きで鉄球を緑のゴールへ。迷路は毎回変化","de":"Tilt the ball towards the green goal; a new maze each run","mode":"fixed","land":false,"unit":"maze","color":"#e2cb99"}
]
