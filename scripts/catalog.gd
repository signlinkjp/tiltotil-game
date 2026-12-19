extends RefCounted
# v8: 12-language lookup helpers. ja/en live in GAMES below; the other 10
# languages are keyed by the English source string in scripts/i18n_data.gd.
const I18n=preload("res://scripts/i18n.gd")
static func title(g:Dictionary,lang:String)->String:
	return I18n.t(String(g.ja),String(g.en),lang)
static func desc(g:Dictionary,lang:String)->String:
	return I18n.t(String(g.desc),String(g.de),lang)
static func guide(g:Dictionary,lang:String)->String:
	return I18n.t(String(g.guide_ja),String(g.guide_en),lang)
static func rule(g:Dictionary,key:String,lang:String)->String:
	return I18n.t(String(g.get(key+"_ja","")),String(g.get(key+"_en","")),lang)
# Per-game metadata. `guide_ja` / `guide_en` are the short in-play tilt hints;
# `axes` picks which drawn arrows accompany them ("x", "y" or "xy").
# v6: `goal_*` / `how_*` / `win_*` / `lose_*` are the rules and how-to-play text
# (objective, controls, clear condition, fail condition) shown before a run and
# from the home / pause rules pages.
# Japanese strings must only use glyphs bundled in assets/fonts/TiltUIJP.otf.
const GAMES = [
 {"id":"log","ja":"丸太バランス","en":"Log Balance","desc":"川の丸太で重心を保ち、落ちないように","de":"Balance on a drifting log","mode":"fixed","land":true,"unit":"time","color":"#75b7a0","axes":"xy","guide_ja":"左右に傾けてバランス","guide_en":"Tilt left / right to balance",
  "goal_ja":"川を流れる丸太の上で、35秒間バランスを取り続けよう。","goal_en":"Stay balanced on a drifting river log for 35 seconds.",
  "how_ja":"端末を左右に傾けて、丸太の中央へ戻す。波と丸太の揺れで体が少しずつずれる。","how_en":"Tilt the phone left or right to bring the rider back to the centre. Waves keep rocking the log.",
  "win_ja":"35秒間、丸太から落ちずに耐えればクリア。","win_en":"Survive 35 seconds without falling off the log.",
  "lose_ja":"バランスを崩して丸太から落ちると終了。","lose_en":"Fall off the log and the run ends."},
 {"id":"surf","ja":"巨大波サーフィン","en":"Wave Surfing","desc":"波の斜面を左右に滑り、障害物をかわそう","de":"Carve along the wave face and avoid obstacles","mode":"follow","land":true,"unit":"distance","color":"#58bde4","axes":"xy","guide_ja":"左右に傾けて進路をかえる","guide_en":"Tilt left / right to carve",
  "goal_ja":"巨大な波の斜面を滑り、できるだけ遠くまで進もう。","goal_en":"Carve down the face of a giant wave and travel as far as you can.",
  "how_ja":"端末を左右に傾けて進路をかえる。前後に傾けると加速・減速する。","how_en":"Tilt left or right to carve, and forward or back to speed up or slow down.",
  "win_ja":"35秒間、波から落ちずに滑りきればクリア（進んだ距離がスコア）。","win_en":"Stay on the wave for 35 seconds to clear the run (distance is your score).",
  "lose_ja":"波の頂上や端に寄りすぎる、障害物・サメ・ウミガメにぶつかると終了。","lose_en":"Fall off the crest or edge, or hit an obstacle, shark or turtle, and the run ends."},
 {"id":"glass","ja":"グラス運び","en":"Glass Carry","desc":"左右に進路を変え、水をこぼさず運ぼう","de":"Carry water without spilling it","mode":"follow","land":false,"unit":"water","color":"#75d9d6","axes":"x","guide_ja":"左右に傾けて水を運ぶ","guide_en":"Tilt left / right to carry",
  "goal_ja":"コップの水をこぼさずに運び、35秒間走りきろう。","goal_en":"Carry a glass of water without spilling it for 35 seconds.",
  "how_ja":"端末を左右に傾けて進路をかえる。急な傾けや反転は水が揺れてこぼれる。","how_en":"Tilt left or right to steer. Sudden or large tilts make the water slosh and spill.",
  "win_ja":"35秒間、水を残してゴールすればクリア（残った水の量がスコア）。","win_en":"Finish the 35-second course with water left — the water remaining is your score.",
  "lose_ja":"水がすべてこぼれる、またはコップが倒れて空になると終了。","lose_en":"The run ends when the glass is empty, spilled out or tipped over."},
 {"id":"ski","ja":"雪山スキー","en":"Snow Ski","desc":"左右に旋回、前後で加速・減速しよう","de":"Turn left/right; tilt forward/back to vary speed","mode":"follow","land":false,"unit":"distance","color":"#a9c7f5","axes":"xy","guide_ja":"左右で旋回、前後で加減速","guide_en":"Tilt left / right to turn, fore / back to speed",
  "goal_ja":"雪山の斜面を滑り降り、ジャンプ台や動物をかわして遠くまで進もう。","goal_en":"Ski down the snowy slope, over ramps and past wildlife, as far as you can.",
  "how_ja":"左右に傾けて旋回、前後に傾けて加速・減速する。","how_en":"Tilt left or right to turn, and forward or back to speed up or slow down.",
  "win_ja":"35秒間、コースを滑りきればクリア（進んだ距離がスコア）。","win_en":"Stay on the piste for 35 seconds to clear the run (distance is your score).",
  "lose_ja":"コースから外れる、木や岩・横切る動物にぶつかると終了。","lose_en":"Leave the piste or hit a tree, rock or crossing animal and the run ends."},
 {"id":"bird","ja":"鳥の自由飛行","en":"Bird Flight","desc":"左右に旋回、前に傾けて降下、手前で上昇","de":"Bank left/right, tilt forward to dive/back to climb","mode":"follow","land":true,"unit":"rings","color":"#e0bd73","axes":"xy","guide_ja":"左右で旋回、上下で昇降","guide_en":"Tilt left / right to steer, up / down to climb / dive",
  "goal_ja":"渓谷の空を飛び、リングをくぐりながら前へ進もう。","goal_en":"Soar through the canyon and pass through the rings.",
  "how_ja":"左右に傾けて旋回、前後に傾けて上昇・下降する。","how_en":"Tilt left or right to bank, and forward or back to climb or dive.",
  "win_ja":"35秒間、地面や渓谷の壁にぶつからずに飛び続ければクリア。","win_en":"Keep flying for 35 seconds without hitting the ground or canyon walls.",
  "lose_ja":"地面や渓谷の壁にぶつかる、飛行範囲の外へ出ると終了。","lose_en":"Hit the terrain or leave the canyon and the run ends."},
 {"id":"pan","ja":"フライパン","en":"Pan Flip","desc":"手前へ一度傾け、水平に戻して食材を返そう","de":"Tilt back once, then level to catch","mode":"fixed","land":false,"unit":"count","color":"#f3a877","axes":"xy","guide_ja":"手前へ傾けて返す・水平に戻す","guide_en":"Tilt back to flip, then level to catch",
  "goal_ja":"フライパンを振って食材を返し、何回きれいにキャッチできるか挑戦。","goal_en":"Flick the food in the pan and catch it again as many times as you can.",
  "how_ja":"手前へ一度傾けて食材を返し、水平に戻して受け止める。","how_en":"Tilt back once to flip the food, then level the phone to catch it.",
  "win_ja":"35秒間の間に、返してキャッチできた回数がスコア。","win_en":"Every clean flip and catch within 35 seconds counts as one point.",
  "lose_ja":"食材がフライパンの外へ落ちると終了。","lose_en":"If the food slides or drops off the pan, the run ends."},
 {"id":"tower","ja":"人間タワー","en":"Human Tower","desc":"揺れと逆方向に傾け、人間タワーを支えよう","de":"Balance a growing tower","mode":"zoom","land":false,"unit":"count","color":"#e599ac","axes":"xy","guide_ja":"揺れと逆に傾けて支える","guide_en":"Tilt against the sway to balance",
  "goal_ja":"どんどん高くなる人間タワーを、落とさないように支え続けよう。","goal_en":"Keep a growing human tower balanced for as long as you can.",
  "how_ja":"タワーの揺れと逆方向に端末を傾けて、倒れないようにする。","how_en":"Tilt against the tower's sway to hold it upright.",
  "win_ja":"35秒間、タワーを崩さずに支えきればクリア（積んだ人数がスコア）。","win_en":"Survive 35 seconds without collapsing (the number of people stacked is your score).",
  "lose_ja":"タワーが大きく傾いて崩れると終了。","lose_en":"If the tower leans too far and collapses, the run ends."},
 {"id":"space","ja":"宇宙飛行","en":"Space Flight","desc":"上下左右にスラスターを操り隕石を回避","de":"Tilt in two axes to steer around asteroids","mode":"follow","land":true,"unit":"distance","color":"#b3a6fa","axes":"xy","guide_ja":"上下左右に傾けてスラスター","guide_en":"Tilt in all directions to steer",
  "goal_ja":"宇宙を前へ進み、隕石をよけながら飛び続けよう。","goal_en":"Fly forward through space and steer around the asteroids.",
  "how_ja":"端末を上下左右に傾けてスラスターを操り、進路を変える。","how_en":"Tilt up, down, left or right to fire the thrusters and steer.",
  "win_ja":"35秒間、隕石や範囲外に出ずに飛びきればクリア（進んだ距離がスコア）。","win_en":"Keep flying for 35 seconds without hitting an asteroid or leaving the sector.",
  "lose_ja":"隕石にぶつかる、飛行範囲の外へ出ると終了。","lose_en":"Hit an asteroid or leave the flight sector and the run ends."},
 {"id":"sky","ja":"スカイダイビング","en":"Skydiving","desc":"リングを通り、自動パラシュートで着地","de":"Pass rings, then steer the automatic chute to land","mode":"follow","land":true,"unit":"rings","color":"#85cbe9","axes":"xy","guide_ja":"傾けてリングを通り、着地へ","guide_en":"Tilt through the rings, steer to land",
  "goal_ja":"空から降下してリングをくぐり、パラシュートで着地点を目指そう。","goal_en":"Drop through the rings and steer your parachute to the landing zone.",
  "how_ja":"端末を傾けて降下方向を操り、パラシュートが開いたら着地点へ調整する。","how_en":"Tilt to steer the descent; when the chute opens, adjust toward the landing target.",
  "win_ja":"リングを通って、着地ゾーンの中心にやわらかく着地すればクリア。","win_en":"Pass the rings and land softly inside the landing zone to clear.",
  "lose_ja":"着地点を外す、または強く着地しすぎると終了。","lose_en":"Miss the landing zone or land too hard and the run ends."},
 {"id":"maze","ja":"重力迷路","en":"Gravity Maze","desc":"傾きで鉄球を緑のゴールへ。迷路は毎回変化","de":"Tilt the ball towards the green goal; a new maze each run","mode":"fixed","land":false,"unit":"maze","color":"#e2cb99","axes":"xy","guide_ja":"傾けて鉄球をゴールへ","guide_en":"Tilt to roll the ball to the goal",
  "goal_ja":"盤面を傾けて鉄球を転がし、緑のゴールへ導こう。","goal_en":"Tilt the board to roll the steel ball into the green goal.",
  "how_ja":"端末を傾けると鉄球がその方向へ転がる。壁・落とし穴・壁なしの崖に注意。","how_en":"The ball rolls the way you tilt. Watch out for walls, holes and wall-less cliff edges.",
  "win_ja":"鉄球を緑のゴールに入れればクリア（早く入れるほど高得点）。","win_en":"Get the ball into the green goal to clear — faster runs score higher.",
  "lose_ja":"落とし穴や崖に落ちる、または制限時間（35秒）を過ぎると終了。","lose_en":"Fall into a hole or off a cliff, or run out of time (35 seconds), and the run ends."}
]
