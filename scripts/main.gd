extends Node2D
## 余额=积分。开局负债(0)，敲猪赚钱还账；账单按天无限送达且金额逐日上涨，只有余额≤0破产一个终点（无通关结算）。

signal pig_broken(points: int)
signal card_opened

const SETTINGS_PATH := "res://data/balance.json"
const META_PATH := "user://hammerpig_meta.cfg"
const PREVIOUS_PROJECT_NAME := "敲猪还债"
const STORY_PATH := "res://data/story.json" # 背景设定与全部叙事文案（赌徒心理那几句也在里面）
const BILLS_PATH := "res://data/bills.json" # 账单目录（水费/电费/煤气…）与开局张数
const GUIDES_PATH := "res://data/guides.json" # 卡点指引：触发阈值、动态文案与收敛参数
const BILL_STACK := Rect2(1088, 360, 168, 210) # 那一沓纸最上面那张的落位（层叠往上堆）
const LEDGER_RECT := Rect2(90, 76, 1100, 578) # 摊开的账本（浮层）
const DETAIL_RECT := Rect2(430, 110, 420, 570) # 单张账单放大的样子（浮层）
const DETAIL_PAY := Rect2(464, 560, 160, 54) # 大账单上的「还 ¥xx」
const DETAIL_CLOSE := Rect2(656, 560, 160, 54) # 大账单上的「放回」
## 收工「还账单」三按钮：只弹付得起的，想挑着还或一键收尾都行
const REVIEW_PAY := Rect2(448, 560, 120, 54)
const REVIEW_DEFER := Rect2(580, 560, 120, 54)
const REVIEW_DEFER_ALL := Rect2(712, 560, 120, 54)
const REVIEW_ESC_HOLD := 0.55 # 长按 Esc 触发「全部暂缓」的阈值（秒）
const CARD_RECT := Rect2(510, 290, 260, 250)
const UPGRADE_CARD_RECTS := [Rect2(150, 252, 290, 390), Rect2(495, 252, 290, 390), Rect2(840, 252, 290, 390)]
const CONTINUE_RECT := Rect2(535, 563, 210, 52)
const LEGACY_SHOP_RECT := Rect2(400, 563, 120, 52) # 结算面板上的「技能树」按钮（在再来一轮左边）
const LEGACY_PANEL := Rect2(64, 80, 1152, 584) # 技能树全屏面板
const LEGACY_CLOSE_RECT := Rect2(1050, 600, 110, 40) # 商店关闭按钮（鼠标玩家的出口；键盘 B/Esc 也行）
const INTRO_RECT := Rect2(88, 482, 246, 56) # 开场序幕的「敲开第一只」按钮
const NAV_BAR_RECT := Rect2(612, 18, 652, 56)
const BILL_NAV_RECT := Rect2(616, 23, 124, 46)
const SKILL_TREE_BUTTON_RECT := Rect2(740, 23, 96, 46)
const SHOP_NAV_RECT := Rect2(836, 23, 72, 46) # 商店：打开 ShopLayer（存钱罐猪猪货架 + 道具商店）
const PIGDEX_NAV_RECT := Rect2(908, 23, 88, 46) # 存钱罐：查看猪的等级/图鉴
const BAG_NAV_RECT := Rect2(996, 23, 80, 46) # 背包：打开独立 BagLayer（锤子 + 技能道具）
const GAME_MONEY_RECT := Rect2(1076, 23, 112, 46) # GAME FOR MONEY：赌徒心理小游戏入口（玩法未做，占位）
const RESET_RECT := Rect2(1188, 23, 74, 46)
const DAY_END_SHOP_RECT := Rect2(280, 634, 158, 48) # 结算卡片底部：商店
const DAY_END_SKILL_RECT := Rect2(448, 634, 158, 48) # 结算卡片底部：技能树
const DAY_END_PAY_RECT := Rect2(616, 634, 188, 48) # 底部中间「还账单」：休息前依次弹出未还账单警示
const DAY_END_NEXT_RECT := Rect2(814, 634, 190, 48)
## —— 桌边钱堆：真实硬币，1 枚 = ¥1，50 枚一摞，摞满往右开新摞 ——
const PILE_ORIGIN := Vector2(232.0, 205.0) # 第一摞硬币的落位（桌面远端左起，靠桌后沿摆，避开锤子挥动区）
const PILE_STACK_GAP := 33.0 # 摞与摞的横向间距（略大于币径，摞之间留一条缝）
const PILE_COIN_RADIUS := 15.0
const PILE_LAYER_STEP := 1.7 # 一摞 50 枚时的层距（只露出一条侧壁）；再高会自动压缩，让顶边停在顶部 HUD 下方
const PILE_COINS_PER_STACK := 50
const PILE_MAX_STACKS := 24 # 一排最多摆几摞：右端到 x≈991，铺满桌面后沿又避开右侧道具
const PILE_MAX_LAYERS := 150 # 一排放满后不再开新排，多出来的硬币继续往上摞；单摞最多 150 枚
const PILE_MAX_COINS := PILE_MAX_STACKS * PILE_MAX_LAYERS # ¥3600
const PILE_FILL_RATE := 26.0 # 钱堆逐枚追平余额的速度（枚/秒）：再快就看不清"一枚一枚摞上去"
const COLLECT_BOARD_RECT := Rect2(446, 152, 130, 70) # 催收预警牌：挂在体力牌和日历牌之间。只报信不可点 —— 躲债只由条件触发
const PIG_BOUNDS := Rect2(270, 320, 740, 310) # 小猪在赌桌上的活动范围；同时决定 3D 桌板大小。
# ↑ 纵向从 230 撑到 310：小猪要铺满整张桌子，挤在中间一条带子里看不出"满桌都是猪"
const PIG3D_SIZE := 138.0 # 3D 猪纹理的绘制边长（基准；实际尺寸见 pig_size()，由 pig_draw_size 配置）
const MAX_PARTICLES := 70 # 粒子上限：狂热时一秒连碎好几只，别让金币堆到掉帧
const PIG3D_OFFSET := Vector2(0, -10) # 纹理中心相对猪身体中心的偏移
const FLEE_RADIUS := 170.0 # 锤子靠这么近，怕锤的猪就开始逃（flee 倍率随猪种配置）
const DESK_RECT := Rect2(110, 260, 1060, 396) # 桌面外框的屏幕矩形（3D 桌板按它反算尺寸）
## 账单考核浮层：上半屏是 HUD（标题 / 金额 / 计时），下半屏是一整块 3D 舞台。
## 舞台矩形同时是：3D 视口的像素尺寸、2D 回退的绘制区、金币与催债人的活动边界。
const CHALLENGE_PANEL := Rect2(40, 118, 1200, 574)
const CHALLENGE_STAGE := Rect2(56, 300, 1168, 372)
## 摆钱凑整：三张路子横排在舞台里，卡面尺寸固定 —— 玩家第二次遇到就认得版式。
const COLLECT_CARD_SIZE := Vector2(300, 268)
const COLLECT_CARD_Y := 318.0
const COLLECT_CARD_GAP := 44.0
## 原作手感：锤子自己按节奏一锤一锤落下，玩家只需移动鼠标瞄准（见 _auto_swing_wanted）。
## 按住左键是可选的加码蓄力：按满变成重锤 —— 收益 ×1.5、伤害 +1，
## 但蓄力这半秒猪会跑，砸空还要额外付一次代价。
const CHARGE_MAX := 0.55
const CHARGE_POWER := 0.5 # 满蓄力最终倍率 = 1 + 0.5 = 1.5
const CHARGE_DAMAGE_AT := 0.75 # 蓄力超过七成才加伤害，避免"轻轻按住"就白拿一血
const ART_DIR := "res://assets/art/" # AI 生成的西部风素材目录（运行时直接读 PNG，不依赖 import）
# 自定义鼠标光标：金色立体箭头（常态 / 悬停可点按钮时更亮），由 tools/gen_cursor.gd 生成；
# 热点在箭尖，点击时刚好用箭尖指在目标上。
const CURSOR_NORMAL_ART := "res://assets/art/cursor_gold.png"
const CURSOR_HOVER_ART := "res://assets/art/cursor_gold_hover.png"
const CURSOR_HOTSPOT := Vector2(3.0, 2.0) # 与 tools/gen_cursor.gd 的 HOT 一致
# 界面按钮 / 导航文字统一用与光标相同的金色；鼠标悬停、按下或选中时变成白色
const UI_GOLD := Color("#c79a5e")
const UI_GOLD_HOVER := Color.WHITE
const PIG_TEXTURE_FILES := { # 猪种 id → 素材文件名（不含扩展名）；没列到/没生成的种类回退 3D 图元
	"piggy": "pig_normal",
	"stripe": "pig_stripe",
	"mini": "pig_mini",
	"gold": "pig_gold",
	"debt": "pig_debt",
	"glass": "pig_glass",
	"fat": "pig_fat",
}
var settings: Dictionary
var story: Dictionary = {} # 背景设定（data/story.json）；读不到就用 {} 走内置兜底文案
var bill_data: Dictionary = {} # 账单目录（data/bills.json）
var bills: Array[Dictionary] = [] # 已送达、仍待处理的账单
var unissued_bills: Array[Dictionary] = [] # 本局固定账单序列中尚未送达的部分
var quick_paid_timer := 0.0
var quick_paid_text := ""
var paid_count := 0 # 本局已还掉的张数
var paid_stamp_elapsed := -1.0 # 已付印章动画；-1 表示当前没有动画
var paid_stamp_bill: Dictionary = {}
var paid_stamp_rect := DETAIL_RECT
var card_return_phase := "playing" # 抽完奖励卡回到哪个阶段：游玩中还款回 playing，收工核对还账回 day_end
var bill_review_active := false # 收工画面「还账单」：只逐张弹出当前余额付得起的账单
var bill_review_queue: Array[Dictionary] = [] # 当前余额下待弹出的可支付账单（持有 bills 字典引用）
var bill_review_bill: Dictionary = {} # 当前弹出的那张账单；为空且 active 时显示「余额不足」汇总卡
var bill_review_total := 0 # 本轮可还张数（每次付款后按余额重算，用于「第 x / n 张」）
var bill_review_shown := 0 # 本轮已弹出到第几张（1 起）
var bill_review_done: Array[Dictionary] = [] # 本轮已处理（支付或暂缓）的可支付账单引用，重算后不重复弹
var bill_review_skipped: Array[Dictionary] = [] # 因余额不足自动暂缓的账单引用（顶部汇总用）
var bill_review_esc_hold := -1.0 # Esc 按住计时；-1 表示未按住，达到阈值触发「全部暂缓」
var settlement_elapsed := 0.0 # 结算金币入库动画计时
var day_end_elapsed := 0.0
var day_start_broken := 0
var day_start_hits := 0
var day_start_paid_count := 0
var day_start_pig_income := 0
var day_start_earned_total := 0
const HELP_BUTTON := Rect2(54, 744, 116, 32)
const BUILD_BUTTON := Rect2(306, 744, 174, 32)
const PIGDEX_BUTTON := Rect2(180, 744, 116, 32) # 猪图鉴入口（帮助按钮右侧）
const PIGDEX_CLOSE := Rect2(910, 148, 84, 34)
var help_open := false
var pigdex_open := false # 猪图鉴：展示每种猪的 HP 与金币掉落概率档位
var bill_open := false # 账本是否摊开（摊开时游戏暂停）
var bill_page := 0 # 账本翻到第几页
var bill_detail := -1 # 正在放大看第几张（-1 = 没在看）
var gamble_state := "none" # none / bet（选择下注）/ ready（桌上金币待敲）/ strike / flip / result
var gamble_t := 0.0 # 抛硬币动画与结果定格的计时
var gamble_dim := 0.0 # 命运金币舞台的聚光灯暗度：周围压暗、中央留亮，进出平滑过渡
var gamble_heads := true # 这一抛是正面还是反面
var gamble_assets_before := 0
var gamble_bet := 0
var gamble_dragging := false # 下注滑条是否正在被拖动
var gamble_round := 0 # 已结算的命运金币局数：进入门槛按 50 → 200 → 400 → 600 … 逐次叠加
var unpaid_bills := 7 # = bills.size()：应付掉一张 -1，逾期 +1（越欠越多）
var intro_open := false # 开场标题封面是否正在显示（headless 下自动关掉，免得挡住自动化测试）
var cover_t := 0.0 # 封面动画计时：独立于 elapsed（_process 里一堆模态提前 return，elapsed 未必累加）
var story_page := 0 # 开场剧情对话当前页（0 起）；截图脚本写 99 表示跳过，不会触发对话
var story_t := 0.0 # 剧情打字机计时（秒）：逐字显示当前页正文
var story_active := false # 开场剧情对话是否正在显示（封面点开始后、进入游戏前）
var story_done := false # 存档位：剧情只播一次，之后封面直接开打
var tutorial_step := 0 # 新手引导：0 未启动 1 瞄准 2 蓄力砸 3 收尾横幅 4 完成/跳过
var tutorial_t := 0.0 # 收尾横幅计时
var tutorial_gain := 0 # 第一只猪的收入：收尾横幅展示用
var tutorial_done := false # 存档位：教学只带第一次，之后直接开打
var guide_cfg: Dictionary = {} # data/guides.json 配置
var guide_shop_done := false # 旧存档位，保留读写兼容
# 卡点观测器：不在局内弹窗，只在收工结算页决定「技能树」或「商店」哪个按钮亮起
var guide_new_pig_hp := 0 # 新解锁猪里的最高血量
var guide_hard_pig_id := "" # 正在被反复敲却砸不碎的猪种 id
var guide_hard_hits := 0 # 对高血猪的有效命中次数（未击碎）
var guide_hard_broken := false # 本局是否已经砸碎过任意高血猪
var pigs: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var popups: Array[Dictionary] = []
var cursor_hidden := false # 系统箭头有没有被锤子顶掉（见 sync_cursor）
var _cursor_default_shape := Input.CURSOR_ARROW # 当前给系统设定的默认光标形态（箭头/手型），避免每帧重复 set
var seen_types := {} # 已经见过哪些种类的猪（用来决定要不要弹一句说明）
var tip_queue: Array = [] # 排队待显示的说明，一条一条放，别一次糊三条
var tip_text := ""
var tip_timer := 0.0
var score := 0
var hud_coin_balance := 0.0 # 余额金币堆的视觉进度；猪的收入通过飞币逐枚入账
var pile_coins_shown := 0.0 # 钱堆当前已经摞上去的枚数：逐枚追平 hud_coin_balance，砸猪时看得见一枚一枚落定
var coin_flights: Array[Dictionary] = []
var coin_land_pulse := 0.0
var hits := 0
var broken := 0
var phase := "playing" # playing / card / challenge / finished / bankrupt
var cooldown := 0.0
var impact_timer := 0.0
var impact_position := Vector2.ZERO
var impact_broken := false
var shock_fx: Array[Dictionary] = [] # 电击锤连锁的蓝色电弧：{from, to, life, seed}
var golden_fx: Array[Dictionary] = [] # 黄金锤命中的金光特效：{point, t, sparks}
var toy_fx: Array[Dictionary] = [] # 玩具锤命中的白光特效：{point, t, shards}
var charging := false # 左键按住中
var charge_t := 0.0 # 已经蓄了多久
var charge_time := 1.0 # 重力锤：蓄满所需时间（锤子数据注入）
var stun_t := 0.0 # 重力锤落地硬直：这段时间不能挥锤
var charge_pig := -1 # 按下那一刻瞄准的猪（松手时它没跑远就还砸它）
var pending_strike: Dictionary = {} # 冷却期间按下的那一锤：冷却一结束立刻补上，不静默丢点击
var pending_t := 0.0
## 半空中的挥锤队列：玩家每点一次就排一锤，锤子落地那一帧（SWING_CONTACT 秒后）才结算命中。
## 用队列而不是单个计时器：冷却 0.18s 比一挥更快，连点时要保证每一锤都算数、且按点击顺序落地。
var swing_queue: Array[Dictionary] = [] # 每项 {t: 剩余秒数, point: 点击落点, power, pig: 当时瞄准的猪}
var pending_challenge: Dictionary = {} # 日历刚撞到期、等这一帧收尾就弹的账单考核
var bill_notice_open := false # 账单到期时自动弹出的单张通知
var bill_notice_tag := ""
var bill_notice_shown_this_run := false # 每局只自动弹一次账单通知；后续新账单静默入账，不打断节奏
var challenge_warn_t := 0.0 # 考核预告倒计时：挂起后先亮横幅，归零才开考 —— 别在小游戏一结束就突袭
var challenge_rest_t := 0.0 # 喘息冷却：考核刚结束的几秒里不再挂新考核，也不把到期票盖成逾期
var challenge_count := 0 # 本局已触发的账单考核次数（上限见 bills.json 的 challenge_max_per_run）
var challenge_bill_tag := "" # 本次考核绑定的账单编号；空 = 不绑账单（老式通用考核）
var challenge_label := "" # 考核面板上那句"谁到期了、多少钱"
var collection_mode := false # 本次考核是房东上门躲债：赢了是房租延期（拖延），输了当场逾期
var swing := 0.0
var swing_duration := SWING_TIME # 当前这一挥的总时长：所有锤子统一挥锤节奏，快慢只体现在冷却间隔
var swing_contact_clearance := 0.02
const BillManagerScript := preload("res://scripts/bill_manager.gd")
const Hammer3DScript := preload("res://scripts/hammer3d.gd")
const CardBuildScript := preload("res://scripts/card_build.gd")
const DayEventsScript := preload("res://scripts/day_events.gd")
const EscapeScript := preload("res://scripts/escape.gd")
const ItemShopScript := preload("res://scripts/shop.gd") # 徐欣雨的道具商店：锤子/技能/背包/快捷栏
var bills_fx # 账单效果：电费停电 / 信用卡利息 / 房租催收（BillManagerScript 实例）
const Coin3DScript := preload("res://scripts/coin3d.gd") # 用户的雕塑硬币（金/银）3D 渲染器
var coin3d_gold # 金币纹理：飞向账堆的余额币
var coin3d_silver # 银币纹理：砸猪时爆出的小币
var coin3d_gold_back # 金币背面：掉落币正反面混搭
var coin3d_silver_back # 银币背面：掉落币正反面混搭
## 硬币 3D 倾角帧：模型真实旋转渲染（-75°..+75° 每 15°），能看到侧壁厚度，不再是压扁的平面贴图
const COIN_TILTS := [-75.0, -60.0, -45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0, 60.0, 75.0]
const COIN_TABLE_SQUASH := 0.68 # 落桌金币沿屏幕纵轴的透视压扁比：贴合斜视桌面的椭圆比例
var coin_frames: Dictionary = {} # "gold"/"silver" -> Array[Texture2D]
var coin_flat_frames: Dictionary = {} # "gold"/"silver" -> [正面, 背面]，平躺币：椭圆币面 + 侧壁厚度（真 3D 俯视渲染）
var desk_grip: Node3D # 桌面 3D 模式实际手持的「手+锤」模型节点（draw_hammer 驱动）
var _desk_grip_path := "" # desk_grip 当前加载的模型路径，避免重复重建
var grip3d: SubViewport # 独立透明视口：只画手+锤，叠在猪与钱堆之上（手悬在桌面上方，不该被桌上物件切掉）
var _grip_cam: Camera3D
var fate_view: Coin3D
var hammer3d # 独立透明视口中的立体锤光标
var earned_total := 0 # 本局累计赚到的钱（房租催收按它跨阈值触发）
var pig_income_total := 0 # 本局由敲碎存钱罐直接获得的金币
var last_observed_score := 0
var vignette_tex: ImageTexture # 停电暗角贴图（开局生成一次）
var spotlight_tex: ImageTexture # 场景聚光灯遮罩：中央光池透明、四周压到近黑
var glow_tex: ImageTexture # 灯泡辉光贴图：中心亮、边缘透明的径向渐变（开局生成一次）
var bulb_tex: Texture2D # 精绘灯泡精灵（tools/gen_bulb.py 离线生成）：玻璃渐变/灯丝辉光/黄铜灯座都烤在图里
var paper_atlas: Dictionary # 旧报纸账单贴图：key "宽x高" → 变体数组（tools/gen_newsprint.py 离线生成，撕边缺角烘在 alpha 里）
var bonus_timer := 0.0 # 支付电费后的挥锤冷却减免还剩多久
var blackout_fade := 0.0 # 停电暗化的渐入进度（0→1，避免闪进闪出）
var collection_flash := 0.0 # 房东催收的红色警告脉冲
var hammer_position := Vector2(1030, 540)
var hammer_lean := 0.0 # 手+锤整体绕打击面转的角度：由光标相对右下角手臂基点的方位决定，鼠标走到哪手就转到哪
## 手+锤模型在每个仰角下「最低点比打击面低多少」（未乘缩放）：用来把整件手锤在竖直方向垫高到桌面上方，
## 避免手/柄插进桌面。角度（elevation）本身一律不改，只调高度。
const GRIP_SAFE_GAP := 0.025 # 手/锤最低点离桌面的安全间隙（世界单位）
var _grip_low_table := PackedFloat32Array() # 下标=仰角度数 0..90，值=最低点在打击面下方多少（负=更低）
## 命中点相对鼠标的偏移：系统箭头藏起来后锤子就是指针，判定点 = 鼠标 + 这个偏移。
## 准心画在判定点，锤头圆头（打击面）也压在判定点上 —— 所见即所判，指哪打哪。
const AIM_OFFSET := Vector2(-42, 38)
## 电击锤：主目标伤害由 shop.json 的 damage 给到普通锤的 140%，命中后自动放电连锁。
## 连锁半径按桌面尺度 100px ≈ 1 米折算：2.5 米 = 250px；最多 4 只，各吃普通锤 60% 的伤害。
const SHOCK_CHAIN_RADIUS := 250.0
const SHOCK_CHAIN_MAX := 4
const SHOCK_CHAIN_DAMAGE_MUL := 0.6
const SHOCK_FX_LIFE := 0.45 # 电弧 + 被连锁小猪闪蓝的持续时间（秒）
const SHOCK_ZAP_TINT := Color(0.62, 0.86, 1.0) # 被电流波及的小猪闪蓝的染色
## 玩具锤：轻快短促的白光反馈 —— 快速放大的白色冲击圈 + 少量白色碎屑。
const TOY_FX_LIFE := 0.35
## 黄金锤：纯单体高额重击（伤害由 shop.json 的 damage 给到普通锤 180%），没有连锁/范围伤害。
## 特效分两层：0.2 秒核心爆闪，0.6 秒双层金色冲击波 + 火星 + 地面光晕。
const GOLDEN_FLASH_TIME := 0.2
const GOLDEN_WAVE_TIME := 0.6
## 挥锤节奏（秒）：举锤 → 加速下砸 → 落地（此刻才结算命中）→ 压住 → 回弹落定。
## 原来是 0.48 秒走完全程、点击当帧就结算（金币比锤子早落地 0.2 秒），挥锤快得不像真人；
## 现在整挥 0.74 秒，命中判定跟着锤头落地走。
const SWING_RAISE := 0.36 # 举锤
const SWING_DROP := 0.16 # 加速下砸
const SWING_HOLD := 0.07 # 圆头压在命中点上
const SWING_SETTLE := 0.31 # 回弹落回原位
const SWING_CONTACT := SWING_RAISE + SWING_DROP
const SWING_TIME := SWING_CONTACT + SWING_HOLD + SWING_SETTLE
var card_type := "" # "reward" / "double" / "collect" / "dodge"
var card_offers: Array[Dictionary] = [] # 三选一卡片：本局升级与即时奖励
var hammer_damage_bonus := 0
var stamina_cost_reduction := 0.0
var earnings_multiplier := 1.0
var combo_bonus_per_hit := 0
var hammer_reach_multiplier := 1.0
var hammer_cooldown_reduction := 0.0
var stamina_regen_bonus := 0.0
var run_crit_bonus := 0.0 # 卡片提供的本局暴击率
# --- 代价型构筑卡：改变打法，而不是只把数字调大 ---
var stamina_max_multiplier := 1.0 # 孤注一掷：体力上限倍率（0.6）
var type_value_bonus: Dictionary = {} # 玻璃猎人：猪种 id → 收益倍率（{"glass": 3.0}）
var unlocked_pig_ids: Array[String] = ["piggy"] # 每局开局只有粉猪；其余猪种要在商店花钱解锁
# —— 猪种等级（对齐原作 Bills Must Be Paid 的 Piggies 页）：砸得越多，这种猪越值钱 ——
# 等级挂在"猪种"上而不是单只猪、也不是单局：跨局保留（写进 meta 存档）。
var pig_levels: Dictionary = {} # 猪种 id → 等级（1 起）
var pig_xp: Dictionary = {} # 猪种 id → 当前等级内已攒的经验（= 已砸碎只数）
var type_value_penalty := 1.0 # 玻璃猎人：没被点名的猪种收益倍率（0.7）
var light_hammer_off := false # 断臂求生：轻锤不再出伤害
var heavy_hammer_multiplier := 1.0 # 断臂求生：重锤伤害倍率（2.0）
var pay_greed_per_pay := 0.0 # 守财奴：每还掉一张账单，永久收益 +这么多
var pig_size_multiplier := 1.0
var pig_population_doubled := false
const SaloonCards = preload("res://scripts/saloon_cards.gd")
var card_ui = SaloonCards.new()
var card_pop := 0.0 # 卡片弹出动画的计时（0 → 0.16 秒内放大到位）
var card_flip_sfx := 0 # 三张奖励牌依次翻面：已播到第几张的翻牌声（弹出过程里逐张响）
## 本局构筑条：卡片加成分到技能树的五条分支上，常驻在体力牌正下方。
const BUILD_BRANCH_NAMES := ["体力", "幸运", "锤子", "财富", "技巧"]
const BUILD_BRANCH_COLORS := [
	Color("#79b98e"), Color("#e5bc63"), Color("#d78b68"), Color("#73afc9"), Color("#b49adb")
]
var build_bars: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0] # 五条进度条的显示值，平滑追赶真实比例
var challenge_streak := 0
var bill_amount := 30
var bill_time := 10.0
var bill_timer := 0.0
var collected := 0
var coins: Array[Dictionary] = [] # 3D 舞台的硬币槽：凑钱关已改成"摆钱凑整"，这里恒为空
# —— 摆钱凑整（凑钱关）：桌上摊 3 张「来钱路子」，选一张，钱进袋、代价也进账 ——
var collect_cards: Array[Dictionary] = [] # 当前这一轮的三张路子（稳 / 中 / 猛）
var collect_round := 1 # 第几轮
var collect_rounds := 4 # 本关一共能给几次选择
var collect_pick_t := 0.0 # 选中后的结算停顿：这半秒里不接受点击，卡面要抬起来
var collect_picked := -1 # 刚选中的那张（高亮 + 其余变暗）
var collect_debt := 0 # 本关为了凑钱多签下的账（结算小结用）
var collect_pain := 0.0 # 本关为凑钱耗掉的力气（结算小结用）
var double_timer := 0.0
var wheel # 幸运转盘：独立子节点，低侵入，只读写 main 的公开状态
var build # 卡片2.0：构筑/成长卡系统（合并版移植），低侵入
var day_events # 天数里程碑小游戏（当铺/赌桌/电话）：独立子节点，低侵入
var escape # 逃跑场面（夺门而出+双车道跑酷）：替换旧的圆圈躲弹幕，独立子节点
var combo_count := 0
var combo_timer := 0.0
var combo_max := 0
var best_gain := 0 # 本局最大单笔收入（结算高光用）
var gamble_wins := 0 # 赌桌战绩：赢的局数（结算高光用）
var gamble_losses := 0 # 赌桌战绩：输的局数
var hit_stop := 0.0 # 打击顿帧剩余时间：命中瞬间全场定格几帧
var shake := 0.0
var shake_x := 0.0
var shake_y := 0.0
var dodgers: Array[Dictionary] = []
var dodger_spawn_timer := 0.0
var dodger_uid := 0
var dodge_lives := 3
var invincible_timer := 0.0
var elapsed := 0.0
var game_day := 1 # 游戏内日期：按 bills.json 的 income_per_game_day 推进
var meta_shards := 0
var meta_runs := 0
var meta_unlocked: Array[String] = []
var meta_rewarded := false
## 技能树使用本局金币购买，已购买的属性跨局保留。
## 里程碑解锁（steady_start 等）保留自动发放，商店是在其之上“玩家自己选成长方向”的一层。
const SkillTreeV2 = preload("res://scripts/skill_tree_v2.gd")
const LEGACY_ITEMS = SkillTreeV2.LEGACY_ITEMS
const SKILL_PREREQUISITES = SkillTreeV2.SKILL_PREREQUISITES
const SKILL_NODE_POS = SkillTreeV2.SKILL_NODE_POS
const SKILL_NODE_SIZE = SkillTreeV2.SKILL_NODE_SIZE
const SKILL_CARD_ART := {
	"watch": preload("res://assets/skill_cards/watch.svg"),
	"grip": preload("res://assets/skill_cards/grip.svg"),
	"ring": preload("res://assets/skill_cards/ring.svg"),
	"abacus": preload("res://assets/skill_cards/abacus.svg"),
	"flask": preload("res://assets/skill_cards/flask.svg"),
	"wrist": preload("res://assets/skill_cards/wrist.svg"),
	"caffeine": preload("res://assets/skill_cards/caffeine.svg"),
	"force": preload("res://assets/skill_cards/force.svg"),
	"heavy": preload("res://assets/skill_cards/heavy.svg"),
	"rhythm": preload("res://assets/skill_cards/rhythm.svg"),
	"precision": preload("res://assets/skill_cards/precision.svg"),
	"capital": preload("res://assets/skill_cards/capital.svg"),
	"rebate": preload("res://assets/skill_cards/rebate.svg"),
	"salvage": preload("res://assets/skill_cards/salvage.svg"),
	"reserve": preload("res://assets/skill_cards/reserve.svg"),
	"breath": preload("res://assets/skill_cards/breath.svg"),
}
const SKILL_BRANCH_ICON_SHEET := preload("res://assets/skill_cards/branch_icon_sheet.svg")
var skill_feedback := ""
var selected_skill := ""
var skill_flash_id := ""
var skill_feedback_until := 0
var meta_shop: Dictionary = {} # 饰品 id → 已买等级
var shop_open := false # 技能树面板开着时：整局暂停、输入只认商店
var shop # 局内道具商店（锤子/技能/背包/快捷栏）：独立子节点，挂在最上层自绘
var item_system # 道具背包与限时效果全局管理器（ItemSystem 节点），装备锤子换手模靠它
var base_stamina_max := 100.0
var deferred_grip_bonus := 0.0
var base_stamina_decay := 5.0
var stamina := 100.0
var stamina_flash := 0.0
var end_reason := "" # "exhausted"（体力耗尽收工）；通关态已移除
var font: Font = SystemFont.new() # Font 基类：可换成 FontFile 加载得意黑

var pig_tex: Dictionary = {} # 猪贴图：id → Texture2D（缺的键 = 素材还没生成，静默回退原路径）
var title_keyart: Texture2D = null
var cover_font: SystemFont = null
var hammer_tex: Texture2D = null # 握锤的手贴图；null = 用回 3D 锤
var bg_tex: Texture2D = null # 西部酒馆背景；null = 用回纯色底
var pig3d: Array[Pig3D] = [] # 每只猪一个 SubViewport（3D）
var desk3d: Desk3D = null # 3D 木桌背景（全屏 SubViewport）
var pigdex_vp: Array[Pig3D] = [] # 已弃用：图鉴改用 PigdexLayer 的 3D 货架（见 scripts/pigdex_panel.gd）
var pigdex_hover := -1 # 已弃用：悬停提示由 PigdexLayer 自己处理
var pigdex_reveal: Dictionary = {} # 已弃用
var challenge3d: Challenge3D = null # 考核小游戏的 3D 舞台（金币雨 / 催债追捕）
var use_3d := false # 由 balance.json 的 pig_3d 控制，headless 下强制关闭
var use_desk_3d := false # 由 balance.json 的 desk_3d 控制（可单独关桌子、保留 3D 猪）

func _ready() -> void:
	var _font_file := FontFile.new()
	if _font_file.load_dynamic_font("res://assets/fonts/SmileySans-Oblique.ttf") == OK:
		font = _font_file # 得意黑：现代活泼，替代正式的系统字体
	else:
		font.font_names = PackedStringArray(["PingFang SC", "Microsoft YaHei", "Noto Sans SC", "Noto Sans CJK SC"])
	settings = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	base_stamina_max = float(settings.get("stamina_max", 100))
	settings["stamina_max"] = base_stamina_max
	base_stamina_decay = float(settings.get("stamina_decay_per_second", 5.0))
	_refresh_stamina_decay()
	settings["stamina_regen_per_second"] = 0.0
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(STORY_PATH))
	story = parsed if parsed is Dictionary else {}
	var parsed_bills = JSON.parse_string(FileAccess.get_file_as_string(BILLS_PATH))
	bill_data = parsed_bills if parsed_bills is Dictionary else {}
	var parsed_guides = JSON.parse_string(FileAccess.get_file_as_string(GUIDES_PATH))
	guide_cfg = parsed_guides if parsed_guides is Dictionary else {}
	bills_fx = BillManagerScript.new()
	build = CardBuildScript.new() # 卡片2.0：RefCounted，不进场景树，只吃 main 的公开状态
	day_events = DayEventsScript.new()
	add_child(day_events)
	day_events.setup(self)
	escape = EscapeScript.new()
	add_child(escape) # 和 day_events 一样进场景树：生命周期跟着 main，不靠裸引用
	escape.setup(self)
	escape.stage_rect = CHALLENGE_STAGE # 舞台区域由这里注入：跨脚本读常量不做依赖
	shop = ItemShopScript.new()
	add_child(shop) # 最后挂上：商店/背包/快捷栏 HUD 要画在其他界面之上
	shop.setup(self)
	item_system = get_node_or_null("ItemSystem") # 道具背包：独立于商店界面常驻
	load_meta()
	bills_fx.setup(bill_data)
	bills_fx.collection_triggered.connect(_on_collection_triggered)
	vignette_tex = _make_vignette() # 停电暗角用；headless 下也只是生成一张空图，不会崩
	spotlight_tex = _make_spotlight() # 场景聚光灯遮罩：中央光池透明、四周压暗
	glow_tex = _make_glow_texture() # 灯泡光晕/光锥共用：比叠圆片平滑得多，没有硬边色带
	_load_art_textures() # 美术贴图：读不到的键不进字典，绘制处自动回退 3D 图元 / 2D 自绘
	_setup_custom_cursor() # 自定义金色箭头光标：系统箭头/手型都换成主题光标（headless 自动跳过）
	# 商店/背包/图鉴里的 Button 是 Control 节点：统一设成手型悬停，这样悬停时自动用高亮箭头光标
	get_tree().node_added.connect(_on_node_added)
	for existing_btn in find_children("*", "BaseButton", true, false):
		_on_node_added(existing_btn)
	# 开场标题封面：headless 下关掉，否则自动化测试第一下点击会被封面吃掉。
	# 对话式剧情已移除（原作直接开打），封面点一下就进游戏。
	intro_open = bool(story.get("intro_enabled", true)) and not DisplayServer.get_name().contains("headless")
	sync_cursor() # 开场是封面，这里应该是系统箭头：点「敲开第一只」要看得见自己在点什么
	# 3D 猪：headless（dummy 渲染驱动）下没有真实像素，自动回退 2D 自绘
	use_3d = bool(settings.get("pig_3d", true)) and not DisplayServer.get_name().contains("headless")
	use_desk_3d = use_3d and bool(settings.get("desk_3d", true))
	if use_3d:
		if use_desk_3d:
			desk3d = Desk3D.new()
			add_child(desk3d)
			desk3d.build(DESK_RECT, PIG_BOUNDS)
			desk3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			# 手+锤单独渲染到透明视口：用它跟桌面同一机位/灯光，但绘制顺序放在钱堆、猪之后，
			# 锤子悬在桌面上方就不会被桌上的硬币堆或小猪“切穿”（穿模）。
			grip3d = SubViewport.new()
			grip3d.size = Vector2i(1280, 800)
			grip3d.transparent_bg = true
			grip3d.own_world_3d = true
			grip3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			add_child(grip3d)
			_grip_cam = Camera3D.new()
			_grip_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			_grip_cam.fov = Desk3D.FOV
			_grip_cam.current = true
			grip3d.add_child(_grip_cam)
			var grip_key := DirectionalLight3D.new()
			grip_key.position = Vector3(4.0, 7.0, 5.0)
			grip_key.look_at_from_position(grip_key.position, Vector3.ZERO)
			grip_key.light_color = Color("#ffe0ba")
			grip_key.light_energy = 0.88
			grip3d.add_child(grip_key)
			var grip_fill := DirectionalLight3D.new()
			grip_fill.position = Vector3(-5.0, 3.0, -3.0)
			grip_fill.look_at_from_position(grip_fill.position, Vector3.ZERO)
			grip_fill.light_color = Color("#d4b18b")
			grip_fill.light_energy = 0.21
			grip3d.add_child(grip_fill)
			var grip_env := WorldEnvironment.new()
			var grip_environment := Environment.new()
			grip_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			grip_environment.ambient_light_color = Color("#8d7155")
			grip_environment.ambient_light_energy = 0.27
			grip_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			grip_environment.tonemap_exposure = 0.78
			grip_env.environment = grip_environment
			grip3d.add_child(grip_env)
			var lamp := desk3d.find_child("WarmDeskLamp", true, false) as SpotLight3D
			if lamp != null:
				var grip_lamp := SpotLight3D.new()
				grip_lamp.light_color = lamp.light_color
				grip_lamp.light_energy = lamp.light_energy
				grip_lamp.spot_range = lamp.spot_range
				grip_lamp.spot_angle = lamp.spot_angle
				grip_lamp.shadow_enabled = false
				grip3d.add_child(grip_lamp)
				grip_lamp.global_transform = lamp.global_transform
			if ResourceLoader.exists(Hammer3DScript.GRIP_ASSET):
				var grip_scene := load(Hammer3DScript.GRIP_ASSET) as PackedScene
				if grip_scene != null:
					desk_grip = grip_scene.instantiate() as Node3D
					desk_grip.hide()
					grip3d.add_child(desk_grip)
					_desk_grip_path = Hammer3DScript.GRIP_ASSET
					_rebuild_grip_low_table()
		for i in range(pig_count()): # 一只猪一个 SubViewport，数量跟着网格走
			var vp := Pig3D.new()
			add_child(vp)
			pig3d.append(vp)
		if bool(settings.get("challenge_3d", true)):
			challenge3d = Challenge3D.new()
			add_child(challenge3d)
			challenge3d.build(CHALLENGE_STAGE) # 舞台像素 = 屏幕像素，映射不用再算缩放
	if not DisplayServer.get_name().contains("headless"):
		hammer3d = Hammer3DScript.new()
		add_child(hammer3d)
		if item_system != null:
			item_system.apply_equipped_hand() # 已装备的锤子补建后补换模型
		coin3d_gold = Coin3DScript.new()
		coin3d_gold.variant = "gold"
		add_child(coin3d_gold)
		coin3d_silver = Coin3DScript.new()
		coin3d_silver.variant = "silver"
		add_child(coin3d_silver)
		coin3d_gold_back = Coin3DScript.new()
		coin3d_gold_back.variant = "gold"
		coin3d_gold_back.back_face = true
		add_child(coin3d_gold_back)
		coin3d_silver_back = Coin3DScript.new()
		coin3d_silver_back.variant = "silver"
		coin3d_silver_back.back_face = true
		add_child(coin3d_silver_back)
		reset_game()
	# 币帧只是 PNG 加载（Image.load_from_file），headless 也要有：封面散币用的是 3D 平躺帧
	_load_coin_frames()


## 读一张美术 PNG 成纹理。走 Image.load_from_file 而不是 load()：仓库里没有 .import 文件也能用；
## 文件不存在 / 解码失败都返回 null（先 file_exists 探路，不往控制台报错），绘制处静默回退。
func _load_png_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as Texture2D
		if imported != null:
			return imported
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	# 这些贴图在游戏里几乎都是缩小绘制的（金币 256→22px、账单纸 420→182px）。
	# 不带 mipmap 时缩小采样只取单个纹素，边缘会跳、细节会糊成噪点；
	# 生成 mipmap 后缩小时才能按层级正确平均，小尺寸下轮廓才干净。
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## 美术贴图总入口：猪按种类各一张，外加锤子与酒馆背景
func _load_art_textures() -> void:
	title_keyart = _load_png_texture(ART_DIR + "title_cover_warm.png")
	for id in PIG_TEXTURE_FILES:
		var tex := _load_png_texture(ART_DIR + String(PIG_TEXTURE_FILES[id]) + ".png")
		if tex != null:
			pig_tex[id] = tex
	hammer_tex = _load_png_texture(ART_DIR + "hammer_hand.png")
	bg_tex = _load_png_texture(ART_DIR + "bg_western.png")
	bulb_tex = _load_png_texture(ART_DIR + "bulb_lit.png")
	# 旧报纸账单贴图：四种显示尺寸 × 各几张变体，按账单号挑一张
	for key in ["236x74", "182x100", "420x570", "46x30"]:
		var variants: Array[Texture2D] = []
		for i in range(4):
			var tex := _load_png_texture(ART_DIR + "billpaper_%s_%d.png" % [key, i])
			if tex == null:
				break
			variants.append(tex)
		if not variants.is_empty():
			paper_atlas[key] = variants


## 开局/重开：账单按天无限生成（无固定总数），开局只铺第一张待还账单。
## 之后每推进一个游戏日，advance_calendar() 调 make_bill_for_day() 现场送达一张。
func roll_bills() -> void:
	bills.clear()
	unissued_bills.clear()
	help_open = false
	quick_paid_timer = 0.0
	paid_count = 0
	bill_open = false
	bill_page = 0
	bill_detail = -1
	bill_notice_open = false
	bill_notice_tag = ""
	bill_notice_shown_this_run = false
	_reset_bill_review()
	card_return_phase = "playing"
	var first := make_bill_for_day(1)
	if not first.is_empty():
		bills.append(first)
	sort_bills()
	bills_fx.reset()
	bills_fx.sync(bills)


## 按天现造一张账单：金额随天数线性上涨（growth 每天叠加），越往后越还不起。
## 替代原来"开局抽固定 24 张"的有限序列 —— 债务没有尽头，只有破产一个终点。
func make_bill_for_day(day: int) -> Dictionary:
	var picks: Array = bill_data.get("catalog", [])
	if picks.is_empty():
		return {}
	var t: Dictionary = picks[randi() % picks.size()]
	var day_index := maxi(0, day - 1)
	var growth := float(bill_data.get("daily_amount_growth", 0.12))
	var scale := 1.0 + growth * float(day_index) # 第 1 天 ×1，第 10 天 ×2.08，第 30 天 ×4.48
	var base := float(t.get("amount", 30)) * float(bill_data.get("campaign_amount_multiplier", 0.5))
	var grace := randi_range(int(bill_data.get("first_due_min_days", 4)), int(bill_data.get("first_due_max_days", 16)))
	var opening_amount: Array = bill_data.get("opening_bill_amount", [20, 35])
	return {
		"name": String(t.get("name", "账单")) + " · 第" + str(day) + "期",
		"amount": randi_range(int(opening_amount[0]), int(opening_amount[1])) if day == 1 else maxi(1, roundi(base * scale * randf_range(0.75, 1.3))),
		"no": str(1000 + randi() % 8999),
		"due": format_game_date(day + grace),
		"due_day": day + grace,
		"issue_day": day,
		"overdue": false,
		"id": String(t.get("id", "")),
		"effect_id": String(t.get("effect_id", "")),
	}


## 排序 + 同步 unpaid_bills（列表长度就是未付张数，不再单独计数）
func sort_bills() -> void:
	bills.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.amount) < int(b.amount))
	unpaid_bills = bills.size() + unissued_bills.size()


func bills_total() -> int:
	var total := 0
	for b in bills:
		total += int(b.amount)
	return total


func bill_pay_amount(index: int) -> int:
	if index < 0 or index >= bills.size():
		return 0
	var bill: Dictionary = bills[index]
	var amount := int(bill.get("amount", 0))
	if String(bill.get("fee_kind", "")) == "calendar_late":
		return amount # 滞纳金自己就是附加费，别再把自己当成自己的子单叠一遍
	var tag := BillManagerScript.tag_of(bill)
	for child in bills:
		if is_same(child, bill):
			continue
		if String(child.get("source", "")) == tag and String(child.get("fee_kind", "")) == "calendar_late":
			amount += int(child.get("amount", 0))
	return amount


func format_game_date(day_number: int) -> String:
	var normalized := maxi(1, day_number) - 1
	var month := 1 + int(normalized / 30) % 12
	var day := 1 + normalized % 30
	return str(month) + "月" + str(day) + "日"


## 这张账单已经逾期几天：逾期当天算第 1 天，之后每过一天 +1。
func bill_overdue_days(bill: Dictionary) -> int:
	if not bool(bill.get("overdue", false)):
		return 0
	var since := int(bill.get("overdue_since", game_day))
	return maxi(1, game_day - since + 1)


## 逾期第 N 天要还的倍数：逾期 1 天还 2 倍，2 天还 3 倍，每多拖一天再涨一倍。
func bill_overdue_multiplier(overdue_days: int) -> int:
	return 1 + maxi(0, overdue_days)


## 找这张本金账单挂着的滞纳金子单（没有就返回空字典）
func _bill_late_fee_child(tag: String) -> Dictionary:
	for child in bills:
		if String(child.get("source", "")) == tag and String(child.get("fee_kind", "")) == "calendar_late":
			return child
	return {}


## 清掉某张账单挂着的滞纳金子单（房东被甩掉、撤销逾期章时用）
func _remove_bill_late_fee(tag: String) -> void:
	for j in range(bills.size() - 1, -1, -1):
		if String(bills[j].get("source", "")) == tag and String(bills[j].get("fee_kind", "")) == "calendar_late":
			bills.remove_at(j)


## 把一张账单正式标成逾期，并按「逾期几天就收几份本金」挂/更新滞纳金：
## 逾期 1 天 → 本金 + 1 份滞纳金 = 双倍；逾期 2 天 → 三倍；以此类推。
func mark_bill_overdue(bill: Dictionary) -> void:
	if String(bill.get("fee_kind", "")) == "calendar_late":
		return # 滞纳金本身不会再滚滞纳金
	if not bill.has("overdue_since"):
		bill["overdue_since"] = game_day
	bill.overdue = true
	var days := bill_overdue_days(bill)
	var base := int(bill.get("amount", 0))
	var fee := base * maxi(0, days) # 滞纳金 = 本金 × 逾期天数
	var tag := BillManagerScript.tag_of(bill)
	var fee_bill := _bill_late_fee_child(tag)
	if fee_bill.is_empty():
		bills.append({"name": "逾期滞纳金", "amount": fee,
			"no": String(bill.get("no", "")), "due": format_game_date(game_day),
			"origin": String(bill.get("name", "")), # 标明挂在谁头上，账本里能对上原账单
			"source": tag, "fee_kind": "calendar_late", "fee_days": days})
		popups.append({"position": Vector2(780, 300), "life": 1.5,
			"text": String(bill.name) + " 逾期" + str(days) + "天 · 滞纳 ¥" + str(fee) + "（应付 " + str(days + 1) + " 倍）"})
		Sound.play("stamp", 0.75)
		return
	var old_fee := int(fee_bill.get("amount", 0))
	if old_fee != fee or int(fee_bill.get("fee_days", 0)) != days:
		fee_bill["amount"] = fee
		fee_bill["fee_days"] = days
		popups.append({"position": Vector2(780, 300), "life": 1.5,
			"text": "「" + String(bill.name) + "」逾期" + str(days) + "天 · 滞纳金涨到 ¥" + str(fee) + "（应付 " + str(days + 1) + " 倍）"})
		Sound.play("stamp", 0.6)


func advance_calendar(force_new_day := false) -> void:
	# 每收入 ¥135 推进一天；时间跟着玩家的游戏进度走，不依赖现实等待。
	var income_per_day := maxf(1.0, float(bill_data.get("income_per_game_day", 30)))
	var target_day := 1 + int(earned_total / income_per_day)
	if force_new_day:
		target_day = maxi(target_day, game_day + 1)
	while game_day < target_day:
		if bill_notice_open:
			break # 当前账单提示先由玩家处理，避免连续送达把前一张提示覆盖
		game_day += 1
		# 截止日先结算旧账，独立于新账单的送达弹窗；已经逾期的账单每天再滚一次滞纳金（1 天双倍 → 2 天三倍）。
		for bill in bills.duplicate():
			if String(bill.get("fee_kind", "")) == "calendar_late":
				continue
			var due_now: bool = bill.has("due_day") and int(bill.due_day) <= game_day
			if bool(bill.get("overdue", false)) or due_now:
				mark_bill_overdue(bill)
		# 每天现场送达一张新账单：金额随天数上涨，债务没有尽头（原作机制）。
		var arrived := make_bill_for_day(game_day)
		if not arrived.is_empty():
			bills.append(arrived)
			if not bill_notice_shown_this_run:
				# 每局只强制弹一次账单通知；后面送达的账单只飘一条轻提示，不再暂停敲猪
				bill_notice_shown_this_run = true
				bill_notice_open = true
				bill_notice_tag = String(BillManagerScript.tag_of(arrived))
				Sound.play("card")
			popups.append({"position": Vector2(780, 300), "life": 1.4, "text": "新账单送达 · " + String(arrived.name)})
	if bills.size() > 0:
		bills_fx.sync(bills)
		sort_bills()


func bill_status_text(bill: Dictionary) -> String:
	if String(bill.get("fee_kind", "")) == "calendar_late":
		return "逾期附加费"
	if bool(bill.get("overdue", false)):
		return "已逾期 " + str(bill_overdue_days(bill)) + " 天 · 原定 " + String(bill.get("due", "—"))
	return "截止 " + String(bill.get("due", "—"))


func active_bill_synergies() -> Array[Dictionary]:
	var active: Array[Dictionary] = []
	var raw: Variant = bill_data.get("synergies", [])
	if not (raw is Array):
		return active
	for rule in raw:
		if rule is Dictionary and bills_fx.is_synergy_active(String(rule.get("id", ""))):
			active.append(rule)
	return active


func active_synergy_names() -> String:
	var names: PackedStringArray = []
	for rule in active_bill_synergies():
		names.append(String(rule.get("name", "账单联动")))
	return "、".join(names) if not names.is_empty() else "暂无"


func active_synergy_rules_for_bill(bill: Dictionary) -> Array[Dictionary]:
	var related: Array[Dictionary] = []
	var effect_id := String(bill.get("effect_id", ""))
	if effect_id == "":
		return related
	for rule in active_bill_synergies():
		var required: Variant = rule.get("requires", [])
		if required is Array and required.has(effect_id):
			related.append(rule)
	return related


func wrap_text_lines(value: String, max_chars: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	for i in range(value.length()):
		line += value.substr(i, 1)
		if line.length() >= max_chars:
			lines.append(line)
			line = ""
	if line != "":
		lines.append(line)
	return lines


func load_meta() -> void:
	# 自动化脚本会反复模拟胜负，不能读取或改写真实玩家的跨局进度。
	if DisplayServer.get_name().contains("headless"):
		return
	var cfg := ConfigFile.new()
	var path := META_PATH
	if not FileAccess.file_exists(path):
		# 项目改名后 Godot 会使用新的 user:// 目录，首次启动可读取旧进度。
		path = OS.get_user_data_dir().get_base_dir().path_join(PREVIOUS_PROJECT_NAME).path_join(META_PATH.get_file())
	if cfg.load(path) != OK:
		return
	meta_shards = int(cfg.get_value("meta", "shards", 0))
	meta_runs = int(cfg.get_value("meta", "runs", 0))
	var raw: Variant = cfg.get_value("meta", "unlocked", [])
	if raw is Array:
		meta_unlocked.assign(raw)
	var shop: Variant = cfg.get_value("meta", "shop", {})
	if shop is Dictionary:
		meta_shop = shop
	tutorial_done = bool(cfg.get_value("meta", "tutorial_done", false))
	story_done = bool(cfg.get_value("meta", "story_done", false))
	guide_shop_done = bool(cfg.get_value("meta", "guide_shop_done", false))
	var lv: Variant = cfg.get_value("meta", "pig_levels", {})
	if lv is Dictionary:
		for k in lv:
			pig_levels[String(k)] = int(lv[k])
	var xp: Variant = cfg.get_value("meta", "pig_xp", {})
	if xp is Dictionary:
		for k in xp:
			pig_xp[String(k)] = int(xp[k])


func save_meta() -> void:
	# load 有守卫，save 也要：headless 测试跑 legacy_buy 时不能把假进度写进真实存档
	if DisplayServer.get_name().contains("headless"):
		return
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "shards", meta_shards)
	cfg.set_value("meta", "runs", meta_runs)
	cfg.set_value("meta", "unlocked", meta_unlocked)
	cfg.set_value("meta", "shop", meta_shop)
	cfg.set_value("meta", "tutorial_done", tutorial_done)
	cfg.set_value("meta", "story_done", story_done)
	cfg.set_value("meta", "guide_shop_done", guide_shop_done)
	cfg.set_value("meta", "pig_levels", pig_levels)
	cfg.set_value("meta", "pig_xp", pig_xp)
	cfg.save(META_PATH)


func award_meta_progress() -> void:
	if DisplayServer.get_name().contains("headless"):
		return
	if meta_rewarded:
		return
	meta_rewarded = true
	meta_runs += 1
	meta_shards += maxi(1, int(broken / 3))
	var unlocks := [{"id":"steady_start", "at":3}, {"id":"deep_pockets", "at":8}, {"id":"combo_school", "at":15}]
	for unlock in unlocks:
		if meta_shards >= int(unlock.at) and not meta_unlocked.has(String(unlock.id)):
			meta_unlocked.append(String(unlock.id))
	save_meta()


func meta_starting_cash() -> int:
	return 10 if meta_unlocked.has("steady_start") else 0


## —— 技能树：使用当前持有的金币购买永久属性 ——
func legacy_level(id: String) -> int:
	return SkillTreeV2.level(meta_shop, id)


func legacy_next_cost(id: String) -> int:
	return SkillTreeV2.next_cost(meta_shop, id)


func legacy_buy(id: String) -> bool:
	var cost := legacy_next_cost(id)
	if cost < 0 or score < cost:
		return false # 满级或金币不足时不扣款
	score -= cost
	meta_shop[id] = legacy_level(id) + 1
	# 技能树允许游玩中访问：能即时生效的节点当场应用，开局型加成从下一局生效。
	if id == "grip":
		settings["stamina_max"] = float(settings.get("stamina_max", 100)) + 12.0
		stamina = minf(float(settings["stamina_max"]), stamina + 12.0)
	elif id == "abacus":
		earnings_multiplier += 0.06
	elif id == "flask":
		settings["stamina_regen_per_second"] = float(settings.get("stamina_regen_per_second", 0.0)) + 0.12
	elif id == "caffeine":
		_refresh_stamina_decay()
	elif id == "force":
		hammer_damage_bonus += 1
	elif id == "reach":
		hammer_reach_multiplier += 0.05
	save_meta()
	Sound.play("cash")
	return true


## 通关出口已取消：账单按天无限生成，还清只是暂时的，游戏只有破产一个终点。
## 保留空函数以兼容转盘/卡牌/考核等外部调用点，不再切换 phase。
func finish_campaign_if_clear() -> void:
	pass


func meta_unlock_summary() -> String:
	var parts: Array[String] = []
	if meta_unlocked.has("steady_start"):
		parts.append("开局 ¥10")
	if meta_unlocked.has("deep_pockets"):
		parts.append("体力上限 +10")
	if meta_unlocked.has("combo_school"):
		parts.append("连击卡 +1")
	return " · ".join(parts) if not parts.is_empty() else "购买技能树属性可获得永久加成"


## 主动还掉第 index 张：钱够才扣；还完回一点体力（"手头松快些，能多挥几锤"）
func pay_bill(index: int, receipt_rect: Rect2 = DETAIL_RECT) -> void:
	if (phase != "playing" and phase != "day_end") or index < 0 or index >= bills.size():
		return
	var b: Dictionary = bills[index]
	var synergies_before := active_bill_synergies()
	var due_amount := bill_pay_amount(index)
	if score < due_amount:
		popups.append({"position": Vector2(780, 300), "life": 0.9, "text": "还差 ¥" + str(due_amount - score)})
		Sound.play("deny")
		return
	paid_stamp_bill = b.duplicate(true)
	paid_stamp_rect = receipt_rect
	paid_stamp_elapsed = 0.0
	var extra: Array = bills_fx.extra_source_tags(b) # 这张卡带出来的利息单，跟着一起作废
	var source_tag := BillManagerScript.tag_of(b)
	for child in bills:
		if String(child.get("source", "")) == source_tag and not extra.has(source_tag):
			extra.append(source_tag) # 逾期滞纳金也归属本金账单
	score -= due_amount
	var legacy_refund := SkillTreeV2.rebate(due_amount, legacy_level("rebate"))
	score += legacy_refund
	bills.remove_at(index)
	paid_count += 1
	build.record_payment(self) # 卡片2.0：债务操盘手/收据收藏家的还款成长与返现
	for j in range(bills.size() - 1, -1, -1): # 倒着删，免得删完后面的下标全乱
		var left: Variant = bills[j]
		if left is Dictionary and extra.has(String(left.get("source", ""))):
			bills.remove_at(j)
	if String(b.get("effect_id", "")) == "interest":
		bills_fx.clear_interest_of(b)
	# 重建效果来源：这一张已经不在 bills 里了，它带的停电/计息就该跟着消失
	var cleared: int = bills_fx.sync(bills)
	var synergies_after := active_bill_synergies()
	sort_bills()
	clamp_bill_page() # 还掉一张可能让最后一页消失
	var bonus := float(bill_data.get("pay_stamina_bonus", 18))
	stamina = minf(float(settings.get("stamina_max", 100)), stamina + bonus)
	# 支付奖励只给电费：挥锤冷却短时减免。
	# ⚠️ 不能再用"恢复体力"当电费奖励 —— pay_bill() 本来就会返还 18 点体力，
	# 两个叠上去就是白给，正好踩中任务书 §3.1 警告的重复叠加失衡。
	var tail := " · 返现 ¥" + str(legacy_refund) if legacy_refund > 0 else ""
	if String(b.get("effect_id", "")) == "blackout":
		bonus_timer = bills_fx.number("blackout", "payment_bonus_duration", 8.0)
		tail += " · 已复电"
	if cleared > 0:
		tail += " · 免息 ¥" + str(cleared)
	for old_rule in synergies_before:
		var still_active := false
		for current_rule in synergies_after:
			if String(current_rule.get("id", "")) == String(old_rule.get("id", "")):
				still_active = true
				break
		if not still_active:
			tail += " · 解除「" + String(old_rule.get("name", "账单联动")) + "」"
	popups.append({"position": Vector2(780, 300), "life": 1.3, "text": "已还" + String(b.name) + " -¥" + str(due_amount) + tail})
	if pay_greed_per_pay > 0.0:
		# 守财奴：每还掉一张账单，往后每一锤都更值钱 —— 把"还债"从纯支出变成投资。
		earnings_multiplier += pay_greed_per_pay
		popups.append({"position": Vector2(780, 336), "life": 1.3,
			"text": "守财奴 · 收益 +" + str(int(round(pay_greed_per_pay * 100))) + "%"})
	quick_paid_text = "已付 · " + String(b.name) + tail
	quick_paid_timer = 1.6
	Sound.play("cash", 0.85) # 交出去的钱也是钱的一声，比赚到低一点
	Sound.play("stamp", 0.95, 0.92) # 纸面盖章：与音效同步显示「已付」印记
	# 原作节奏：每还清一张账单，立刻从三项本局强化中选一项。
	open_card()


## 考核卡通关：自动付掉最便宜的一张（已按金额升序，第一张就是最小的）
func clear_cheapest_bill() -> bool:
	if bills.is_empty():
		return false
	var paid := bills[0]
	var tag := BillManagerScript.tag_of(paid)
	bills.remove_at(0)
	for i in range(bills.size() - 1, -1, -1):
		if String(bills[i].get("source", "")) == tag:
			bills.remove_at(i)
	paid_count += 1
	build.record_payment(self) # 考核免单也算还款：与合并版行为一致
	bills_fx.sync(bills) # 万一免费清掉的是张电费/信用卡，效果也得跟着走
	sort_bills()
	return true


## 信用卡利息：考核失败时，每张还没还的信用卡各追加一笔利息。
## ⚠️ 只在 finish_challenge(false) 里调 —— 那是全局唯一的考核失败结算点，
## 所以"一次失败只计一次息"是天然成立的，不用再加去重标记。
## 利息单带 source（=那张信用卡的 id#户号），等你还掉那张卡时由 sync() 一并作废。
func add_interest_bills() -> void:
	var by_tag: Dictionary = {} # tag -> 这次该加多少
	for i in range(bills.size()):
		var raw: Variant = bills[i]
		if not (raw is Dictionary):
			continue
		var bill: Dictionary = raw
		var surcharge := 0
		if bills_fx.is_synergy_active("credit_broadband"):
			surcharge = int(bills_fx.synergy_rule("credit_broadband").get("interest_surcharge", 5))
		var amount: int = bills_fx.accrue_interest(bill, surcharge)
		if amount > 0:
			var tag := BillManagerScript.tag_of(bill)
			by_tag[tag] = int(by_tag.get(tag, 0)) + amount
	if by_tag.is_empty():
		return
	for tag in by_tag:
		var grow: int = int(by_tag[tag])
		var found := false
		for j in range(bills.size()): # 并入已存在的那张利息单，别每次新开一张刷屏
			var ex: Variant = bills[j]
			if ex is Dictionary and String(ex.get("source", "")) == String(tag):
				ex.amount = int(ex.amount) + grow
				found = true
				break
		if not found:
			bills.append({"name": "信用卡利息", "amount": grow,
			"no": str(1000 + randi() % 8999), "due": "待还", "source": String(tag)})
	sort_bills()
	bills_fx.sync(bills)


## 逾期：不但没还掉，还多出一张滞纳单
func add_overdue_bill() -> void:
	bills.append({"name": "考核逾期滞纳金", "amount": int(settings.bill_amount), "due": format_game_date(game_day + 3), "due_day": game_day + 3})
	sort_bills()


## 旧纸的"手气"：纯函数，同一张账单每帧长得一样，重开一局才会换一张纸。
func _paper_hash(seed_value: int, k: int) -> float:
	return fposmod(sin(float(seed_value) * 12.9898 + float(k) * 78.233) * 43758.5453, 1.0)


## 一条边上的抖动点：纸是刀切的、还被翻旧了，边线绝不能是数学上的直线。
func _paper_edge(a: Vector2, b: Vector2, normal: Vector2, seed_value: int, k0: int) -> PackedVector2Array:
	var steps := maxi(2, int(a.distance_to(b) / 26.0))
	var pts := PackedVector2Array()
	for s in range(steps):
		var t := float(s) / float(steps)
		var wobble := (_paper_hash(seed_value, k0 + s) - 0.5) * 2.2
		pts.append(a.lerp(b, t) + normal * wobble)
	return pts


## 手裁纸的轮廓：四角切个小斜角、每边微微抖 —— 完美圆角矩形正是"假纸"的第一眼破绽。
func _paper_outline(rect: Rect2, seed_value: int) -> PackedVector2Array:
	var p := rect.position
	var e := rect.end
	var c := 3.0 # 角上的小斜角
	var outline := PackedVector2Array()
	outline.append_array(_paper_edge(Vector2(p.x + c, p.y), Vector2(e.x - c, p.y), Vector2(0, 1), seed_value, 0))
	outline.append(Vector2(e.x, p.y + c))
	outline.append_array(_paper_edge(Vector2(e.x, p.y + c), Vector2(e.x, e.y - c), Vector2(-1, 0), seed_value, 40))
	outline.append(Vector2(e.x - c, e.y))
	outline.append_array(_paper_edge(Vector2(e.x - c, e.y), Vector2(p.x + c, e.y), Vector2(0, -1), seed_value, 80))
	outline.append(Vector2(p.x, e.y - c))
	outline.append_array(_paper_edge(Vector2(p.x, e.y - c), Vector2(p.x, p.y + c), Vector2(1, 0), seed_value, 120))
	outline.append(Vector2(p.x + c, p.y))
	return outline


## 一张旧报纸：撕边、缺角、毛茬、油渍、折痕、边缘氧化全部烘在贴图里
## （tools/gen_newsprint.py 按四种显示尺寸各生成几张变体），代码只负责
## 按账单号挑一张 + 把字排在安全区。贴图缺失时回退到手裁轮廓的纯色纸。
## tint 现在是调制色：正常 Color.WHITE，账单还不起时压灰。
func paper_sheet(rect: Rect2, tint: Color, seed_value: int, _aged := 1.0, _stains := true,
		shadow := Vector2(3, 4)) -> void:
	var key := "%dx%d" % [roundi(rect.size.x), roundi(rect.size.y)]
	var variants: Variant = paper_atlas.get(key)
	if variants == null or (variants as Array).is_empty():
		_paper_sheet_fallback(rect, tint, seed_value)
		return
	var list: Array = variants
	var tex: Texture2D = list[int(_paper_hash(seed_value, 7) * float(list.size())) % list.size()]
	if shadow != Vector2.ZERO: # 影子 = 同一张纸染黑：撕边形状完全一致
		draw_texture_rect(tex, Rect2(rect.position + shadow, rect.size), false, Color(0.02, 0.04, 0.04, 0.34))
	draw_texture_rect(tex, rect, false, tint)


## 贴图缺失时的兜底：手裁轮廓 + 暗角发黄，至少不像一张 UI 卡片
func _paper_sheet_fallback(rect: Rect2, tint: Color, seed_value: int) -> void:
	var outline := _paper_outline(rect, seed_value)
	draw_colored_polygon(outline, tint)
	if vignette_tex != null:
		draw_texture_rect(vignette_tex, rect, false, Color(0.40, 0.25, 0.09, 0.44))


## 一张纸质账单（够比例排版，所以桌上一沓、账本里一张、放大的一张都能复用）
func draw_bill_paper(r: Rect2, b: Dictionary, can_pay: bool, tilt: float, lift: float) -> void:
	draw_set_transform(r.get_center() + Vector2(0, -lift), tilt, Vector2.ONE)
	var half := r.size / 2.0
	var rect := Rect2(-half, r.size)
	# 参考催缴通知单：暖桃色纸张、红色栏目名、金额与到期日居中突出。
	var paper_col := Color("#f2c49e") if can_pay else Color("#d8c1a9")
	draw_rect(rect, paper_col)
	draw_rect(rect, Color("#9b654a", 0.72), false, 1.2)
	var compact := r.size.y < 300.0
	var ink := Color("#30231d") if can_pay else Color("#65574f")
	var red_ink := Color("#a43d38") if can_pay else Color("#8b5b53")
	var top := -half.y
	var title := String(b.get("name", "账单到期"))
	text_center(title, 0, top + (39 if compact else 65), 15 if compact else 27, ink)
	var late_fee := int(b.get("late_fee", 0))
	var is_late_fee := String(b.get("fee_kind", "")) == "calendar_late"
	var overdue_days := bill_overdue_days(b)
	if b.has("overdue_days"):
		overdue_days = maxi(overdue_days, int(b.get("overdue_days", 0)))
	var notice := ("逾期按天翻倍" if compact else "逾期按天翻倍（1 天 2 倍 · 2 天 3 倍）")
	if is_late_fee:
		var origin := String(b.get("origin", ""))
		var fee_days := maxi(1, int(b.get("fee_days", 1)))
		if compact or origin == "":
			notice = "随原账单结清"
		else:
			notice = "逾期" + str(fee_days) + "天 · 随「" + origin + "」一起结清"
	elif late_fee > 0:
		notice = ("含滞纳金 ¥" + str(late_fee)) if compact else ("已逾期 " + str(overdue_days) + " 天 · 应付 " + str(overdue_days + 1) + " 倍（含滞纳金 ¥" + str(late_fee) + "）")
	elif bool(b.get("overdue", false)):
		notice = ("已逾期 " + str(overdue_days) + " 天") if compact else ("已逾期 " + str(overdue_days) + " 天 · 应付 " + str(overdue_days + 1) + " 倍")
	text_center(notice, 0, top + (62 if compact else 103), 9 if compact else 13, Color("#735648"))
	var divider_y := top + (85 if compact else 145)
	draw_line(Vector2(-half.x + 10, divider_y), Vector2(half.x - 10, divider_y), Color("#9f7255", 0.48), 1.0)
	text_center("应付金额", 0, top + (101 if compact else 174), 10 if compact else 16, red_ink)
	var amount_text := "$" + str(int(b.amount))
	text_center(amount_text, 0, top + (132 if compact else 228), 25 if compact else 52, ink)
	var due_line := top + (148 if compact else 256)
	draw_line(Vector2(-half.x + 10, due_line), Vector2(half.x - 10, due_line), Color("#9f7255", 0.42), 1.0)
	text_center("到期日", 0, top + (165 if compact else 286), 10 if compact else 16, red_ink)
	var days_left := maxi(0, int(b.get("due_day", game_day)) - game_day)
	var due_text := "已逾期" if bool(b.get("overdue", false)) else (str(days_left) + "天")
	if is_late_fee:
		due_text = "附加费"
	text_center(due_text, 0, top + (190 if compact else 332), 19 if compact else 34, ink)
	draw_set_transform(Vector2.ZERO)


## 右侧「待还账单」面板已从画面移除；外部脚本仍会查询这个状态，保留恒 false 的空实现。
func quick_bill_hover() -> bool:
	return false

## 账本：竖版通知单按 5 列 × 2 行铺开，翻页靠 ←/→
const LEDGER_COLS := 5
const LEDGER_ROWS := 2
const LEDGER_PER_PAGE := 10


func ledger_page_count() -> int:
	return maxi(1, ceili(float(bills.size()) / float(LEDGER_PER_PAGE)))


func bill_notice_index() -> int:
	if bill_notice_tag.is_empty():
		return -1
	for i in range(bills.size()):
		if String(BillManagerScript.tag_of(bills[i])) == bill_notice_tag:
			return i
	return -1


func resolve_bill_notice(pay_now: bool) -> void:
	if not bill_notice_open:
		return
	var index := bill_notice_index()
	if pay_now and index >= 0:
		var amount := bill_pay_amount(index)
		if score < amount:
			popups.append({"position": Vector2(640, 566), "life": 1.4,
				"text": "余额不足，还差 ¥" + str(amount - score)})
			Sound.play("deny") # 点支付但钱不够：给一声低沉否定音，别让点击没反馈
			queue_redraw()
			return
		bill_notice_open = false
		bill_notice_tag = ""
		pay_bill(index)
	else:
		bill_notice_open = false
		bill_notice_tag = ""
		if index >= 0 and game_day < int(bills[index].get("due_day", game_day)):
			popups.append({"position": Vector2(640, 566), "life": 1.4,
				"text": "已收到 · 截止 " + String(bills[index].get("due", "—"))})
			Sound.play("click")
		elif index >= 0:
			mark_bill_overdue(bills[index])
			bills_fx.sync(bills)
			sort_bills()
	queue_redraw()


## —— 收工画面「还账单」：按余额自动分流，只逐张弹付得起的，保留压迫感、消掉无效点击 ——
func _reset_bill_review() -> void:
	bill_review_active = false
	bill_review_queue.clear()
	bill_review_bill = {}
	bill_review_total = 0
	bill_review_shown = 0
	bill_review_done.clear()
	bill_review_skipped.clear()
	bill_review_esc_hold = -1.0


## 统计会在下一次休息后马上到期/已经逾期的账单张数（用来在按钮和提示行上闪红警示）。
func day_end_urgent_bill_count() -> int:
	var n := 0
	for b in bills:
		if bool(b.get("overdue", false)) or int(b.get("due_day", 9999)) <= game_day + 1:
			n += 1
	return n


## 当前正在核对的账单在 bills 里的下标；不在列表里（已付出/被合并删除）返回 -1
func bill_review_index() -> int:
	if not bill_review_active or bill_review_bill.is_empty():
		return -1
	return bill_review_index_of(bill_review_bill)

func bill_review_index_of(b: Dictionary) -> int:
	for i in range(bills.size()):
		if is_same(bills[i], b):
			return i
	return -1


func _bill_review_order_less(a: Dictionary, b: Dictionary) -> bool:
	var oa := 1 if bool(a.get("overdue", false)) else 0
	var ob := 1 if bool(b.get("overdue", false)) else 0
	if oa != ob:
		return oa > ob
	var da := int(a.get("due_day", 9999))
	var db := int(b.get("due_day", 9999))
	if da != db:
		return da < db
	return int(a.get("amount", 0)) < int(b.get("amount", 0))


## 按 bills 中的下标集合 sim 计算第 idx 张的应付额（含同来源滞纳金），只模拟不改真列表
func _bill_pay_amount_in(sim: Array[int], idx: int) -> int:
	if idx < 0 or idx >= bills.size():
		return 0
	var bill: Dictionary = bills[idx]
	var amount := int(bill.get("amount", 0))
	if String(bill.get("fee_kind", "")) == "calendar_late":
		return amount
	var tag := BillManagerScript.tag_of(bill)
	for s in sim:
		if s == idx:
			continue
		var child: Dictionary = bills[s]
		if String(child.get("source", "")) == tag and String(child.get("fee_kind", "")) == "calendar_late":
			amount += int(child.get("amount", 0))
	return amount


## 模拟 pay_bill 的连带清理：本金和它的滞纳金/利息单一起退出待算集合
func _bill_review_sim_remove(sim: Array[int], b: Dictionary) -> void:
	var tag := BillManagerScript.tag_of(b)
	var extra: Array = bills_fx.extra_source_tags(b)
	if not extra.has(tag):
		extra.append(tag)
	for j in range(sim.size() - 1, -1, -1):
		var left: Dictionary = bills[sim[j]]
		if is_same(left, b) or extra.has(String(left.get("source", ""))):
			sim.remove_at(j)


func _bill_review_contains(list: Array[Dictionary], b: Dictionary) -> bool:
	for item in list:
		if is_same(item, b):
			return true
	return false


func _bill_review_mark_done(b: Dictionary) -> void:
	if not b.is_empty() and not _bill_review_contains(bill_review_done, b):
		bill_review_done.append(b)


## 每次弹出下一张前按当前余额重算：付不起的自动落回「余额不足」汇总，不再逐张弹
func _bill_review_recompute() -> void:
	if not bill_review_active or phase != "day_end":
		return
	var ordered: Array[Dictionary] = []
	for b in bills:
		ordered.append(b)
	ordered.sort_custom(_bill_review_order_less)
	var sim: Array[int] = []
	for b in ordered:
		for i in range(bills.size()):
			if is_same(bills[i], b):
				sim.append(i)
				break
	var tmp := score
	var affordable: Array[Dictionary] = []
	var skipped: Array[Dictionary] = []
	for b in ordered:
		if _bill_review_contains(bill_review_done, b) or (not bill_review_bill.is_empty() and is_same(bill_review_bill, b)):
			_bill_review_sim_remove(sim, b)
			continue
		var idx := -1
		for s in sim:
			if is_same(bills[s], b):
				idx = s
				break
		if idx < 0:
			continue
		var amount := _bill_pay_amount_in(sim, idx)
		if tmp >= amount:
			affordable.append(b)
			tmp -= amount
			tmp += SkillTreeV2.rebate(amount, legacy_level("rebate"))
			_bill_review_sim_remove(sim, b)
		else:
			skipped.append(b)
	bill_review_queue = affordable
	bill_review_skipped = skipped
	bill_review_total = bill_review_done.size() + bill_review_queue.size() + (1 if not bill_review_bill.is_empty() else 0)


func _bill_review_affordable_count() -> int:
	return bill_review_queue.size() + (1 if not bill_review_bill.is_empty() else 0)


func _bill_review_overdue_skipped_count() -> int:
	var n := 0
	for b in bill_review_skipped:
		if bool(b.get("overdue", false)):
			n += 1
	return n


## 点「还账单」：按「逾期优先 → 到期日近的优先 → 金额小的优先」排好，只弹当前余额付得起的
func start_bill_review() -> void:
	if bill_review_active:
		return
	if bills.is_empty():
		popups.append({"position": Vector2(640, 300), "life": 1.4, "text": "当前没有待还账单，可以放心休息"})
		Sound.play("click")
		queue_redraw()
		return
	_reset_bill_review()
	bill_review_active = true
	Sound.play("page", 1.05, 0.8)
	_advance_bill_review()


## 取队列里的下一张付得起的账单；一张都付不起时停在汇总卡，全部过完自动回到「今天收工了」
func _advance_bill_review() -> void:
	if not bill_review_active or phase != "day_end":
		return
	_bill_review_recompute()
	bill_review_bill = {}
	while not bill_review_queue.is_empty():
		var b: Variant = bill_review_queue.pop_front()
		if b is Dictionary:
			var idx := bill_review_index_of(b)
			if idx >= 0 and score >= bill_pay_amount(idx):
				bill_review_bill = b
				bill_review_shown += 1
				queue_redraw()
				return
	_bill_review_recompute()
	if bill_review_shown == 0 and not bill_review_skipped.is_empty():
		queue_redraw() # 一张都付不起：留在汇总卡上明确告知，别让点击「还账单」像没反应
		return
	_reset_bill_review()
	queue_redraw()


func resolve_bill_review(pay_now: bool, defer_all := false) -> void:
	if not bill_review_active:
		return
	bill_review_esc_hold = -1.0
	if defer_all or bill_review_bill.is_empty():
		var left := bills.size()
		Sound.play("page", 1.15, 0.65)
		_reset_bill_review()
		if defer_all:
			popups.append({"position": Vector2(640, 300), "life": 1.6,
				"text": "已全部暂缓 " + str(left) + " 张账单"})
		queue_redraw()
		return
	var index := bill_review_index()
	if index < 0:
		_advance_bill_review()
		return
	if pay_now:
		var amount := bill_pay_amount(index)
		if score < amount:
			popups.append({"position": Vector2(640, 566), "life": 1.4,
				"text": "余额不足，还差 ¥" + str(amount - score)})
			Sound.play("deny")
			queue_redraw()
			return
		_bill_review_mark_done(bill_review_bill)
		pay_bill(index) # 结清后弹奖励卡；选完卡会自动回到收工画面继续警示下一张
		if bill_review_active and phase == "day_end":
			_advance_bill_review()
		return
	# 暂缓支付：这张本轮不再弹，翻到下一张
	_bill_review_mark_done(bill_review_bill)
	Sound.play("page", 1.12, 0.7)
	_advance_bill_review()


func ledger_cell_rect(i: int) -> Rect2:
	var col := i % LEDGER_COLS
	var row := i / LEDGER_COLS
	return Rect2(LEDGER_RECT.position.x + 24 + col * 210, LEDGER_RECT.position.y + 78 + row * 230, 188, 218)


## 点在第几张纸上（-1 = 点在空白处）
func ledger_index_at(point: Vector2) -> int:
	for i in range(LEDGER_PER_PAGE):
		var idx := bill_page * LEDGER_PER_PAGE + i
		if idx >= bills.size():
			return -1
		if ledger_cell_rect(i).has_point(point):
			return idx
	return -1


func clamp_bill_page() -> void:
	bill_page = clampi(bill_page, 0, ledger_page_count() - 1)


func draw_ledger() -> void:
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.055, 0.033, 0.02, 0.76))
	panel(Rect2(LEDGER_RECT.position + Vector2(6, 8), LEDGER_RECT.size), Color(0.02, 0.05, 0.05, 0.55), 20) # 桌子上的投影
	panel(LEDGER_RECT, Color("#2b1c11"), 18)
	panel(Rect2(LEDGER_RECT.position + Vector2(0, 0), Vector2(LEDGER_RECT.size.x, 62)), Color("#1f130c"), 18) # 账本封面条
	text_at("摊开的账单", LEDGER_RECT.position + Vector2(28, 40), 24, Color("#efbc72"))
	text_at(str(bills.size()) + " 张待还 · 每天送来新账单 · 合计 ¥" + str(bills_total()), LEDGER_RECT.position + Vector2(200, 40), 18, Color("#e7a6a4"))
	text_at(format_game_date(game_day), LEDGER_RECT.position + Vector2(LEDGER_RECT.size.x - 440, 40), 18, Color("#efbc72"))
	text_at("第 " + str(bill_page + 1) + " / " + str(ledger_page_count()) + " 页", LEDGER_RECT.position + Vector2(LEDGER_RECT.size.x - 190, 40), 18, Color("#c9b08a"))
	for i in range(LEDGER_PER_PAGE):
		var idx := bill_page * LEDGER_PER_PAGE + i
		if idx >= bills.size():
			break
		var b: Dictionary = bills[idx]
		var can_pay: bool = (phase == "playing" or phase == "day_end") and score >= bill_pay_amount(idx)
		draw_bill_paper(ledger_cell_rect(i), b, can_pay, sin(float(idx) * 2.3) * 0.035, 3.0 if can_pay else 0.0)
	var active_rules := active_bill_synergies()
	if active_rules.is_empty():
		text_center("当前没有账单联动 · 每累计收入 ¥" + str(int(bill_data.get("income_per_game_day", 100))) + " 前进一天", 640, LEDGER_RECT.end.y - 26, 15, Color("#7f8b87"))
	else:
		var combo_text := PackedStringArray()
		for rule in active_rules:
			combo_text.append(String(rule.get("name", "账单联动")))
		text_center("激活联动：" + "、".join(combo_text), 640, LEDGER_RECT.end.y - 26, 15, Color("#ffb86b"))
	text_center("点账单查看/还款 · 每 ¥" + str(int(bill_data.get("income_per_game_day", 100))) + " 收入前进一天 · ←/→ 翻页 · B 收起", 640, LEDGER_RECT.end.y - 8, 14, Color("#c9b08a"))


## 单张账单放大版：一张完整的催缴通知单（这才是「点开」看到的）
func draw_bill_detail(index: int) -> void:
	if index < 0 or index >= bills.size():
		return
	var bill := bills[index].duplicate()
	var base_amount := int(bill.get("amount", 0))
	var amount := bill_pay_amount(index)
	bill["amount"] = amount
	if amount > base_amount:
		# 放大卡上把滞纳金拆出来，玩家才知道多付的 ¥xx 是什么
		bill["late_fee"] = amount - base_amount
		bill["late_fee_base"] = base_amount
	if bool(bill.get("overdue", false)):
		bill["overdue_days"] = bill_overdue_days(bill)
	var can_pay := (phase == "playing" or phase == "day_end") and score >= amount
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.035, 0.025, 0.018, 0.74))
	draw_bill_paper(DETAIL_RECT, bill, true, 0.0, 0.0)
	var reviewing := bill_review_active and phase == "day_end" and index == bill_review_index()
	if reviewing:
		button(REVIEW_PAY, "现在支付", can_pay, Color("#d5a45f"))
		button(REVIEW_DEFER, "暂缓支付", true, Color("#956444"))
		button(REVIEW_DEFER_ALL, "全部暂缓", true, Color("#7d5b4a"))
	else:
		button(DETAIL_PAY, "现在支付", can_pay, Color("#d5a45f"))
		button(DETAIL_CLOSE, "暂缓支付", true, Color("#956444"))
	if score < amount:
		text_center("余额不足，还差 ¥" + str(amount - score), 640, DETAIL_RECT.end.y - 26, 16, Color("#8b3930"))
	if reviewing:
		_draw_bill_review_header(bill)
		text_center("Enter / 现在支付　·　Esc / 暂缓支付　·　Tab 或长按 Esc / 全部暂缓", 640, 716, 15, Color("#c9b08a"))


## 还账单顶部：一行余额对照 + 余额不足汇总 + 逾期付不起醒目警示（盖住顶栏，避免叠字）
func _draw_bill_review_header(bill: Dictionary = {}, summary := false) -> void:
	draw_rect(Rect2(0, 0, 1280, 104), Color(0.035, 0.025, 0.018, 0.97))
	draw_line(Vector2(0, 104), Vector2(1280, 104), Color("#634a31"), 1.0)
	var head := "余额 ¥" + str(score) + " · 本轮可还 " + str(_bill_review_affordable_count()) + " / " + str(bills.size()) + " 张"
	if not summary:
		var pos := maxi(1, mini(bill_review_shown, maxi(1, bill_review_total)))
		head += " · 还账单第 " + str(pos) + " / " + str(maxi(1, bill_review_total)) + " 张"
	text_center(head, 640, 28, 19, Color("#efbc72"))
	var skipped := bill_review_skipped.size()
	var overdue_skipped := _bill_review_overdue_skipped_count()
	var pulse := 0.72 + 0.28 * (0.5 + 0.5 * sin(day_end_elapsed * 6.0))
	if skipped > 0:
		text_center("另有 " + str(skipped) + " 张余额不足，已暂缓", 640, 56, 16, Color("#d99484"))
	if overdue_skipped > 0:
		text_center("已逾期 " + str(overdue_skipped) + " 张 · 逾期 1 天还 2 倍，2 天还 3 倍", 640, 82, 17,
			Color(0.96, 0.40, 0.30, pulse))
	elif not summary and not bill.is_empty():
		var urgent := bool(bill.get("overdue", false)) or int(bill.get("due_day", 9999)) <= game_day + 1
		if urgent:
			var over_days := bill_overdue_days(bill)
			var urgent_text := ("当前这张已逾期 " + str(over_days) + " 天，要还 " + str(over_days + 1) + " 倍（含滞纳金）") if bool(bill.get("overdue", false)) \
				else "当前这张快到期了，一旦逾期就要还 2 倍（每多拖 1 天再涨 1 倍）"
			text_center(urgent_text, 640, 82, 15, Color(0.96, 0.42, 0.32, pulse))


## 一张都付不起时的汇总卡：不逐张催，直接讲清余额不足与逾期风险，一键收尾
func draw_bill_review_summary() -> void:
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.035, 0.025, 0.018, 0.74))
	_draw_bill_review_header({}, true)
	panel(Rect2(370, 240, 540, 280), Color("#2b1c11"), 18, 2, Color("#8a5a3c"))
	text_center("余额不足", 640, 296, 30, Color("#ff9d80"))
	text_center("另有 " + str(bill_review_skipped.size()) + " 张账单暂时还不起，已全部暂缓",
		640, 350, 19, Color("#efbc72"))
	var overdue_skipped := _bill_review_overdue_skipped_count()
	if overdue_skipped > 0:
		var pulse := 0.72 + 0.28 * (0.5 + 0.5 * sin(day_end_elapsed * 6.0))
		text_center("已逾期 " + str(overdue_skipped) + " 张 · 逾期 1 天还 2 倍，2 天还 3 倍",
			640, 392, 18, Color(0.96, 0.40, 0.30, pulse))
	text_center("继续敲猪攒钱，或去账本看看哪张先到期", 640, 436, 16, Color("#c9b08a"))
	button(Rect2(510, 462, 260, 44), "知道了（Tab / Esc）", true, Color("#956444"))


func random_pig_velocity(type := {}) -> Vector2:
	var angle := randf_range(0.0, TAU)
	var sp := float(settings.get("pig_speed", 90)) * float(type.get("speed", 1.0)) * wheel_speed_mul() # 每种猪自带速度倍率；转盘变慢/变快在这里生效
	return Vector2(cos(angle), sin(angle)) * sp * randf_range(0.7, 1.3)


## 自绘的锤子只在「鼠标就是你的身体」时才顶替系统光标：敲猪和躲催债这两段。
## 序幕 / 卡片 / 账本 / 结算必须把系统箭头还回来 —— 那些界面不画锤子，
## 再把箭头藏了就等于一个指针都没有，玩家连「继续」都点不到。
## 配置 hammer_cursor: false 可以彻底用回系统箭头（有人就是更习惯真的指针）。
## 把「该不该藏箭头、让锤子当光标」的判定单独抽出来，参数是鼠标位置，方便无窗口环境验证。
## 凡是鼠标能点到的 UI（顶栏技能树/商店/存钱罐/GAME FOR MONEY/重新开始、帮助、图鉴、底部按钮），
## 悬停时都要还回系统箭头 —— 否则锤子压在按钮上，玩家点的时候不知道自己指哪。
func cursor_hide_at(mp: Vector2) -> bool:
	var hide: bool = bool(settings.get("hammer_cursor", true))
	hide = hide and phase == "playing" # 躲债关改成鼠标跟手：系统箭头得留着（人跟着箭头跑，锤子别挡路）
	hide = hide and not intro_open and not story_active and not bill_open and (not bill_notice_open or _gamble_stage_active()) and bill_detail < 0 and not quick_bill_hover() and not help_open and not pigdex_open and not (build != null and build.panel_open)
	hide = hide and not (wheel != null and wheel.is_open()) # 转盘弹窗里得看得见箭头
	hide = hide and not (day_events != null and day_events.is_open()) # 小游戏弹窗同理：全靠点击，藏箭头就没法玩了
	hide = hide and not (shop != null and shop.is_open()) # 道具商店/背包也一样：拖拽全靠箭头
	hide = hide and not shop_open # 技能树也能在游玩中打开，别藏箭头（否则面板盖住锤子就没指针了）
	# 顶栏商店（ShopLayer/ShopPanel）同样是独立 CanvasLayer 盖在锤子上：开着时必须还回系统箭头，
	# 否则鼠标在商店里彻底消失；关掉后这里会在下一帧把箭头收回、锤子重新当光标。
	var top_shop := get_node_or_null("ShopLayer")
	hide = hide and not (top_shop != null and top_shop.has_method("is_panel_open") and bool(top_shop.call("is_panel_open")))
	var top_bag := get_node_or_null("BagLayer")
	hide = hide and not (top_bag != null and top_bag.has_method("is_panel_open") and bool(top_bag.call("is_panel_open")))
	hide = hide and not (item_system != null and item_system.is_modal()) # 延期印章选账单：要看得见箭头
	hide = hide and gamble_state != "bet" # 下注面板要普通箭头拖滑条：锤子画在面板下方会被盖住
	hide = hide and not ui_hover_at(mp) # 鼠标悬停在顶栏/帮助/图鉴等按钮上：切回箭头，别让锤子盖住要点的地方
	return hide


## 自定义光标：把系统箭头/悬停手型注册成锤子主题光标；headless 或素材缺失时静默跳过
func _setup_custom_cursor() -> void:
	if DisplayServer.get_name().contains("headless"):
		return
	var normal := _load_png_texture(CURSOR_NORMAL_ART)
	if normal == null:
		return
	Input.set_custom_mouse_cursor(normal, Input.CURSOR_ARROW, CURSOR_HOTSPOT)
	var hover_tex := _load_png_texture(CURSOR_HOVER_ART)
	if hover_tex != null:
		Input.set_custom_mouse_cursor(hover_tex, Input.CURSOR_POINTING_HAND, CURSOR_HOTSPOT) # 悬停按钮 → 金色高亮锤
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_cursor_default_shape = Input.CURSOR_ARROW


func _exit_tree() -> void:
	# 退出时把自定义光标交还系统：否则光标纹理被 OS 光标缓存抓着，关游戏时控制台会报纹理泄漏
	if not DisplayServer.get_name().contains("headless"):
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
		Input.set_custom_mouse_cursor(null, Input.CURSOR_POINTING_HAND)


## 面板里的按钮（含运行时动态创建的购买卡片/继续按钮）悬停时切手型，让悬停高亮光标生效
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func sync_cursor() -> void:
	var mp := get_global_mouse_position()
	var hide := cursor_hide_at(mp)
	# 悬停在自绘的顶栏/帮助等可点区域时，把默认形态切到手型 → 使用金色高亮箭头光标
	var want_shape := Input.CURSOR_POINTING_HAND if (not hide and ui_hover_at(mp)) else Input.CURSOR_ARROW
	if want_shape != _cursor_default_shape:
		_cursor_default_shape = want_shape
		Input.set_default_cursor_shape(want_shape)
	if hide == cursor_hidden:
		return
	cursor_hidden = hide
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN if hide else Input.MOUSE_MODE_VISIBLE)


## 抽一种猪：按 weight 加权。带 min_score 的种类（催债猪）在玩家兜里还没钱时不出现 —— 开局第一锤就倒贴太伤
func pick_pig_type() -> Dictionary:
	var types: Array = settings.get("pig_types", [])
	if types.is_empty():
		return {} # 配置没写就用老默认值：pig_hp / points_per_pig
	var pool: Array[Dictionary] = []
	var weights: Array[float] = []
	var total := 0.0
	for t in types:
		if not unlocked_pig_ids.has(String(t.get("id", "piggy"))):
			continue
		var w := float(t.get("weight", 1))
		if w <= 0.0 or score < int(t.get("min_score", 0)):
			continue
		if int(t.get("value", 0)) > int(Dictionary(types[0]).get("value", 0)):
			w *= 1.0 + 0.10 * legacy_level("rarity")
		pool.append(t)
		weights.append(w)
		total += w
	var roll := randf() * total
	for i in range(pool.size()):
		roll -= weights[i]
		if roll <= 0.0:
			return pool[i]
	return Dictionary(types[0]) if pool.is_empty() else pool.back()


func pig_max_hp(t: Dictionary) -> int:
	return int(t.get("hp", settings.get("pig_hp", 2)))

## 这一只的基准值（图鉴/提示用；催债猪是负数 —— 碎了要倒贴）
func pig_value(t: Dictionary) -> int:
	return int(t.get("value", settings.get("points_per_pig", 10)))


## 砸碎这一只实际掉多少金币：按猪种的概率档位抽取，再在区间内随机取值。
## 便宜的猪高档概率低，越贵的猪开出大额的概率越高（见 balance.json 的 pig_coin_drops）。
## 没有配置（老存档/催债猪）时回退到固定 value。
func roll_pig_gain(t: Dictionary) -> int:
	var drops: Array = pig_coin_drops(t)
	if drops.is_empty():
		return pig_value(t)
	var total := 0.0
	for d in drops:
		total += maxf(0.0, float(d.get("chance", 0.0)))
	if total <= 0.0:
		return pig_value(t)
	var roll := randf() * total
	for d in drops:
		roll -= maxf(0.0, float(d.get("chance", 0.0)))
		if roll <= 0.0:
			var lo := int(d.get("min", 0))
			var hi := int(d.get("max", lo))
			return randi_range(lo, maxi(lo, hi))
	return pig_value(t)


## 取某个猪种的金币掉落档位（找不到就空数组）
func pig_coin_drops(t: Dictionary) -> Array:
	# 没写 id 的默认猪（测试里清空 pig_types 的情形）走固定 value，保持老基线
	if not t.has("id"):
		return []
	var all: Dictionary = settings.get("pig_coin_drops", {})
	var key := String(t.get("id", ""))
	if all.has(key):
		return all[key]
	return []


## 这一只掉落的币枚数：按抽中的金额落在哪个档位，用该档配置的 coins（金额越大撒越多）
func pig_coin_count(t: Dictionary, gain: int) -> int:
	for d in pig_coin_drops(t):
		var lo := int(d.get("min", 0))
		var hi := int(d.get("max", lo))
		if gain >= lo and gain <= hi:
			return maxi(1, int(d.get("coins", 3)))
	return 3

func pig_scale(t: Dictionary) -> float:
	return float(t.get("scale", 1.0))


# —— 猪种等级：经验 = 砸碎这种猪的只数；等级 → 掉落倍率 ——

func pig_level_cfg() -> Dictionary:
	var cfg: Variant = settings.get("pig_level", {})
	return cfg if cfg is Dictionary else {}


func pig_level_max() -> int:
	return maxi(1, int(pig_level_cfg().get("max", 10)))


func pig_level(id: String) -> int:
	return clampi(int(pig_levels.get(id, 1)), 1, pig_level_max())


## 从 level 升到 level+1 需要砸碎几只
func pig_xp_need(level: int) -> int:
	var cfg := pig_level_cfg()
	return maxi(1, int(cfg.get("xp_base", 8)) + int(cfg.get("xp_step", 6)) * maxi(0, level - 1))


## 当前等级内的进度 0~1（满级恒为 1）
func pig_xp_ratio(id: String) -> float:
	var level := pig_level(id)
	if level >= pig_level_max():
		return 1.0
	return clampf(float(int(pig_xp.get(id, 0))) / float(pig_xp_need(level)), 0.0, 1.0)


## 等级带来的掉落倍率：每级 +bonus_per_level
func pig_level_mul(id: String) -> float:
	var bonus := float(pig_level_cfg().get("bonus_per_level", 0.12))
	return 1.0 + bonus * float(pig_level(id) - 1)


func pig_label(id: String) -> String:
	for t in settings.get("pig_types", []):
		if String(t.get("id", "")) == id:
			return String(t.get("label", id))
	return id


## 砸碎一只猪给这个猪种涨经验；升了级返回 true（调用方负责弹提示）
func add_pig_xp(id: String, amount: int = 1) -> bool:
	if amount <= 0 or id == "":
		return false
	var level := pig_level(id)
	if level >= pig_level_max():
		return false
	var xp := int(pig_xp.get(id, 0)) + amount
	var leveled := false
	while level < pig_level_max() and xp >= pig_xp_need(level):
		xp -= pig_xp_need(level)
		level += 1
		leveled = true
	pig_levels[id] = level
	pig_xp[id] = 0 if level >= pig_level_max() else xp
	if leveled:
		save_meta()
	return leveled


## 升级提示：砸猪时飘在猪头顶上方的一行绿字
func pig_level_up_popup(id: String, at: Vector2) -> void:
	var bonus_pct := roundi((pig_level_mul(id) - 1.0) * 100.0)
	popups.append({"position": at + Vector2(0, -96), "life": 1.7,
		"text": pig_label(id) + " 升到 Lv." + str(pig_level(id)) + " · 掉落 +" + str(bonus_pct) + "%",
		"color": Color("#8fe08a"), "size": 24})
	Sound.play("crit", 1.25, 0.8)


## 挥锤冷却倍率：还掉电费之后的一小段时间里锤得更快（支付奖励）。
## 只减冷却，不再补体力 —— pay_bill() 本来就返还 18 点体力，再补就是白给。
func swing_cooldown_mul() -> float:
	if bonus_timer <= 0.0:
		return 1.0
	return bills_fx.number("blackout", "cooldown_multiplier", 0.9)


## 手持锤子的挥锤间隔倍率：玩具锤更快（0.72）、黄金锤更慢（1.45）。
## 数值来自 shop.json 的 hammers[*].cooldown_mul，背包装备后通过 shop.current_hammer_id 生效。
func hammer_cooldown_mul() -> float:
	if shop == null:
		return 1.0
	return shop.hammer_cooldown_mul()


## 房东上门催收：房租欠着时，收入每跨一道门槛房东就来堵一次门。
## 现在只给一次警告（弹字+震动），不再排躲债小游戏；到期逾期仍由日历结算。
func _on_collection_triggered(msg: String) -> void:
	collection_flash = 1.2
	# 房东敲门是一次强烈的短促冲击；复用桌面震动层，让猪和飞散粒子一起震。
	var dark_knock: bool = bills_fx.is_synergy_active("dark_knock")
	shake = maxf(shake, 0.68 if dark_knock else 0.48)
	if dark_knock:
		msg = "停电时房东砸门！"
	popups.append({"position": Vector2(640, 296), "life": 1.6, "text": msg})
	Sound.play("stamp", 0.72, 1.25)


## 催收警告：屏幕四周闪一圈红，1.2 秒衰减。不做全屏红闪 —— 那会盖住猪和按钮。
func draw_collection_flash() -> void:
	if collection_flash <= 0.0:
		return
	var k := clampf(collection_flash / 1.2, 0.0, 1.0)
	var c := Color(0.86, 0.26, 0.2, 0.5 * k)
	var w := 14.0
	draw_rect(Rect2(0.0, 0.0, 1280.0, w), c)
	draw_rect(Rect2(0.0, 800.0 - w, 1280.0, w), c)
	draw_rect(Rect2(0.0, w, w, 800.0 - w * 2.0), c)
	draw_rect(Rect2(1280.0 - w, w, w, 800.0 - w * 2.0), c)


## 桌面上一共几只猪：行 × 列（改配置就换密度，不用改代码）。位置按网格均分，不写死坐标。
func pig_count() -> int:
	return maxi(1, int(settings.get("pig_rows", 3)) * int(settings.get("pig_cols", 6)))


## 一只猪画多大（像素边长）。这是桌面密度的总开关：猪画小了才塞得下更多只。
## ⚠️ 命中判定和阴影/裂纹都按它等比缩放，别只改绘制 —— 判定不变会变成"看着小、其实很好打"。
func pig_size() -> float:
	return float(settings.get("pig_draw_size", PIG3D_SIZE)) * pig_size_multiplier


## 一群猪如果没有互相排斥，几十秒后必然漂成一坨（随机游走的聚集是迟早的事），
## 桌面上就只剩下一团猪。给一点分离力道，它们才会一直铺满整张桌子。
## O(n²)：18 只 = 324 次/帧，可以忽略。
## 单只活猪的一帧移动：锤子位置作为参数传入（_process 传真实鼠标位，测试传任意位）。
## 移动性格（对齐原版）：锤子靠近时按 flee 倍率逃窜；flee 低的猪（胖警长 0.15）
## 只被逼得挪两步；平时随机换向乱跑，不走直线。含边界反弹与走路弹跳相位。
func update_pig_motion(pig: Dictionary, delta: float, hammer_at: Vector2) -> void:
	# 被瞄上的猪吓僵了：举锤这几百毫秒里定在原地等锤子落下（见 schedule_strike）
	var frozen := float(pig.get("frozen_t", 0.0))
	if frozen > 0.0:
		pig["frozen_t"] = frozen - delta
		pig.velocity = Vector2.ZERO
		return
	var flee_mul := float(pig.type.get("flee", 0.0))
	var away: Vector2 = pig.position - hammer_at
	if flee_mul > 0.0 and away.length() < FLEE_RADIUS:
		# 逃窜速度随 flee 缩放：胖警长（0.15）只被逼得挪两步，
		# 小牛仔（1.3）吓得满桌乱窜；再封顶别快到锤子追不上也没意义。
		var run_speed: float = float(settings.get("pig_speed", 90)) * maxf(float(pig.type.get("speed", 1.0)), flee_mul) * (1.2 + flee_mul * 0.8)
		run_speed = minf(run_speed, float(settings.get("pig_speed", 90)) * 2.2)
		pig.velocity = (away.normalized() if away.length() > 1.0 else Vector2.RIGHT) * run_speed
	else:
		pig.wander_t = float(pig.get("wander_t", 0.0)) - delta
		if pig.wander_t <= 0.0: # 随机换向：快猪换得勤（更活蹦乱跳），慢猪懒得动
			pig.wander_t = randf_range(0.8, 2.4) / maxf(float(pig.type.get("speed", 1.0)), 0.4)
			pig.velocity = random_pig_velocity(pig.type)
	pig.position += pig.velocity * delta * wheel_speed_mul() * (shop.speed_mul() if shop != null else 1.0) * (item_system.speed_mul() if item_system != null else 1.0)
	# 走路弹跳：相位随位移推进（每 40px 一步、蹦一下），速度越快蹦得越快
	pig.hop_phase = fmod(float(pig.get("hop_phase", 0.0)) + pig.velocity.length() * delta / 40.0 * PI, TAU)
	if absf(pig.velocity.x) > 4.0: # 近乎竖直走时别乱翻朝向
		pig.left = pig.velocity.x < 0.0
	if pig.position.x < PIG_BOUNDS.position.x or pig.position.x > PIG_BOUNDS.end.x:
		pig.velocity.x = -pig.velocity.x
		pig.position.x = clampf(pig.position.x, PIG_BOUNDS.position.x, PIG_BOUNDS.end.x)
	if pig.position.y < PIG_BOUNDS.position.y or pig.position.y > PIG_BOUNDS.end.y:
		pig.velocity.y = -pig.velocity.y
		pig.position.y = clampf(pig.position.y, PIG_BOUNDS.position.y, PIG_BOUNDS.end.y)


func separate_pigs(delta: float) -> void:
	# 真 3D 碰撞体：两只猪的碰撞半径取各自视觉半宽（贴图是方形，半宽=边长/2），
	# 不同猪种体型不同（scale），用两者半宽之和做最小中心距，保证任何两只都不叠模。
	for i in range(pigs.size()):
		var a: Dictionary = pigs[i]
		if a.hp <= 0: # 碎掉的猪不占位置
			continue
		var a_r: float = pig_size() * pig_scale(a.type) * 0.5
		var push := Vector2.ZERO
		for j in range(pigs.size()):
			if i == j:
				continue
			var b: Dictionary = pigs[j]
			if b.hp <= 0:
				continue
			var b_r: float = pig_size() * pig_scale(b.type) * 0.5
			var need: float = a_r + b_r
			var d: Vector2 = a.position - b.position
			var dist := d.length()
			if dist >= need:
				continue
			if dist < 0.01: # 完全重合：给个确定方向，避免除以零卡在一起
				d = Vector2.RIGHT.rotated(float(i) * TAU / maxf(1.0, float(pigs.size())))
				dist = 0.01
			push += d / dist * (need - dist)
		if push == Vector2.ZERO:
			continue
		# 一帧内推出重叠（不再用 2.6*delta 慢慢蹭，那追不上猪的跑动速度）。
		# 每只猪只推一半：它和对方各自推 0.5 正好分离到 need，不会弹过头。
		a.position += push * 0.5
		a.position.x = clampf(a.position.x, PIG_BOUNDS.position.x, PIG_BOUNDS.end.x)
		a.position.y = clampf(a.position.y, PIG_BOUNDS.position.y, PIG_BOUNDS.end.y)


## 猪图鉴：已改成独立的 3D 货架面板（PigdexLayer / scripts/pigdex_panel.gd），
## 复用商店那套货架，已解锁的猪正常显示、未解锁的压成黑色剪影。
## 这里只留开关转发；旧的 2D 卡片绘制已删除。
func pigdex_layer() -> Node:
	return get_node_or_null("PigdexLayer")


func open_pigdex() -> void:
	var layer := pigdex_layer()
	if layer == null:
		return
	pigdex_open = true
	layer.call("open_panel")
	Sound.play("click") # 图鉴打开（与调用方点击撞在同一帧时由 8ms 去重兜住）
	sync_cursor()
	queue_redraw()


func close_pigdex() -> void:
	var layer := pigdex_layer()
	pigdex_open = false
	pigdex_hover = -1
	pigdex_reveal.clear()
	if layer != null:
		layer.call("close_panel")
	Sound.play("click")
	sync_cursor()
	queue_redraw()


## 底部那行猪价目表：从 pig_types 直接生成，改了配置就不用跟着改文案。
## 只列出**已经见过**的种类 —— 七种猪的名字全排开这行根本放不下，而且一次全告诉你就没得发现了。
func pig_legend() -> String:
	var types: Array = settings.get("pig_types", [])
	if types.is_empty():
		return "每只两锤 · 每只 +¥" + str(int(settings.get("points_per_pig", 10)))
	var parts := PackedStringArray()
	var locked := 0
	for t in types:
		var id := String(t.get("id", ""))
		if not unlocked_pig_ids.has(id):
			locked += 1
			continue
		if not seen_types.has(id):
			continue
		var v := int(t.get("value", 0))
		parts.append(String(t.get("label", t.get("id", "?"))) + " " + ("+¥" + str(v) if v > 0 else "-¥" + str(-v)))
	if locked > 0:
		parts.append("货架还有 " + str(locked) + " 种待解锁")
	return " · ".join(parts)


## 第一次见到某种猪时给一句说明。warn_only = 开局那批只预警"会让你亏钱"的那一种：
## 开局连着弹三条提示没人看，而倒贴这种事必须有预告，否则玩家会觉得被坑。
func note_pig_type(t: Dictionary, warn_only := false) -> void:
	var id := String(t.get("id", "piggy"))
	if seen_types.has(id):
		return
	seen_types[id] = true
	if warn_only and pig_value(t) >= 0:
		return
	var tip := String(story.get("pig_tip_" + id, ""))
	if tip != "" and not tip_queue.has(tip):
		tip_queue.append(tip)

func reset_game() -> void:
	card_ui.receipt.clear()
	card_ui.hover.assign([0.0, 0.0, 0.0])
	unlocked_pig_ids = ["piggy"]
	_guide_reset()
	while pig3d.size() > pig_count():
		var extra_viewport: Pig3D = pig3d.pop_back()
		if is_instance_valid(extra_viewport):
			extra_viewport.queue_free()
	score = 0
	hits = 0
	broken = 0
	earned_total = 0
	pig_income_total = 0
	settlement_elapsed = 0.0
	day_end_elapsed = 0.0
	day_start_broken = 0
	day_start_hits = 0
	day_start_paid_count = 0
	day_start_pig_income = 0
	day_start_earned_total = 0
	paid_stamp_elapsed = -1.0
	paid_stamp_bill.clear()
	bonus_timer = 0.0
	blackout_fade = 0.0
	collection_flash = 0.0
	game_day = 1
	meta_rewarded = false
	roll_bills() # 里面会 bills_fx.reset() 并按新账单重建效果来源
	score = meta_starting_cash() + legacy_level("watch") * 20 + legacy_level("capital") * 35 # 旧怀表：开局资金
	hud_coin_balance = float(score)
	pile_coins_shown = float(balance_coin_total(float(score))) # 开局直接摆满，不播放逐枚动画
	coin_flights.clear()
	coin_land_pulse = 0.0
	last_observed_score = score
	# 代价型卡的加成必须在算体力上限之前清掉：否则"孤注一掷"会把上限一路压低到下一局。
	stamina_max_multiplier = 1.0
	type_value_bonus.clear()
	type_value_penalty = 1.0
	light_hammer_off = false
	heavy_hammer_multiplier = 1.0
	pay_greed_per_pay = 0.0
	# 首日从基础体力开始，旧存档的训练加成在第一次休息时恢复一次。
	deferred_grip_bonus = legacy_level("grip") * 12.0
	settings["stamina_max"] = base_stamina_max
	settings["stamina_regen_per_second"] = legacy_level("flask") * 0.12
	_refresh_stamina_decay()
	# 第一张卡要来得晚一点（card_first_at）：开局这段必须是"砸 → 爆钱 → 砸"的连续反馈，
	# 把对外服务的教学/抉择留到玩家已经上手之后。之后每张按 card_interval 间隔。
	phase = "playing"
	card_type = ""
	card_offers.clear()
	charging = false
	charge_t = 0.0
	charge_pig = -1
	pending_strike = {}
	pending_t = 0.0
	swing_queue.clear()
	pending_challenge = {}
	challenge_warn_t = 0.0
	challenge_rest_t = 0.0
	challenge_count = 0
	challenge_bill_tag = ""
	challenge_label = ""
	hammer_damage_bonus = legacy_level("force")
	stamina_cost_reduction = 0.0
	earnings_multiplier = 1.0 + 0.06 * legacy_level("abacus") # 商人算盘：永久收益加成，与对局内卡牌乘区叠乘
	combo_bonus_per_hit = 0
	hammer_reach_multiplier = 1.0 + 0.05 * legacy_level("reach")
	hammer_cooldown_reduction = 0.0
	stamina_regen_bonus = 0.0
	run_crit_bonus = 0.0
	pig_size_multiplier = 1.0
	pig_population_doubled = false
	if meta_unlocked.has("combo_school"):
		combo_bonus_per_hit = 1
	challenge_streak = 0
	bill_amount = int(settings.bill_amount)
	bill_time = float(settings.bill_time)
	bill_timer = 0.0
	collected = 0
	coins.clear()
	collect_cards.clear()
	collect_round = 1
	collect_pick_t = 0.0
	collect_picked = -1
	collect_debt = 0
	collect_pain = 0.0
	double_timer = 0.0
	combo_count = 0
	combo_timer = 0.0
	combo_max = 0
	best_gain = 0
	gamble_wins = 0
	gamble_losses = 0
	hit_stop = 0.0
	shake = 0.0
	impact_timer = 0.0
	shock_fx.clear()
	golden_fx.clear()
	toy_fx.clear()
	shake_x = 0.0
	shake_y = 0.0
	dodgers.clear()
	dodger_spawn_timer = 0.0
	dodge_lives = int(settings.dodge_lives)
	invincible_timer = 0.0
	cooldown = 0.0
	swing = 0.0
	gamble_state = "none"
	gamble_t = 0.0
	gamble_dim = 0.0
	gamble_heads = true
	gamble_round = 0
	gamble_bet = 0
	gamble_dragging = false
	collection_mode = false
	particles.clear()
	popups.clear()
	stamina = float(settings.get("stamina_max", 100))
	stamina_flash = 0.0
	end_reason = ""
	pigs.clear()
	seen_types.clear()
	tip_queue.clear()
	tip_text = ""
	tip_timer = 0.0
	var cols := int(settings.get("pig_cols", 6))
	var rows := int(settings.get("pig_rows", 3))
	for row in range(rows):
		for col in range(cols):
			var t := pick_pig_type()
			var hp := pig_max_hp(t)
			# 按网格均分活动区：加行加列不用再改坐标，猪多了也不会挤成一堆
			pigs.append({
				"position": Vector2(
					PIG_BOUNDS.position.x + (float(col) + 0.5) * PIG_BOUNDS.size.x / float(cols),
					PIG_BOUNDS.position.y + (float(row) + 0.5) * PIG_BOUNDS.size.y / float(rows)),
				"type": t, "hp": hp, "max_hp": hp, "respawn": 0.0,
				"flash": 0.0, "hop": 0.0, "seed": float(row * 4 + col),
				"hop_phase": randf() * TAU, # 弹跳相位随机起步，不然满桌猪齐刷刷同起同落
				"left": true, # 朝向：素材朝左画，往右走时镜像（见 draw_pig_sprite）
				"velocity": random_pig_velocity(t)
			})
			note_pig_type(t, true) # 开局这批只预警会亏钱的那种
	if use_3d:
		for i in range(mini(pigs.size(), pig3d.size())):
			pig3d[i].apply_type(Dictionary(pigs[i].type))
	if wheel != null:
		wheel.reset_run() # 新局：机会/连击/三个 buff 计时全部清零（多余的金猪视口上面已随 pig3d 裁掉）
	build.reset() # 新局：本局构筑卡全部清空
	for i in range(build_bars.size()):
		build_bars[i] = 0.0
	if shop != null:
		shop.reset_run() # 新局：已买锤子/技能/快捷栏全部清回初始（商店是局内资源）
	var shop_layer := get_node_or_null("ShopLayer")
	if shop_layer != null and shop_layer.has_method("reset_purchases"):
		shop_layer.reset_purchases() # 新局：道具商店已购锤子/道具与装备状态一并清空
	day_events.reset_run() # 新局：里程碑日程重排，排队事件清空
	escape.reset_run() # 逃跑场面复位（防结算瞬间残留在 intro/run 态）
	queue_redraw()

# 窗口失焦时松开下注滑条，避免鼠标在窗口外抬起后仍跟着移动改金额
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		gamble_dragging = false


func _process(delta: float) -> void:
	# 长按 Esc = 「全部暂缓」：必须赶在所有提前 return 之前计时，短按则由松开时结算
	if bill_review_esc_hold >= 0.0 and bill_review_active and phase == "day_end" \
			and paid_stamp_elapsed < 0.0 and not story_active:
		bill_review_esc_hold += delta
		if bill_review_esc_hold >= REVIEW_ESC_HOLD:
			resolve_bill_review(false, true)
	# 封面动画：必须在所有提前 return 之前计时并重绘，否则停在封面时画面是死的
	if intro_open:
		cover_t += delta
		queue_redraw()
	if story_active: # 开场剧情：只走打字机，整局暂停（猪/账单/体力都不动）
		_story_tick(delta)
		return
	# 命运金币舞台不显示商店面板：右上角浮动按钮已撤，面板仍挂在独立 CanvasLayer 上，
	# 每帧同步显隐，避免赌局过程中残留商店层。
	var shop_layer := get_node_or_null("ShopLayer")
	if shop_layer != null:
		shop_layer.visible = not _gamble_stage_active()
	var bag_layer := get_node_or_null("BagLayer")
	if bag_layer != null:
		bag_layer.visible = not _gamble_stage_active()
	card_ui.tick(delta, get_global_mouse_position(), UPGRADE_CARD_RECTS, phase == "card", card_pop)
	quick_paid_timer = maxf(0.0, quick_paid_timer - delta)
	sync_cursor() # 必须排在所有提前 return 之前：翻账本时整局是停的，但箭头得还回来
	if hammer3d == null and not DisplayServer.get_name().contains("headless"):
		# 编辑器热重载不会重跑 _ready()；运行中的窗口也要能补建新加入的 3D 锤子视口。
		hammer3d = Hammer3DScript.new()
		add_child(hammer3d)
	if coin3d_gold == null and not DisplayServer.get_name().contains("headless"):
		coin3d_gold = Coin3DScript.new()
		coin3d_gold.variant = "gold"
		add_child(coin3d_gold)
	if coin3d_silver == null and not DisplayServer.get_name().contains("headless"):
		coin3d_silver = Coin3DScript.new()
		coin3d_silver.variant = "silver"
		add_child(coin3d_silver)
	if coin3d_gold_back == null and not DisplayServer.get_name().contains("headless"):
		coin3d_gold_back = Coin3DScript.new()
		coin3d_gold_back.variant = "gold"
		coin3d_gold_back.back_face = true
		add_child(coin3d_gold_back)
	if coin3d_silver_back == null and not DisplayServer.get_name().contains("headless"):
		coin3d_silver_back = Coin3DScript.new()
		coin3d_silver_back.variant = "silver"
		coin3d_silver_back.back_face = true
		add_child(coin3d_silver_back)
	if paid_stamp_elapsed >= 0.0: # 先让缴费回执和红章完整演出，再交还卡片选择输入
		paid_stamp_elapsed += delta
		if paid_stamp_elapsed >= 0.95:
			paid_stamp_elapsed = -1.0
			paid_stamp_bill.clear()
		queue_redraw()
		return
	if phase == "card":
		# 抽卡是纯演出模态：翻牌动画自己走表，不被账单通知/小游戏弹窗这些桌面模态挡住。
		# （旧代码把它挂在 _process 末尾：若此时刚好弹了账单通知，card_pop 不涨，卡片会定格在半路）
		card_pop += delta
		if card_type == "reward" and card_offers.size() == 3:
			# 三张牌依次翻面：每翻一张给一声纸牌响，弹卡这一段才有听得见的节奏
			while card_flip_sfx < 3 and card_pop >= card_ui.FLIP_START + float(card_flip_sfx) * card_ui.FLIP_STAGGER:
				Sound.play("card", 1.0 + 0.07 * float(card_flip_sfx), 0.62, false)
				card_flip_sfx += 1
		queue_redraw()
		return
	if phase in ["finished", "bankrupt"]: # 结算阶段停住桌面，只播放金币入库演出
		settlement_elapsed += delta
		update_coin_flights(delta)
		queue_redraw()
		return
	if wheel != null and wheel.is_open(): # 转盘弹窗：整局暂停（猪停刷、不能砸）；转盘自己的 _process 继续转
		queue_redraw()
		return
	if phase == "day_end": # 当天收工：停住桌面，允许玩家逛商店后再进入下一天
		day_end_elapsed += delta
		update_coin_flights(delta) # 最后一锤的金币仍要飞完并落到账堆
		queue_redraw()
		return
	# 账单通知在赌局独立舞台期间让路：舞台把弹窗遮住了，若这里还在 bill_notice_open 上提前 return，
	# 赌局状态机（含锤子跟手）就永远不推进 —— 画面看似正常、锤子却钉死在金币上（实测复现）。
	if bill_open or (bill_notice_open and not _gamble_stage_active()) or bill_detail >= 0 or quick_bill_hover() or help_open or pigdex_open or build.panel_open or day_events.is_open() or shop_open or (shop != null and shop.is_open()) or (shop_layer != null and shop_layer.has_method("is_panel_open") and bool(shop_layer.call("is_panel_open"))) or (item_system != null and item_system.is_modal()) or (bag_layer != null and bag_layer.has_method("is_panel_open") and bool(bag_layer.call("is_panel_open"))): # 账单/图鉴/构筑/小游戏/商店/背包都是模态界面
		queue_redraw()
		return
	if shop != null:
		shop.tick(delta) # 技能冷却/buff 计时只在游戏运行时走，面板打开时上面已 return
	elapsed += delta
	if tutorial_step == 1: # 瞄准步骤：光标进圈就教下一步（蓄力）
		var tgt: Dictionary = _tutorial_target()
		if tgt.is_empty():
			tutorial_step = 0 # 桌上没猪了：直接放手让玩家自己玩
		elif get_global_mouse_position().distance_to(tgt.position) <= pig_size() * 0.5 + 24.0:
			tutorial_step = 2
	elif tutorial_step == 3: # 第一只猪已碎：横幅停留几秒收掉，记进存档
		tutorial_t += delta
		if tutorial_t > 3.2:
			tutorial_step = 4
			tutorial_done = true
			save_meta()
	stun_t = maxf(0.0, stun_t - delta) # 重力锤落地硬直：时间到了才能再挥
	if hit_stop > 0.0: # 打击顿帧：命中瞬间全场定格几帧 —— 冷却/猪/计时全停，只留给眼睛
		hit_stop = maxf(0.0, hit_stop - delta)
		if hit_stop > 0.0: # 还没解冻：这一帧定格。大步长（卡顿后的补帧/测试跳帧）一次耗完就照常走
			queue_redraw()
			return
	update_coin_flights(delta)
	if score > last_observed_score: # 累计每笔新增收入；还账扣款不会倒扣进度
		earned_total += score - last_observed_score
	last_observed_score = score
	challenge_rest_t = maxf(0.0, challenge_rest_t - delta) # 考核后的喘息冷却只在游玩态走表
	advance_calendar()
	if bill_notice_open and not _gamble_stage_active(): # 赌局舞台期间通知排队，别冻住锤子和状态机
		queue_redraw()
		return
	if not pending_challenge.is_empty() and phase == "playing" and not bill_notice_open:
		if challenge_warn_t > 0.0: # 预告期：横幅倒计时亮着，玩家照常砸猪，归零才进考核
			challenge_warn_t = maxf(0.0, challenge_warn_t - delta)
		if challenge_warn_t <= 0.0: # 同帧清零同帧开考：大步长（补帧/测试跳帧）也不拖一拍
			start_bill_challenge()
			queue_redraw()
			return
	if phase == "playing": # 结束了就不再催收
		bills_fx.update_collection(delta, float(earned_total))
	if update_gamble(delta): # 抛硬币翻面/落定时整局暂停：猪不走、卡不计时
		queue_redraw()
		return
	cooldown = maxf(0.0, cooldown - delta)
	if cooldown <= 0.0 and not pending_strike.is_empty():
		fire_pending_strike()
	elif pending_t > 0.0:
		pending_t -= delta
		if pending_t <= 0.0:
			pending_strike = {} # 等太久了：玩家早就另起一锤了，这一锤作废
	if charging:
		# 蓄力封顶之后继续按住不再变强，但也不会掉 —— 玩家可以安心瞄准。
		charge_t = minf(CHARGE_MAX * 1.4, charge_t + delta)
	swing = maxf(0.0, swing - delta)
	# 半空中的挥锤：锤头落地那一帧才结算命中（举锤 → 下砸共 SWING_CONTACT 秒）
	if not swing_queue.is_empty():
		for entry in swing_queue:
			entry["t"] = float(entry.get("t", 0.0)) - delta
		while not swing_queue.is_empty() and float(swing_queue[0].get("t", 0.0)) <= 0.0:
			_land_swing(swing_queue.pop_front())
	impact_timer = maxf(0.0, impact_timer - delta)
	var alive_arcs: Array[Dictionary] = []
	for arc in shock_fx:
		arc["life"] = float(arc.get("life", 0.0)) - delta
		if float(arc["life"]) > 0.0:
			alive_arcs.append(arc)
	shock_fx = alive_arcs
	var alive_toy: Array[Dictionary] = []
	for fx in toy_fx:
		fx["t"] = float(fx.get("t", 0.0)) + delta
		for shard in fx["shards"]:
			shard["life"] = float(shard.get("life", 0.0)) - delta
			shard["pos"] = Vector2(shard["pos"]) + Vector2(shard["vel"]) * delta
			shard["vel"] = Vector2(shard["vel"]) * 0.88 + Vector2(0.0, 220.0) * delta # 轻飘飘的白色碎屑
			shard["spin"] = float(shard.get("spin", 0.0)) + delta * 9.0
		if float(fx["t"]) < TOY_FX_LIFE:
			alive_toy.append(fx)
	toy_fx = alive_toy
	var alive_golden: Array[Dictionary] = []
	for fx in golden_fx:
		fx["t"] = float(fx.get("t", 0.0)) + delta
		for spark in fx["sparks"]:
			spark["life"] = float(spark.get("life", 0.0)) - delta
			spark["pos"] = Vector2(spark["pos"]) + Vector2(spark["vel"]) * delta
			spark["vel"] = Vector2(spark["vel"]) * 0.92 + Vector2(0.0, 260.0) * delta # 火星飞散后受重力下落
		if float(fx["t"]) < GOLDEN_WAVE_TIME:
			alive_golden.append(fx)
	golden_fx = alive_golden
	bonus_timer = maxf(0.0, bonus_timer - delta)
	collection_flash = maxf(0.0, collection_flash - delta)
	# 停电暗化渐入渐出（0.6 秒），不要闪
	var want_fade := 1.0 if bills_fx.is_active("blackout") else 0.0
	blackout_fade = move_toward(blackout_fade, want_fade, delta / 0.6)
	# 停电时把房间底噪一起掐掉：声音没了比画面变暗更能让人意识到"房子断电了"
	Sound.set_ambience(blackout_fade < 0.5)
	double_timer = maxf(0.0, double_timer - delta)
	if wheel != null:
		wheel.tick(delta) # 转盘层：余额跨线送机会、buff 独立倒计时、金猪压扁/到期
	if phase == "playing":
		build.tick(delta, self) # 卡片2.0：狂暴/幸运锁/贪婪税计时、闪电特效寿命
	# 本局构筑条：五条分支平滑追到当前数值；选卡那一下的闪白由 build.tick 衰减
	var build_targets: Array[Dictionary] = build_branch_values()
	for i in range(build_bars.size()):
		build_bars[i] = move_toward(build_bars[i], float(build_targets[i]["ratio"]), delta * 1.8)
	combo_timer = maxf(0.0, combo_timer - delta)
	if combo_timer <= 0.0:
		combo_count = 0
	shake = maxf(0.0, shake - delta)
	if shake > 0.0:
		var k: float = shake / float(settings.get("shake_duration", 0.12))
		var intensity: float = float(settings.get("shake_intensity", 4.0)) * k
		shake_x = randf_range(-1.0, 1.0) * intensity
		shake_y = randf_range(-1.0, 1.0) * intensity
	else:
		shake_x = 0.0
		shake_y = 0.0
	stamina_flash = maxf(0.0, stamina_flash - delta)
	if phase == "playing":
		var stamina_max := float(settings.get("stamina_max", 100))
		var stamina_decay := float(settings.get("stamina_decay_per_second", 1.0))
		stamina = maxf(0.0, stamina - stamina_decay * SkillTreeV2.decay_multiplier(stamina / maxf(1.0, stamina_max), legacy_level("reserve")) * delta)
		var stamina_regen := float(settings.get("stamina_regen_per_second", 0.0)) + stamina_regen_bonus
		if bills_fx.is_synergy_active("health_fatigue"):
			var fatigue_rule: Dictionary = bills_fx.synergy_rule("health_fatigue")
			stamina_regen -= float(fatigue_rule.get("stamina_regen_penalty", 0.12))
		stamina_regen = maxf(0.0, stamina_regen)
		stamina = minf(stamina_max, stamina + stamina_regen * delta)
		hammer_position = get_global_mouse_position()
		update_hammer_lean(delta)
		if _auto_swing_wanted():
			# 原作手感：锤子自己按节奏落下，玩家只负责移动鼠标瞄准
			schedule_strike(hammer_position + AIM_OFFSET, 1.0)
		for i in range(pigs.size()):
			var pig: Dictionary = pigs[i]
			pig.flash = maxf(0.0, pig.flash - delta)
			if float(pig.get("zap_t", 0.0)) > 0.0: # 电击锤连锁的闪蓝：独立于白闪计时
				pig["zap_t"] = maxf(0.0, float(pig.get("zap_t", 0.0)) - delta)
			pig.hop = maxf(0.0, pig.hop - delta)
			if pig.hp > 0:
				update_pig_motion(pig, delta, hammer_position)
			else:
				pig.respawn -= delta * wheel_speed_mul() # 转盘变慢/变快同样作用于刷新速度
				if pig.respawn <= 0.0:
					pig.type = pick_pig_type() # 重生时换一种：桌上永远有新的诱惑
					pig.max_hp = pig_max_hp(pig.type)
					pig.hp = pig.max_hp
					pig.erase("crack_origin")
					pig.velocity = random_pig_velocity(pig.type)
					note_pig_type(pig.type)
					if use_3d and i < pig3d.size():
						pig3d[i].apply_type(Dictionary(pig.type))
		separate_pigs(delta)
		if stamina < swing_stamina_cost() and swing_queue.is_empty():
			end_round_exhausted()
	elif phase == "challenge":
		hammer_position = get_global_mouse_position()
		update_hammer_lean(delta)
		if card_type == "collect":
			update_collect(delta) # 摆钱凑整：bill_timer 是"本轮倒计时"，由它自己推进
		else:
			bill_timer -= delta
			escape.update(delta) # 逃跑场面：开场演出 + 双车道跑酷（十五轮）
	# 3D 舞台：只在凑钱考核期间活着。逃跑场面是横版 2D 自绘，不走 3D 舞台。
	if challenge3d != null:
		if phase == "challenge" and card_type == "collect":
			challenge3d.set_active(true)
			# mode 传空：柜台只当背景板，金色跟随圈收起来 —— 这关要读的是卡片，不是瞄硬币
			challenge3d.sync(coins, dodgers, hammer_position, "", invincible_timer)
		else:
			challenge3d.set_active(false)
	for i in range(particles.size() - 1, -1, -1):
		var p: Dictionary = particles[i]
		p.life -= delta
		p.position += p.velocity * delta
		p.velocity.y += 480.0 * delta # 金币轻，掉得比陶片"慢"一点才飘得起来
		p.spin += float(p.get("spin_speed", 0.0)) * delta # 金币在空中翻跟头
		if p.get("coin", false):
			# 撒出的金币要真的落在桌面上：碰到桌面高度就弹三下，然后倒向平躺躺着淡出。
			# 原来金币一路飞出去、在半空中淡没，视觉上就是"钱浮在桌子上方"。
			var gy: float = float(p.get("ground_y", p.position.y))
			if p.position.y >= gy:
				p.position.y = gy
				var hits: int = int(p.get("bounces", 0))
				if hits < 3 and p.velocity.y > 60.0:
					p.velocity.y = -absf(p.velocity.y) * 0.42
					p.velocity.x *= 0.68 # 弹起保留更多水平速度：弹跳越弹越远
					p.bounces = hits + 1
					p.spin_speed = float(p.get("spin_speed", 0.0)) * 0.62
				else:
					p.velocity = Vector2.ZERO
					p.spin_speed = 0.0 # 躺定后停止翻转/自转，保持随机落桌朝向
					p.flat = minf(1.0, float(p.get("flat", 0.0)) + delta * 14.0)
		if p.life <= 0.0:
			particles.remove_at(i)
	for i in range(popups.size() - 1, -1, -1):
		popups[i].life -= delta
		popups[i].position.y -= 48.0 * delta
		if popups[i].life <= 0.0:
			popups.remove_at(i)
	if tip_timer > 0.0: # 一句一句放：新的猪来了才说，说完再排下一句
		tip_timer -= delta
		if tip_timer <= 0.0:
			tip_text = ""
	elif not tip_queue.is_empty():
		tip_text = String(tip_queue.pop_front())
		tip_timer = 2.8
	if use_3d:
		for i in range(pigs.size()):
			pig3d[i].update_visual(pigs[i], elapsed)
	queue_redraw()

func _input(event: InputEvent) -> void:
	# 输入探针：设 HAMMERPIG_INPUT_DEBUG=1 启动时打印收到的原始输入事件（诊断"点击没反应"用）
	if OS.get_environment("HAMMERPIG_INPUT_DEBUG") != "1":
		return
	if event is InputEventMouseButton and event.pressed:
		print("INPUT-DEBUG 鼠标点击 pos=", event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		print("INPUT-DEBUG 按键 ", event.keycode)

func _unhandled_input(event: InputEvent) -> void:
	if paid_stamp_elapsed >= 0.0:
		return # 印章落下期间锁住输入，避免跳过缴费反馈
	if item_system != null and item_system.is_modal():
		return # 延期印章正在选账单：点击/按键由 ItemSystem 自己处理
	var bag_hud := get_node_or_null("BagLayer")
	if bag_hud != null and bag_hud.has_method("is_panel_open") and bool(bag_hud.call("is_panel_open")):
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_I or event.keycode == KEY_ESCAPE):
			bag_hud.call("close_panel")
		return # 背包开着：鼠标/键盘交给 BagLayer，别让游戏本体收到
	# 序幕期间一切游戏内模态都不许抢输入：否则开局资金恰好够赌局门槛时，
	# bet 态会吞掉序幕页的点击，玩家点「敲开第一只」毫无反应（F5 复现过）。
	# 加 not intro_open 守卫，让点击落到下面的 intro_open 分支。
	if gamble_state in ["strike", "flip", "result"] and not intro_open:
		return # 锤击、翻面和结果展示期间锁定操作，保证动画完整播完
	if gamble_state == "bet" and not intro_open:
		if event is InputEventMouseButton:
			var bet_point: Vector2 = event.position
			if event.pressed and GAMBLE_SLIDER_HIT.has_point(bet_point):
				# 滑条支持点击定位 + 按住拖动，金额可取 1~当前资产的任意整数
				if event.button_index == MOUSE_BUTTON_LEFT:
					gamble_dragging = true
					_set_gamble_bet_from_x(bet_point.x)
					Sound.play("click")
					return
				if event.button_index == MOUSE_BUTTON_WHEEL_UP:
					_nudge_gamble_bet(-1)
					return
				if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					_nudge_gamble_bet(1)
					return
			if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				if GAMBLE_CONFIRM_RECT.has_point(bet_point):
					_confirm_gamble_bet()
					return
				if GAMBLE_CANCEL_RECT.has_point(bet_point):
					_cancel_gamble_bet()
					return
			elif not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and gamble_dragging:
				gamble_dragging = false
				return
			return
		if event is InputEventMouseMotion and gamble_dragging:
			_set_gamble_bet_from_x(event.position.x, false)
			return
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_ESCAPE:
					_cancel_gamble_bet()
				KEY_LEFT, KEY_UP:
					_nudge_gamble_bet(-1)
				KEY_RIGHT, KEY_DOWN:
					_nudge_gamble_bet(1)
				KEY_PAGEUP:
					_nudge_gamble_bet(-10)
				KEY_PAGEDOWN:
					_nudge_gamble_bet(10)
				KEY_HOME:
					_set_gamble_bet(1)
				KEY_END:
					_set_gamble_bet(score)
			return
	if OS.get_environment("HAMMERPIG_INPUT_DEBUG") == "1" and event is InputEventMouseButton and event.pressed:
		print("INPUT-DEBUG unhandled 收到点击 phase=", phase, " intro_open=", intro_open, " story_page=", story_page)
	if shop != null and shop.is_open(): # 道具商店/背包打开：输入全转发给 shop（购买/拖拽、T/I/Esc 关闭）
		shop.handle_input(event)
		return
	if shop_open: # 技能树：输入只认商店。B / Esc 关闭，点击交给购买/关闭按钮
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode in [KEY_B, KEY_K, KEY_ESCAPE]):
			shop_open = false
			Sound.play("click")
			sync_cursor()
			queue_redraw()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			legacy_shop_click(get_global_mouse_position())
		return
	if intro_open: # 封面期间吞掉一切输入：点任意处 / 按任意键开始
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_begin_game() # 首次播放开场剧情，之后直接开打
			queue_redraw()
		elif event is InputEventKey and event.pressed and not event.echo:
			_begin_game()
			queue_redraw()
		return
	if story_active: # 开场剧情：点击/空格/回车翻页，Esc 跳过（对话期间整局暂停）
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_story_advance()
		elif event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				Sound.play("click") # 跳过剧情
				_story_finish()
			elif event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				_story_advance()
		queue_redraw()
		return
	if wheel != null and wheel.is_open(): # 转盘弹窗期间：只认「确认」（点击或空格/回车），其余一律吞掉
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			wheel.handle_click(get_global_mouse_position())
		elif event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
				wheel.confirm_result()
		return
	if build.panel_open:
		var clicked_build: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and BUILD_BUTTON.has_point(event.position)
		if clicked_build or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_C, KEY_ESCAPE]):
			build.panel_open = false
			Sound.play("click")
			sync_cursor()
			queue_redraw()
		return
	if day_events != null and day_events.is_open(): # 天数小游戏弹窗：吞掉一切输入（洗牌下注需接收滑条拖动/滚轮）
		day_events.handle_input(event)
		return
	if bill_notice_open and not _gamble_stage_active(): # 自动弹出的账单通知：暂停敲猪，明确选择现在支付或暂缓；赌局期间让路给砸金币
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var notice_point := get_global_mouse_position()
			if DETAIL_PAY.has_point(notice_point):
				resolve_bill_notice(true)
			elif DETAIL_CLOSE.has_point(notice_point):
				resolve_bill_notice(false)
		elif event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_ENTER, KEY_SPACE, KEY_P]:
				resolve_bill_notice(true)
			elif event.keycode in [KEY_ESCAPE, KEY_N]:
				resolve_bill_notice(false)
		return
	if bill_review_active and phase == "day_end": # 收工「还账单」：三按钮 + 快捷键，其余输入吞掉
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var review_point := get_global_mouse_position()
			if bill_review_bill.is_empty():
				resolve_bill_review(false, true) # 汇总卡：点任意处或「知道了」收尾
			elif REVIEW_PAY.has_point(review_point):
				resolve_bill_review(true)
			elif REVIEW_DEFER.has_point(review_point):
				resolve_bill_review(false)
			elif REVIEW_DEFER_ALL.has_point(review_point):
				resolve_bill_review(false, true)
		elif event is InputEventKey:
			if event.pressed and not event.echo:
				if event.keycode in [KEY_ENTER, KEY_SPACE, KEY_P] and not bill_review_bill.is_empty():
					resolve_bill_review(true)
				elif event.keycode == KEY_TAB:
					resolve_bill_review(false, true)
				elif event.keycode == KEY_ESCAPE:
					bill_review_esc_hold = 0.0 # 先记下，松开时区分短按暂缓 / 长按全部暂缓
				elif event.keycode in [KEY_N, KEY_B]:
					resolve_bill_review(false)
			elif not event.pressed and event.keycode == KEY_ESCAPE and bill_review_esc_hold >= 0.0:
				bill_review_esc_hold = -1.0
				resolve_bill_review(false)
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_H or (help_open and event.keycode == KEY_ESCAPE)):
		help_open = not help_open
		Sound.play("click")
		sync_cursor()
		queue_redraw()
		return
	# 猪图鉴：G 开/关，打开时 Esc 关闭（图鉴是模态的，吞掉其余输入）。
	# 面板本体是 PigdexLayer（独立 CanvasLayer），按钮点击走 GUI 输入，不经过这里；
	# 这里只负责键盘开关和「别让游戏本体收到点击」。
	if pigdex_open:
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_G or event.keycode == KEY_ESCAPE):
			close_pigdex()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
		open_pigdex()
		return
	if _build_button_visible() and not help_open and not bill_open and bill_detail < 0 and not shop_open:
		var clicked_build: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and BUILD_BUTTON.has_point(event.position)
		if clicked_build or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C):
			build.panel_open = true
			Sound.play("click")
			sync_cursor()
			queue_redraw()
			return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if HELP_BUTTON.has_point(get_global_mouse_position()) or help_open:
			help_open = not help_open
			Sound.play("click")
			sync_cursor()
			queue_redraw()
			return
		if PIGDEX_BUTTON.has_point(get_global_mouse_position()):
			open_pigdex()
			return
	if help_open:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Sound.play("click", 0.85, 0.35) # 帮助面板内其他位置：轻响，别把点击吞成静默
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_K and phase in ["playing", "day_end", "finished", "bankrupt"] and not bill_open and bill_detail < 0:
			shop_open = true
			Sound.play("click")
			sync_cursor()
			queue_redraw()
			return
		if tutorial_step in [1, 2, 3] and event.keycode == KEY_ESCAPE: # 教学随时可跳：不把老玩家按在教程里
			tutorial_step = 4
			tutorial_done = true
			Sound.play("click")
			save_meta()
			queue_redraw()
			return
		if phase in ["playing", "day_end"] and shop != null and not bill_open and bill_detail < 0 and not help_open and not build.panel_open:
			# 道具商店的三个入口：商店/背包/快捷栏技能。只在真正的游玩阶段生效，不抢其他界面的键
			if event.keycode == KEY_T:
				if phase == "day_end":
					# 收工画面按 T 与「商店」按钮一致：进新商店（ShopLayer）。
					# 面板开着时 ShopLayer 会先消费 T 关闭面板，不会到这里重复打开。
					var shop_layer := get_node_or_null("ShopLayer")
					if shop_layer != null and shop_layer.has_method("toggle_panel"):
						shop_layer.call("toggle_panel")
				else:
					shop.try_open_shop()
				sync_cursor()
				queue_redraw()
				return
			if event.keycode == KEY_I:
				var bag_layer := get_node_or_null("BagLayer")
				if bag_layer != null and bag_layer.has_method("toggle_panel"):
					bag_layer.call("toggle_panel") # 独立背包（锤子 / 技能道具）
				else:
					shop.try_open_backpack() # 回退：旧商店背包
				sync_cursor()
				queue_redraw()
				return
			if event.keycode in [KEY_1, KEY_2, KEY_3]:
				shop.try_activate_skill(int(event.keycode - KEY_1))
				queue_redraw()
				return
		if phase == "challenge" and card_type == "dodge" and escape != null:
			# 逃跑场面：↑↓/W/S 换道，空格跳过开场演出。先于 B/账本等全局键处理
			if event.keycode in [KEY_UP, KEY_W, KEY_DOWN, KEY_S, KEY_SPACE, KEY_ENTER]:
				escape.handle_key(event.keycode)
				queue_redraw()
				return
		if event.keycode == KEY_B: # 账本：开 / 收起
			if bill_detail >= 0:
				bill_detail = -1
				Sound.play("click")
			else:
				bill_open = not bill_open
				Sound.play("page", 1.05 if bill_open else 1.25, 0.8)
			clamp_bill_page()
			queue_redraw()
			return
		if event.keycode == KEY_ESCAPE: # 逐层退出：大账单 → 账本 → 桌面
			if bill_detail >= 0:
				bill_detail = -1
				Sound.play("click")
			elif bill_open:
				bill_open = false
				Sound.play("page", 1.25, 0.7)
			queue_redraw()
			return
		if bill_open and bill_detail < 0:
			if event.keycode == KEY_LEFT:
				bill_page -= 1
				Sound.play("page", 1.3, 0.55)
			elif event.keycode == KEY_RIGHT:
				bill_page += 1
				Sound.play("page", 1.3, 0.55)
			clamp_bill_page()
			queue_redraw()
			return
		if event.keycode == KEY_M: # 静音
			Sound.toggle()
			if not Sound.muted:
				Sound.play("click")
			return
		if event.keycode == KEY_J: # BGM 单独开关：不爱听音乐的人不用把音效一起关掉
			Sound.set_music(not Sound.music_on)
			Sound.play("click")
			return
		if event.keycode == KEY_R:
			Sound.play("click")
			reset_game()
		elif phase == "card" and card_offers.size() == 3 and event.keycode in [KEY_1, KEY_2, KEY_3]:
			if card_ui.cards_ready(card_pop): # 翻牌动画没播完不结算，免得玩家盲选
				apply_card(int(event.keycode - KEY_1))
			else:
				Sound.play("click", 0.85, 0.3) # 牌还没翻完：按了也算收到
		elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			if phase == "card":
				if card_type == "reward" and card_offers.size() == 3 and not card_ui.cards_ready(card_pop):
					Sound.play("click", 0.85, 0.3)
				else:
					apply_card()
			elif phase == "day_end":
				start_next_day()
			elif phase == "finished" or phase == "bankrupt":
				Sound.play("click")
				reset_game()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		# 松开鼠标：这一锤落下去。轻点 = 快锤（和以前一模一样），按住 = 重锤。
		if charging:
			charging = false
			var ratio := clampf(charge_t / CHARGE_MAX, 0.0, 1.0)
			charge_t = 0.0
			if phase == "playing" and not bill_open and bill_detail < 0 \
					and not help_open and not build.panel_open and gamble_state != "flip" and gamble_state != "result":
				strike_release(get_global_mouse_position() + AIM_OFFSET, 1.0 + pow(ratio, 1.6) * CHARGE_POWER)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var point := get_global_mouse_position()
		if phase in ["playing", "day_end"] and SKILL_TREE_BUTTON_RECT.has_point(point):
			shop_open = true
			Sound.play("click")
			sync_cursor()
			queue_redraw()
			return
		if phase in ["playing", "day_end"] and SHOP_NAV_RECT.has_point(point):
			# 商店：右上角浮动图标已撤，统一从顶栏进入 ShopLayer 面板
			var shop_layer := get_node_or_null("ShopLayer")
			if shop_layer != null and shop_layer.has_method("toggle_panel"):
				shop_layer.call("toggle_panel")
			Sound.play("click")
			sync_cursor()
			queue_redraw()
			return
		if phase in ["playing", "day_end"] and BAG_NAV_RECT.has_point(point):
			# 背包：独立 BagLayer（已从商店面板拆出）
			var bag_layer := get_node_or_null("BagLayer")
			if bag_layer != null and bag_layer.has_method("toggle_panel"):
				bag_layer.call("toggle_panel")
			Sound.play("click")
			sync_cursor()
			queue_redraw()
			return
		if phase in ["playing", "day_end"] and PIGDEX_NAV_RECT.has_point(point):
			open_pigdex() # 存钱罐：查看猪的等级/图鉴
			Sound.play("click")
			return
		if phase == "playing" and GAME_MONEY_RECT.has_point(point):
			if score >= gamble_threshold():
				open_gamble_bet()
			else:
				popups.append({"position": Vector2(640, 300), "life": 1.6,
					"text": "余额达到 ¥" + str(gamble_threshold()) + " 后可进入命运金币"})
			Sound.play("click")
			return
		if phase in ["playing", "day_end"] and not bill_open and bill_detail < 0 \
				and BILL_NAV_RECT.has_point(point):
			bill_open = true
			bill_page = 0
			Sound.play("page") # 账本摊开：翻页声比翻牌声更贴
			queue_redraw()
			return
		if bill_detail >= 0: # 正在看一张放大的账单
			if DETAIL_PAY.has_point(point):
				pay_bill(bill_detail)
				bill_detail = -1
			elif not DETAIL_RECT.has_point(point):
				bill_detail = -1
			Sound.play("page", 1.2, 0.7) # 收起/切换也带一点纸声
			queue_redraw()
			return
		if bill_open: # 账本摊开着：点纸放大，点外面收起（转盘这时已收起，不再派发点击）
			if LEDGER_RECT.has_point(point):
				var idx := ledger_index_at(point)
				if idx >= 0:
					bill_detail = idx
					Sound.play("page", 1.1, 0.8) # 放大一张账单
			else:
				bill_open = false
				Sound.play("page", 1.25, 0.7) # 收账本：音调略高一点，区分"开/合"
			queue_redraw()
			return
		if phase == "day_end" and DAY_END_PAY_RECT.has_point(point):
			start_bill_review() # 依次弹出未还账单警示（可逐张支付或暂缓）
			return
		if phase == "day_end" and DAY_END_SHOP_RECT.has_point(point):
			# 收工画面的「商店」和顶栏入口一致：进新商店（ShopLayer），不再是旧的道具商店。
			var shop_layer := get_node_or_null("ShopLayer")
			if shop_layer != null and shop_layer.has_method("toggle_panel"):
				shop_layer.call("toggle_panel")
			Sound.play("click")
			sync_cursor()
			queue_redraw()
			return
		if phase == "day_end" and DAY_END_SKILL_RECT.has_point(point):
			shop_open = true
			Sound.play("click")
			sync_cursor()
			queue_redraw()
			return
		if phase == "day_end" and DAY_END_NEXT_RECT.has_point(point):
			start_next_day()
			return
		if RESET_RECT.has_point(point):
			Sound.play("click")
			reset_game()
		elif phase == "card":
			if card_type == "reward" and card_offers.size() == 3:
				if card_ui.cards_ready(card_pop): # 卡片翻到正面之后才认点击
					var picked := false
					for i in range(UPGRADE_CARD_RECTS.size()):
						if card_ui.choice_rect(UPGRADE_CARD_RECTS[i], i, card_pop).has_point(point):
							Sound.play("click")
							apply_card(i)
							picked = true
							break
					if not picked:
						Sound.play("click", 0.85, 0.3) # 点在牌外
				else:
					Sound.play("click", 0.85, 0.3) # 牌还没翻完
			elif CONTINUE_RECT.has_point(point) or CARD_RECT.has_point(point):
				Sound.play("click")
				apply_card()
			else:
				Sound.play("click", 0.85, 0.3) # 点在弹卡空白处
		elif phase == "challenge":
			if card_type == "collect":
				click_collect(point) # 摆钱凑整：点哪张路子就选哪张
			else:
				escape.handle_click(point) # 逃跑场面：点上下半屏换道 / 跳过演出
		elif phase == "finished" or phase == "bankrupt":
			if LEGACY_SHOP_RECT.has_point(point): # 结算后正好清点家底：顺手逛逛技能树
				Sound.play("click")
				shop_open = true
				queue_redraw()
			elif CONTINUE_RECT.has_point(point):
				Sound.play("click")
				reset_game()
			else:
				Sound.play("click", 0.85, 0.3)
		elif phase == "day_end":
			Sound.play("click", 0.85, 0.3) # 收工画面点空白：给一声轻响
			return # 日终选择期间不挥锤
		else: # playing：桌边那枚硬币的按钮在前面已经处理过，这里就只剩挥锤了
			if wheel != null and wheel.handle_click(point): # 抽奖按钮：点到了就不挥锤
				queue_redraw()
				return
			# 不立刻砸：先记下“按住了”，松手那一刻才落锤。按住越久砸得越重。
			# 同时锁下这一刻瞄准的猪：按住的几百毫秒里它会走开，但"我要砸它"的意图没变。
			charging = true
			charge_t = 0.0
			charge_pig = pig_index(strike_target(point + AIM_OFFSET)) # 按下那一刻瞄的是准心处的猪

func end_round_exhausted() -> void:
	# 体力见底后进入当日结算。
	stamina = 0.0
	end_reason = "exhausted"
	phase = "day_end"
	day_end_elapsed = 0.0
	charging = false
	pending_strike = {}
	charge_pig = -1
	Sound.play("round_end")


func _refresh_daily_pigs() -> void:
	for i in range(pigs.size()):
		var old := pigs[i]
		if bool(old.get("wheel_gold", false)):
			continue
		var kind := pick_pig_type()
		var hp := pig_max_hp(kind)
		pigs[i] = {
			"position": old.position, "type": kind, "hp": hp, "max_hp": hp,
			"respawn": 0.0, "flash": 0.0, "hop": 0.0, "seed": old.seed,
			"hop_phase": randf() * TAU, "left": true,
			"velocity": random_pig_velocity(kind)
		}
		note_pig_type(kind)
		if use_3d and i < pig3d.size():
			pig3d[i].apply_type(kind)


func start_next_day() -> void:
	if phase != "day_end":
		return
	phase = "playing"
	settings["stamina_max"] = float(settings["stamina_max"]) + deferred_grip_bonus
	deferred_grip_bonus = 0.0
	stamina = float(settings.get("stamina_max", 100))
	day_start_broken = broken
	day_start_hits = hits
	day_start_paid_count = paid_count
	day_start_pig_income = pig_income_total
	day_start_earned_total = earned_total
	day_end_elapsed = 0.0
	stamina_flash = 0.0
	combo_count = 0
	combo_timer = 0.0
	cooldown = 0.0
	charging = false
	pending_strike = {}
	# 进入新的一天后处理到期账单；逾期账单仍有现有的催收/滞纳逻辑。
	swing_queue.clear()
	swing = 0.0
	_refresh_daily_pigs()
	advance_calendar(true)
	Sound.play("click")
	queue_redraw()


## 转盘 buff 的当前倍率。速度同时作用于小猪移动与重生倒计时；得分与卡片双倍相互独立
func wheel_speed_mul() -> float:
	return 1.0 if wheel == null else wheel.pig_speed_multiplier()

func wheel_score_mul() -> float:
	return 1.0 if wheel == null else wheel.score_multiplier()

## 转盘「直还账单」：免费清掉最便宜的 count 张
func pay_bills_free(count: int) -> int:
	var paid := 0
	for i in range(count):
		if bills.is_empty():
			break
		clear_cheapest_bill()
		paid += 1
	if paid > 0:
		popups.append({"position": Vector2(640, 300), "life": 1.6,
			"text": "转盘偿还了 " + str(paid) + " 张账单", "color": Color("#8fd0a8")})
		Sound.play("cash", 0.85)
	finish_campaign_if_clear()
	return paid

## 转盘「金猪降临」：临时加 count 只金色小猪（一锤 +¥200，到期没被砸中自动消失）
func spawn_wheel_gold_pigs(count: int) -> void:
	var t: Dictionary = wheel.gold_pig_type()
	for i in range(count):
		pigs.append({
			"position": _pick_gold_spawn_pos(),
			"type": t.duplicate(), "hp": 1, "max_hp": 1, "respawn": 9999.0,
			"flash": 0.0, "hop": 0.0, "seed": randf() * TAU,
			"hop_phase": randf() * TAU, "left": randf() < 0.5,
			"velocity": random_pig_velocity(t),
			"wheel_gold": true, "gold_squash": 0.0, "gold_life": wheel.GOLD_PIG_LIFE,
		})
		if use_3d:
			var vp := Pig3D.new()
			add_child(vp)
			pig3d.append(vp)
			vp.apply_type(t)
	popups.append({"position": Vector2(640, 300), "life": 1.6,
		"text": "粉猪降临！每只 +¥200", "color": Color("#ffd76a")})
	Sound.play("crit")

## 给金猪挑个落脚处：多采几个候选点，留一个离现有猪群最远的，避免叠在一起
func _pick_gold_spawn_pos() -> Vector2:
	var area := PIG_BOUNDS.grow(-30.0)
	var best := Vector2(area.position.x + area.size.x * randf(),
		area.position.y + area.size.y * randf())
	var best_dist := -1.0
	for i in range(14):
		var cand := Vector2(area.position.x + area.size.x * randf(),
			area.position.y + area.size.y * randf())
		var nearest := 9999.0
		for p in pigs:
			if int(p.hp) > 0:
				nearest = minf(nearest, cand.distance_to(p.position))
		if nearest > best_dist:
			best_dist = nearest
			best = cand
	return best

## 移除一只猪（转盘金猪专用）：pigs 与 pig3d 按下标一一对应，必须同步删
func despawn_pig(index: int) -> void:
	if index < 0 or index >= pigs.size():
		return
	pigs.remove_at(index)
	if index < pig3d.size():
		var vp: Pig3D = pig3d[index]
		pig3d.remove_at(index)
		if is_instance_valid(vp):
			vp.queue_free()

## 转盘金猪的结算：固定 +¥200（不吃卡片/连击/暴击加成），压扁回弹之后由转盘层引爆金币特效
func _resolve_wheel_gold_hit(pig: Dictionary) -> void:
	pig.hp = 0
	pig.respawn = 9999.0 # 不让普通重生逻辑捡走；转盘层在压扁动画结束后移除
	pig.gold_squash = 0.34
	var gain := 200
	score += gain
	pig_income_total += gain
	spawn_balance_coin_flight(pig.position, gain)
	if gain > best_gain:
		best_gain = gain # 转盘金猪往往就是本局之最
	shake = maxf(shake, float(settings.get("shake_duration", 0.12)))
	popups.append({"position": pig.position + Vector2(0, -55), "life": 0.9,
		"text": "+¥" + str(gain), "color": Color("#ffd76a")})
	Sound.play_break(String(pig.type.get("id", "piggy")), 1.1) # 转盘粉猪碎了也要有碎裂声
	Sound.play("coin_land", 1.2, 0.55)
	Sound.play("pop", 0.85)

## 金猪的自发光光晕：两圈呼吸金晕 + 四颗环绕小星，画在猪身后
func _draw_gold_aura(pig: Dictionary) -> void:
	var s := pig_size() / PIG3D_SIZE
	var pulse := 0.5 + 0.5 * sin(elapsed * 5.0 + float(pig.seed))
	var c: Vector2 = pig.position
	draw_circle(c, 64.0 * s * (1.06 + 0.08 * pulse), Color(1.0, 0.82, 0.3, 0.10 + 0.08 * pulse))
	draw_circle(c, 52.0 * s * (1.03 + 0.06 * pulse), Color(1.0, 0.88, 0.45, 0.10 + 0.10 * pulse))
	for i in range(4):
		var a := elapsed * 1.9 + float(i) * TAU / 4.0 + float(pig.seed)
		draw_circle(c + Vector2(cos(a), sin(a)) * 56.0 * s, 2.6 * s,
			Color(1.0, 0.95, 0.62, 0.35 + 0.45 * pulse))

## 金猪被砸中瞬间的压扁回弹：前半程压扁（横宽竖窄），后半程弹回原状
func _gold_squash_scale(pig: Dictionary) -> Vector2:
	var t: float = float(pig.get("gold_squash", 0.0))
	if t <= 0.0:
		return Vector2.ONE
	var p := clampf(1.0 - t / 0.34, 0.0, 1.0)
	var k := sin(p * PI) # 0 → 1 → 0
	return Vector2(1.0 + 0.38 * k, 1.0 - 0.42 * k)

# Match the visible sprite position, including its walking bounce and hit hop.
## 这只猪"看起来"在哪：判定中心跟视觉走（贴图偏移 / 走路弹跳 / 受击跳动 / 被砸闪白）。
## 差这几 px，玩家瞄准的是猪肚子，砸到的却是猪头顶上方那块桌子。
func pig_visual_center(pig: Dictionary) -> Vector2:
	var center: Vector2 = pig.position
	var k := pig_scale(pig.type) * pig_size() / PIG3D_SIZE
	if use_3d:
		center += PIG3D_OFFSET
	if pig.hop > 0.0:
		center.y -= sin(pig.hop / 0.24 * PI) * 26 * k
	return center

## 一只猪的判定椭圆半轴（像素，横向 / 纵向）。
## 判定、松手瞄准修正、输入缓冲三处都走这一个公式 —— 各写一遍迟早会对不上。
func pig_hit_extents(pig: Dictionary) -> Vector2:
	var k := pig_scale(pig.type) * pig_size() / PIG3D_SIZE * hammer_reach_multiplier
	return Vector2(84.0, 64.0) * k + Vector2(10, 10)

## 落点相对这只猪的"归一化距离"：<=1 就是在它身上，越小说明瞄得越正。
func _record_fracture_origin(pig: Dictionary, point: Vector2) -> void:
	if pig.hp >= pig.max_hp:
		var offset := (point - pig_visual_center(pig)) / pig_hit_extents(pig)
		pig["crack_origin"] = offset.limit_length(1.0) * 0.56

func hit_offset(point: Vector2, pig: Dictionary) -> float:
	var d: Vector2 = point - pig_visual_center(pig)
	return (d / pig_hit_extents(pig)).length()

## 这只猪在 pigs 里的下标（按引用找，不按内容比 —— 猪的数据会长得一样）
func pig_index(pig: Dictionary) -> int:
	if pig.is_empty():
		return -1
	for i in range(pigs.size()):
		if is_same(pigs[i], pig):
			return i
	return -1

func strike_target(point: Vector2) -> Dictionary:
	var target: Dictionary = {}
	var best := INF
	for pig in pigs:
		if pig.hp <= 0:
			continue
		var distance := hit_offset(point, pig)
		if distance <= 1.0 and distance < best:
			best = distance
			target = pig
	return target

func _refresh_stamina_decay() -> void:
	settings["stamina_decay_per_second"] = base_stamina_decay * (1.0 - 0.05 * legacy_level("caffeine"))

func swing_stamina_cost() -> float:
	return build.cost(self) # 卡片2.0：稳手学徒减耗 / 过载引擎加耗 / 狂战士暴走七折

func skill_lucky_gain(gain: int) -> int:
	if gain > 0 and randf() < 0.04 * legacy_level("fortune"):
		return gain + maxi(1, roundi(float(gain) * 0.5))
	return gain


## 立即结算的一锤：校验 → 起手 → 当帧就砸下去。
## 测试、冷却补锤、命运金币这类"要它马上生效"的入口走这里；
## 玩家的点击走 schedule_strike()（先举锤，锤子落地才结算）。
func strike(point: Vector2, power := 1.0) -> void:
	if not _can_swing():
		return
	# 命运金币这一锤必须绕过冷却队列：赌局 ready 期间整局走表被 update_gamble 冻结，
	# cooldown 永远不归零，塞进 pending_strike 就等于把这一锤永远挂起 —— 这就是
	# "金币卡住敲不动"的根因（_confirm_gamble_bet 清冷却只保住了上桌后的第一锤）。
	var fate := gamble_state == "ready" and gamble_t >= GAMBLE_ROLL_TIME \
			and _fate_coin_hit(point)
	if cooldown > 0.0 and not fate:
		_buffer_strike(point, power)
		return
	var cost := swing_stamina_cost()
	if stamina < cost:
		_stamina_short(point)
		return
	_begin_swing(point, power)
	_resolve_strike(point, power)


## 玩家点击走这里：这一锤先排队，锤子举起来再砸下去，落地那一帧（SWING_CONTACT 秒后）才结算命中。
## 冷却里按下的照旧进缓冲（pending_strike），不静默丢点击。
func schedule_strike(point: Vector2, power := 1.0) -> void:
	if not _can_swing():
		return
	if cooldown > 0.0:
		_buffer_strike(point, power)
		return
	var cost := swing_stamina_cost()
	if stamina < cost:
		_stamina_short(point)
		return
	# 命运金币有自己的落地计时（GAMBLE_STRIKE_TIME / GAMBLE_IMPACT_AT），
	# 起手就当帧开演，不然还要再等一次 SWING_CONTACT 才砸到金币上。
	if gamble_state == "ready" and gamble_t >= GAMBLE_ROLL_TIME \
			and point.distance_to(COIN_SLOT.get_center()) <= HAMMER_FACE_RADIUS:
		_begin_swing(point, power)
		start_gamble()
		return
	var idx := pig_index(strike_target(point))
	_begin_swing(point, power)
	var contact_t := SWING_CONTACT # 落地时刻固定：换锤只改冷却，不改下落速度
	swing_queue.append({"t": contact_t, "point": point, "power": power, "pig": idx})
	if idx >= 0 and idx < pigs.size():
		# 被瞄上的猪吓僵在原点：举锤这零点几秒里定住不动，等着挨锤。
		# 不冻住的话快猪早就窜出锤头范围，"看见它在那却砸不到"比慢一点更难受。
		pigs[idx]["frozen_t"] = contact_t + 0.05


func _can_swing() -> bool:
	return phase == "playing" and not build.panel_open and stun_t <= 0.0


## 自动落锤：原作手感 —— 锤子自己按节奏一锤一锤落下来，玩家只负责移动鼠标瞄准。
## 按住左键蓄重锤时让位（蓄力是可选加码）；鼠标停在界面按钮上不落，免得白扣体力；
## 瞄在命运金币上也不落 —— 砸金币开赌局得是玩家主动点的选择。
func _auto_swing_wanted() -> bool:
	if phase != "playing" or intro_open or swing > 0.0 or cooldown > 0.0:
		return false
	if charging or not swing_queue.is_empty() or stun_t > 0.0 or build.panel_open:
		return false
	if gamble_state in ["bet", "strike", "flip", "result"]: # 下注/翻币/结算动画期间不敲
		return false
	var mouse := get_global_mouse_position()
	if not get_viewport().get_visible_rect().has_point(mouse):
		return false # 鼠标飘到窗口外（切出去/点别的窗口）：别在背后一直空砸烧体力
	if ui_hover_at(mouse):
		return false
	if gamble_state == "ready" and gamble_t >= GAMBLE_ROLL_TIME \
			and (hammer_position + AIM_OFFSET).distance_to(COIN_SLOT.get_center()) <= HAMMER_FACE_RADIUS:
		return false
	return true


## 冷却缓冲：把"冷却里按下的那一锤"记下来，等冷却结束由 fire_pending_strike 补上。
func _buffer_strike(point: Vector2, power: float) -> void:
	var buffer := float(settings.get("strike_buffer", 0.3))
	if buffer > 0.0 and pending_t <= 0.0:
		pending_strike = {"point": point, "power": power, "pig": pig_index(strike_target(point))}
		pending_t = buffer


func _stamina_short(point: Vector2) -> void:
	stamina_flash = 0.4
	popups.append({"position": point + Vector2(-30, -40), "life": 0.7, "text": "体力不足"})
	end_round_exhausted()


## 起手：锤子定位到命中点、开始播整个挥锤动作、扣冷却与体力。
func _begin_swing(point: Vector2, power: float) -> void:
	# 挥锤本身不出声：只有真正砸到猪的那一刻才有声音（空挥/落锤风声全部去掉）
	hammer_position = point - AIM_OFFSET # 锤子原点跟着鼠标走，圆头压在命中点上（见 draw_hammer）
	swing_duration = SWING_TIME # 所有锤子同一套挥锤下落节奏
	swing = swing_duration
	cooldown = (swing_duration + build.cooldown(self) * (1.0 - 0.04 * legacy_level("wrist")) * (1.0 - 0.06 * legacy_level("rhythm") if combo_count >= 3 else 1.0)) * hammer_cooldown_mul() # 动作结束后进入冷却，升级缩短间隔；手持锤子的倍率整体生效（玩具锤连敲更快）
	stamina -= swing_stamina_cost()


## 锤子落地：这一刻才算打中。落点取此刻锤头圆头压着的位置（举锤期间玩家挪了鼠标就跟着挪）；
## 当时被瞄上的猪只要还在锤头附近就砸它 —— 它被吓僵在原地，本来就该挨这一锤。
func _land_swing(entry: Dictionary) -> void:
	if phase != "playing" or build.panel_open:
		return
	var point: Vector2 = hammer_position + AIM_OFFSET
	var idx := int(entry.get("pig", -1))
	if idx >= 0 and idx < pigs.size():
		var pig: Dictionary = pigs[idx]
		if float(pig.hp) > 0.0 and float(pig.respawn) <= 0.0 and hit_offset(point, pig) <= 2.0:
			point = pig_visual_center(pig)
	_resolve_strike(point, float(entry.get("power", 1.0)))


## 一锤真正砸下去的结算（伤害 / 金币 / 音效 / 顿帧）。
func _resolve_strike(point: Vector2, power: float) -> void:
	# 命运金币判定：point 就是锤头圆头的落点（接触帧圆头正压在这里），直接拿它比金币中心。
	# 判定范围与锤头圆头视觉半径一致，圆头压到金币上就命中，不再另算鼠标偏移或用大半径兜底。
	if gamble_state == "ready" and gamble_t >= GAMBLE_ROLL_TIME \
			and point.distance_to(COIN_SLOT.get_center()) <= HAMMER_FACE_RADIUS:
		start_gamble() # 特殊金币是可砸目标：正常扣体力并播放真实挥锤动作
		return
	if shop != null and shop.current_hammer_id == "gravity": # 重力锤：蓄力越久伤害与范围越大，落地硬直
		_gravity_strike(point)
		if wheel != null:
			wheel.on_landed_hit()
		return
	var landed := false # 有没有打到东西：空挥要有和命中完全不同的声音
	var target := strike_target(point)
	var hammer_id: String = shop.current_hammer_id if shop != null else "iron"
	var hammer_dmg: float = shop.hammer_base_damage() if shop != null else 1.0
	if hammer_id == "magnet":
		# 磁吸锤：先把范围内的猪吸到落点，伤害按吸附前的距离递减
		var pull_r: float = shop.pull_radius()
		var fall: float = shop.falloff_min()
		for pig in pigs:
			if pig.hp <= 0 or float(pig.respawn) > 0.0:
				continue
			var d: float = pig.position.distance_to(point)
			if d <= pull_r:
				pig["magnet_scale"] = lerpf(1.0, fall, d / pull_r)
				pig.position = point
	for pig in pigs:
		var hit_this: bool = pig == target and not target.is_empty()
		if hammer_id == "magnet" and pig.hp > 0 and float(pig.respawn) <= 0.0 and pig.has("magnet_scale"):
			hit_this = true # 磁吸锤：范围里吸附过的猪全部结算
		if hit_this:
			hits += 1
			pig.flash = 0.14
			pig.hop = 0.24 # 受击跳动
			if combo_timer > 0.0:
				combo_count += 1
			else:
				combo_count = 1
			combo_timer = float(settings.get("combo_window", 1.5)) + 0.2 * legacy_level("combo_window")
			var hit_damage := 1 + hammer_damage_bonus
			if hit_offset(point, pig) <= 0.4:
				hit_damage += legacy_level("aim")
			if power >= 1.30:
				hit_damage += 1 + legacy_level("heavy") # 蓄满的重锤多打一血：这是它值得慢半秒的理由
			if hammer_damage_bonus > 0 and combo_count >= 3:
				hit_damage += 1 # 重锤 + 连击：連击热度达到 3 后再加一伤害
			if light_hammer_off:
				# 断臂求生：轻锤完全出不了伤害，想砸碎任何东西都必须蓄满。
				# 连击照样计数（你确实打中了），只是这一下不疼。
				hit_damage = int(round(float(hit_damage) * heavy_hammer_multiplier)) if power >= 1.30 else 0
			if hit_damage > 0: # 断臂求生的零伤锤不吃卡片增伤
				build.progress("berserker", self) # 狂战士训练：每命中一次记一次成长
				hit_damage += build.damage_bonus() + build.consume_focus(self) # 暴走 +1 / 校准锤蓄伤
				stamina = minf(float(settings.get("stamina_max", 100)), stamina + float(settings.get("stamina_hit_refund", 1.0)) + 0.5 * legacy_level("breath")) # 打准了喘口气：命中回一点体力
			if combo_count == 5:
				build.progress("steadiness", self) # 稳手学徒：五连击计成长
			var lucky_crit: bool = build.roll_critical() # 幸运马蹄铁的独立暴击：伤害翻倍（与本地连击暴击相互独立）
			if lucky_crit and hit_damage > 0:
				hit_damage *= 2
				Sound.play("crit")
			build.critical_reward(lucky_crit, self)
			_record_fracture_origin(pig, point)
			pig.hp -= float(hit_damage) * hammer_dmg * float(pig.get("magnet_scale", 1.0))
			if hammer_id == "dual" and pig.hp > 0.0: # 连打锤：紧接第二下，共用同一次冷却
				hits += 1
				pig.hp -= float(hit_damage) * hammer_dmg
				if pig.hp > 0.0:
					Sound.play("crack", 1.1, 0.6) # 打碎了就让下面的碎裂声接管，不再叠敲击声
			if hammer_id == "shock" and hit_damage > 0:
				_shock_chain(pig, point, float(hit_damage)) # 电击锤：命中即放电，自动连锁附近小猪
			if hammer_id == "golden" and hit_damage > 0:
				_golden_strike_fx(point) # 黄金锤：单体白金爆闪 + 金色冲击波，不做连锁
			if hammer_id == "toy" and hit_damage > 0:
				_toy_strike_fx(point) # 玩具锤：快放大的白色冲击圈 + 少量白色碎屑
			if hit_damage <= 0:
				# 断臂求生：打中了却没掉血，必须给一句反馈，否则玩家会以为判定坏了
				popups.append({"position": point + Vector2(-30, -58), "life": 0.55,
					"text": "轻锤无效", "color": Color("#9a8f80"), "size": 18})
			impact_position = point
			impact_timer = 0.18
			impact_broken = pig.hp <= 0
			if hit_damage > 0:
				_guide_observe_hit(pig, impact_broken) # 卡点观测：这只高血猪敲了几次、砸碎没有
			if impact_broken:
				Sound.play("ceramic", randf_range(0.9, 1.1), 0.45)
			# 三把技能锤的打击反馈要一眼分得开：玩具锤轻、电击锤略强、黄金锤最重。
			var impact_shake := 0.22 # 普通锤基准震动：0.065 → 0.22
			if hammer_id == "toy":
				impact_shake = 0.12
			elif hammer_id == "shock":
				impact_shake = 0.26
			elif hammer_id == "golden":
				impact_shake = 0.42
			shake = maxf(shake, impact_shake)
			# 顿帧：黄金锤额外多压 0.05 秒，砸下去那一下更"沉"
			var impact_stop := float(settings.get("hit_stop_hit", 0.06))
			if hammer_id == "golden":
				impact_stop += 0.05
			hit_stop = maxf(hit_stop, impact_stop) # 顿帧：不管碎没碎，手感都在
			if not impact_broken:
				Sound.play("pop", 0.9, 0.35) # 没碎才有敲击闷响；碎了由下面的材质碎裂声接管
				spawn_hit_shards(point, String(pig.type.get("id", "piggy"))) # 没碎的猪也撒陶瓷碎屑，命中不留白
			if bool(pig.get("wheel_gold", false)) and pig.hp <= 0: # 转盘金猪走专属结算：一锤 +¥200，压扁回弹后爆金币
				landed = true
				_resolve_wheel_gold_hit(pig)
				break
			if stamina_cost_reduction > 0.0 and combo_bonus_per_hit > 0 and hits % 4 == 0:
				stamina = minf(float(settings.get("stamina_max", 100)), stamina + 8.0) # 轻柄 + 连击卡：每四击回复体力
			if combo_count > combo_max:
				combo_max = combo_count
			if combo_count == int(settings.get("combo_threshold_fever", 5)):
				Sound.play("crit") # 连击刚到狂热线：一声上行琶音，手心发烫
			# 连击音高走五声音阶（1/2/b3/3/5/6/8 度），越敲越像上行旋律
			var _pent: Array[float] = [1.0, 1.122, 1.26, 1.335, 1.5, 1.682, 1.888, 2.0]
			var _crack_pitch := 0.85 * _pent[clampi(combo_count - 1, 0, _pent.size() - 1)]
			if pig.hp > 0.0:
				# 只对"没敲碎的猪"播敲击声；下面碎裂分支会播材质碎裂声，两个一起响会糊成一团
				Sound.play("crack", _crack_pitch)
			landed = true
			if pig.hp <= 0:
				pig.respawn = float(settings.respawn_seconds)
				shake = maxf(shake, float(settings.get("shake_duration", 0.12))) # 不压低刚设好的锤子专属震动
				var kind: String = String(pig.type.get("id", "piggy"))
				var gain := roll_pig_gain(pig.type) # 按概率档位随机掉落：贵猪更容易开出大额
				var drop_coins := pig_coin_count(pig.type, gain) # 金额越大这一档撒的币越多
				var crit := false # 这一锤有没有暴击：只放大正收益，绝不放大黑猪的亏损
				if gain > 0:
					# 玻璃猎人：点名的猪种翻倍、其余打折 —— 这一局你要盯着某一类猪砸。
					var type_mul := float(type_value_bonus.get(kind, type_value_penalty))
					# 猪种等级：这种猪砸得越多越值钱（跨局保留）
					gain = roundi(float(gain) * earnings_multiplier * (1.0 if kind == "piggy" else power) * type_mul * build.income_multiplier() * pig_level_mul(kind))
					if combo_count > 1:
						gain += (combo_count - 1) * combo_bonus_per_hit
						gain += (combo_count - 1) * legacy_level("combo_income")
						if earnings_multiplier > 1.0:
							gain += (combo_count - 1) * 2 # 贪婪 + 连击：连击层数继续放大收益
				if combo_count >= int(settings.get("combo_threshold_fever", 5)):
					for i in range(3): # 狂热：再撒两把，手气正旺的时候满桌是钱
						spawn_particles(pig.position, kind, gain)
				if gain < 0:
					# 催债猪：碎了要倒贴。双倍卡只放大收益、不放大损失（"收益翻倍"，不是"损失翻倍"），
					# 而且不该因为一锤失误就直接破产 —— 最多白干一场。
					score = maxi(1, score + gain)
				else:
					if double_timer > 0.0:
						gain *= 2
					# 初始粉猪只给基础掉落，获得暴击属性后才开放额外收益。
					var allow_crit := kind != "piggy" or legacy_level("ring") > 0 or run_crit_bonus > 0.0 or (combo_count >= 5 and legacy_level("precision") > 0)
					crit = allow_crit and roll_crit(combo_count)
					if crit:
						gain *= 2 # 暴击和三连以上叠加时能滚出很高的数字，这正是"手气来了"的时刻
					gain = roundi(float(gain) * wheel_score_mul()) # 转盘得分×2：与卡片双倍相互独立，可叠乘
					gain += build.direct_break_bonus(self) # 碎瓷回收：每三只普通击碎返钱（同时累计破罐工匠进度）
					if shop != null:
						gain = roundi(float(gain) * shop.score_mul()) # 筛金算筹：技能激活期间的收益倍率
						if shop.kill_bonus_mul() > 1.0: # 神秘盲盒：接下来三次击碎额外倍率
							gain = roundi(float(gain) * shop.kill_bonus_mul())
							shop.consume_kill()
					if gain > 0:
						gain += 2 * legacy_level("salvage")
						gain = skill_lucky_gain(gain)
					score += gain
					pig_income_total += maxi(0, gain)
					if gain > best_gain:
						best_gain = gain # 结算高光：本局最豪的一锤
					if gain > 0:
						spawn_balance_coin_flight(pig.position, gain, drop_coins)
				broken += 1
				build.progress("hunter", self) # 猎猪执照：击碎计数成长
				if add_pig_xp(kind):
					pig_level_up_popup(kind, pig.position)
				spawn_particles(pig.position, kind, gain)
				var pcolor := Color("#ffe092")
				# 任何一只猪碎掉都必须有碎裂声（暴击/催债猪这几条支路之前漏了，才出现"有些猪没有碎裂声"）
				if kind == "gold":
					Sound.play_break(kind, 0.82) # 大，闷：金猪走金属余振
				elif kind == "mini":
					Sound.play_break(kind, 1.35) # 小，脆
				else:
					Sound.play_break(kind) # 粉猪陶片 / 木纹猪木屑 / 波点瓷片，各是各的声音
				if gain < 0:
					pcolor = Color("#e06c5c")
					Sound.play("stamp", 1.0, 0.95)
					Sound.play("tails", 1.0, 0.45) # 下坠音：这不是好事
				elif crit:
					pcolor = Color("#ffd76a")
					# 暴击的"重量"要从三个通道同时给：屏幕抖得更狠、顿帧更长、音更高、字更大
					shake = maxf(shake, float(settings.get("shake_duration", 0.12)) * 1.9)
					hit_stop = maxf(hit_stop, float(settings.get("hit_stop_crit", 0.15)))
					Sound.play("coin_land", 1.5, 0.95)
					Sound.play("pop", 1.55)
				else:
					if kind == "gold":
						pcolor = Color("#ffd76a")
						Sound.play("coin_land", 1.0, 0.55) # 金属余韵：一听就知道是大钱
					elif kind == "mini":
						Sound.play("cash", 1.2, 0.4)
					else:
						Sound.play("cash", 1.0, 0.5) # 碎裂的闷响之后再给一声"叮"：钱到账了
				var pop_text: String = ("+¥" + str(gain) if gain > 0 else "-¥" + str(-gain))
				if crit:
					pop_text = "暴击 " + pop_text
				popups.append({"position": pig.position + Vector2(0, -55), "life": 1.15 if crit else 0.9,
					"text": pop_text, "color": pcolor, "size": 38 if crit else 28})
				pig_broken.emit(gain)
			build.after_hit(pig, point, self) # 卡片2.0：重锤爆破 / 连锁破碎的波次伤害（击杀走 settle_card_break）
			break
	if wheel != null: # 转盘机会的连击计数：砸中 +1，漏砸（挥空）清零
		if landed:
			wheel.on_landed_hit()
		else:
			wheel.on_missed_swing()
	if not landed: # 挥空不出声：只有砸到猪才有声音
		build.register_miss(self) # 卡片2.0：校准锤上膛 / 破罐保险计次
		stamina = maxf(0.0, stamina - float(settings.get("stamina_miss_extra", 0.0)))
		stamina = minf(float(settings.get("stamina_max", 100)), stamina + minf(swing_stamina_cost(), 0.25 * legacy_level("steady")))
		if power >= 1.30:
			# 重锤砸在桌面上：手会震。轻锤打偏不罚（那是正常瞄偏），
			# 重锤打偏才罚 —— 这样"蓄力"才是个真正的决定。
			stamina = maxf(0.0, stamina - 2.0)
			shake = maxf(shake, 0.2)
			popups.append({"position": point + Vector2(-30, -70), "life": 0.9,
				"text": "砸空了", "color": Color("#d08f7a"), "size": 20})

## 重力锤：按下时按蓄力比例结算，伤害/范围递增，落地后自身短暂硬直。
## 只砸一个落点范围，不挑猪种 —— 范围越大越容易顺手把旁边的猪也带走。
func _gravity_strike(point: Vector2 = Vector2.INF) -> void:
	if shop == null:
		return
	if point == Vector2.INF: # 不传落点时用当前锤头位置：自动测试直接调这个入口
		point = hammer_position
	charge_time = maxf(0.05, float(shop.current_hammer().get("charge_time", 1.0)))
	var ratio := clampf(charge_t / charge_time, 0.0, 1.0)
	if ratio <= 0.0 and not charging:
		ratio = 0.55 # 自动落锤没法按住蓄力（松手那一下 charge_t 也已清零）：给个中档，别让重力锤只剩最小伤害
	var dmg := lerpf(float(shop.current_hammer().get("damage_min", 1.0)), \
		float(shop.current_hammer().get("damage_max", 3.0)), ratio)
	var radius: float = 84.0 * lerpf(1.0, float(shop.current_hammer().get("radius_max", 1.6)), ratio)
	var landed := false
	for pig in pigs:
		if pig.hp <= 0 or float(pig.respawn) > 0.0:
			continue
		if pig.position.distance_to(point) <= radius:
			_record_fracture_origin(pig, point)
			pig.hp -= dmg
			pig.flash = 0.14
			pig.hop = 0.24
			landed = true
			if pig.hp <= 0:
				settle_card_break(pig, false)
	if landed:
		impact_position = point
		impact_timer = 0.2
		shake = maxf(shake, 0.22)
		hit_stop = maxf(hit_stop, 0.07)
		Sound.play("pop", 0.7, 0.9) # 只有砸到猪才出声，重力锤砸空保持安静
	stun_t = float(shop.current_hammer().get("stun", 0.45))
	charge_t = 0.0
	queue_redraw()


## 卡片2.0 的连锁/爆破击杀结算：与 strike 主结算同一套入账规则，
## 但不带蓄力倍率与猪种修正（连锁伤害本身就不挑猪种）。
func settle_card_break(pig: Dictionary, secondary: bool) -> void:
	if pig.hp > 0 or float(pig.respawn) > 0.0:
		return
	pig.respawn = float(settings.respawn_seconds)
	shake = float(settings.get("shake_duration", 0.12))
	var kind: String = String(pig.type.get("id", "piggy"))
	var gain := roll_pig_gain(pig.type) # 连锁击碎同样按档位随机掉落
	var drop_coins := pig_coin_count(pig.type, gain)
	if gain > 0:
		gain = roundi(float(gain) * earnings_multiplier * build.income_multiplier() * pig_level_mul(kind))
		if secondary:
			gain += build.secondary_reward(self)
		if combo_count > 1:
			gain += (combo_count - 1) * combo_bonus_per_hit
			gain += (combo_count - 1) * legacy_level("combo_income")
			if earnings_multiplier > 1.0:
				gain += (combo_count - 1) * 2 # 贪婪 + 连击：连击层数继续放大收益
	if combo_count >= int(settings.get("combo_threshold_fever", 5)):
		for i in range(3): # 狂热：再撒两把，手气正旺的时候满桌是钱
			spawn_particles(pig.position, kind, gain)
	if gain < 0:
		# 催债猪：碎了要倒贴，但最多白干一场，不许一锤失误直接破产
		score = maxi(1, score + gain)
	else:
		if double_timer > 0.0:
			gain *= 2
		gain = roundi(float(gain) * wheel_score_mul()) # 转盘得分×2与卡片加成独立叠乘
		if shop != null:
			gain = roundi(float(gain) * shop.score_mul())
		if gain > 0:
			gain += 2 * legacy_level("salvage")
			gain = skill_lucky_gain(gain)
		score += gain
		if gain > 0:
			pig_income_total += gain
			spawn_balance_coin_flight(pig.position, gain, drop_coins)
	broken += 1
	if add_pig_xp(kind):
		pig_level_up_popup(kind, pig.position)
	if tutorial_step == 2: # 新手引导：第一只猪碎了，收尾横幅展示入账金额
		tutorial_step = 3
		tutorial_t = 0.0
		tutorial_gain = gain
	build.progress("hunter", self) # 连锁击碎同样计入猎猪执照
	spawn_particles(pig.position, kind, gain)
	var pcolor := Color("#ffe092")
	if gain < 0:
		pcolor = Color("#e06c5c")
		Sound.play_break(kind) # 催债猪连锁碎同样要碎裂声
		Sound.play("stamp", 1.0, 0.95)
		Sound.play("tails", 1.0, 0.45) # 下坠音：这不是好事
	else:
		if kind == "gold":
			pcolor = Color("#ffd76a")
			Sound.play_break(kind, 0.82) # 大，闷
			Sound.play("coin_land", 1.0, 0.55) # 金属余韵：一听就知道是大钱
		elif kind == "mini":
			Sound.play_break(kind, 1.35) # 小，脆
			Sound.play("cash", 1.2, 0.4)
		else:
			Sound.play_break(kind) # 连锁碎也按材质分音，不然一波连锁听着像同一只猪
			Sound.play("cash", 1.0, 0.5) # 碎裂的闷响之后再给一声"叮"：钱到账了
	popups.append({"position": pig.position + Vector2(0, -55), "life": 0.9,
		"text": ("+¥" + str(gain) if gain > 0 else "-¥" + str(-gain)), "color": pcolor})
	pig_broken.emit(gain)


## 电击锤的自动连锁：主目标结算后立刻放电，命中点 2.5 米内最多 4 只小猪各吃 60% 普通锤伤害。
## 不额外消耗体力、不需要按键；击碎的连锁目标走 settle_card_break 统一入账。
func _shock_chain(source: Dictionary, point: Vector2, base_damage: float) -> void:
	# 主目标也被电流覆盖：电弧从它身上窜出去，整只小猪一起短暂闪蓝
	if not source.is_empty():
		source["zap_t"] = SHOCK_FX_LIFE
		source["zap_color"] = SHOCK_ZAP_TINT
	# 击中点那团蓝光闪电：光球 + 向外窜的短电弧，和连锁弧一起消失
	shock_fx.append({"from": point, "to": point, "life": SHOCK_FX_LIFE,
		"seed": randf() * 100.0, "origin": true})
	var candidates: Array = []
	for pig in pigs:
		if pig == source or pig.hp <= 0.0 or float(pig.respawn) > 0.0:
			continue
		var d: float = Vector2(pig.position).distance_to(point)
		if d <= SHOCK_CHAIN_RADIUS:
			candidates.append({"pig": pig, "d": d})
	candidates.sort_custom(func(a, b): return float(a.d) < float(b.d))
	for entry in candidates.slice(0, SHOCK_CHAIN_MAX):
		var pig: Dictionary = entry.pig
		shock_fx.append({
			"from": point,
			"to": Vector2(pig.position),
			"life": SHOCK_FX_LIFE,
			"seed": randf() * 100.0,
		})
		_record_fracture_origin(pig, point)
		pig.hp -= base_damage * SHOCK_CHAIN_DAMAGE_MUL
		pig.flash = 0.14
		pig.hop = 0.24
		pig["zap_t"] = SHOCK_FX_LIFE # 被电流波及：整只小猪短暂闪蓝
		pig["zap_color"] = SHOCK_ZAP_TINT
		if pig.hp <= 0.0:
			settle_card_break(pig, true)


## 电击锤的蓝白电弧：主目标 → 每只被连锁的小猪，两层折线（外圈辉光 + 白芯）。
## 折线抖动由每条弧自己的 seed 决定，不在 _draw 里取随机数，避免打乱玩法随机序列。
func draw_shock_fx() -> void:
	for arc in shock_fx:
		var k := clampf(float(arc.get("life", 0.0)) / SHOCK_FX_LIFE, 0.0, 1.0)
		if bool(arc.get("origin", false)):
			# 击中点的一团蓝光：由内到外三层光球 + 向外窜的短电弧，和连锁弧同寿命
			var center: Vector2 = arc.get("from", Vector2.ZERO)
			var seed_o: float = float(arc.get("seed", 0.0))
			draw_circle(center, 34.0 * k + 12.0, Color(0.3, 0.6, 1.0, 0.35 * k))
			draw_circle(center, 18.0 * k + 7.0, Color(0.7, 0.9, 1.0, 0.6 * k))
			draw_circle(center, 9.0 * k + 3.0, Color(1.0, 1.0, 1.0, 0.85 * k))
			for i in range(6):
				var angle := TAU * float(i) / 6.0 + seed_o
				var dir := Vector2.RIGHT.rotated(angle)
				var side := dir.orthogonal()
				var reach := (18.0 + 26.0 * k) \
					* (0.7 + 0.6 * fposmod(sin(seed_o + float(i) * 7.31) * 43758.5453, 1.0))
				var bolt := PackedVector2Array([
					center + dir * 6.0,
					center + dir * reach * 0.5 + side * (reach * 0.25),
					center + dir * reach,
				])
				draw_polyline(bolt, Color(0.5, 0.8, 1.0, 0.8 * k), 3.0, true)
				draw_polyline(bolt, Color(0.95, 0.99, 1.0, 0.9 * k), 1.2, true)
			continue
		var from: Vector2 = arc.get("from", Vector2.ZERO)
		var to: Vector2 = arc.get("to", Vector2.ZERO)
		var seed_v: float = float(arc.get("seed", 0.0))
		var points := PackedVector2Array()
		var segments := 8
		var normal := (to - from).normalized().orthogonal()
		points.append(from)
		for i in range(1, segments):
			var t := float(i) / float(segments)
			var jitter := (fposmod(sin(seed_v + float(i) * 12.9898) * 43758.5453, 1.0) - 0.5) * 26.0
			points.append(from.lerp(to, t) + normal * jitter)
		points.append(to)
		draw_circle(from, 10.0 + 8.0 * k, Color(0.6, 0.88, 1.0, 0.4 * k))
		draw_polyline(points, Color(0.45, 0.78, 1.0, 0.75 * k), 7.0, true)
		draw_polyline(points, Color(0.92, 0.97, 1.0, 0.95 * k), 2.5, true)
		draw_circle(to, 6.0 + 5.0 * k, Color(0.55, 0.85, 1.0, 0.5 * k))


## 黄金锤命中时生成一条特效记录：一圈向外飞散的金色火星，随记录一起在 0.6 秒内衰减。
func _golden_strike_fx(point: Vector2) -> void:
	var sparks: Array = []
	for i in range(16):
		var angle := TAU * float(i) / 16.0 + randf_range(-0.18, 0.18)
		var speed := randf_range(120.0, 270.0)
		var life := randf_range(0.24, 0.5)
		sparks.append({
			"pos": point,
			"vel": Vector2.RIGHT.rotated(angle) * speed,
			"life": life,
			"max_life": life,
			"size": randf_range(1.6, 3.2),
		})
	golden_fx.append({"point": point, "t": 0.0, "sparks": sparks})


## 黄金锤的命中特效，两层：0.2 秒核心爆闪（白芯 + 金色外圈），
## 0.6 秒双层金色冲击波圆环带火星外飞；地面再铺一层压扁的金色光晕强调砸地重量。
func draw_golden_fx() -> void:
	for fx in golden_fx:
		var point: Vector2 = fx.get("point", Vector2.ZERO)
		var t := float(fx.get("t", 0.0))
		var prog := clampf(t / GOLDEN_WAVE_TIME, 0.0, 1.0)
		# 地面金色光晕：压扁成椭圆、随冲击波一起淡出，像光砸进了桌面
		draw_set_transform(point, 0.0, Vector2(1.0, 0.42))
		draw_circle(Vector2.ZERO, 132.0 * (0.4 + 0.6 * prog), Color(1.0, 0.78, 0.32, 0.30 * (1.0 - prog)))
		draw_set_transform(Vector2.ZERO)
		# 两层金色冲击波圆环：第二层晚 0.12 秒起跑，叠出向外推开的层次
		for i in range(2):
			var shift := 0.0 if i == 0 else 0.12
			var rp := clampf((t - shift) / (GOLDEN_WAVE_TIME - shift), 0.0, 1.0)
			if rp <= 0.0:
				continue
			var radius := lerpf(12.0, 124.0 if i == 0 else 96.0, rp)
			var alpha := (1.0 - rp) * (0.9 if i == 0 else 0.62)
			draw_arc(point, radius, 0.0, TAU, 40, Color(1.0, 0.84, 0.42, alpha), lerpf(6.0, 1.5, rp), true)
		# 核心白金爆闪：黄金锤的爆闪明显比玩具锤大一圈，中心纯白
		if t < GOLDEN_FLASH_TIME:
			var k := 1.0 - t / GOLDEN_FLASH_TIME
			draw_circle(point, 62.0 * k, Color(1.0, 0.85, 0.45, 0.5 * k))
			draw_circle(point, 32.0 * k, Color(1.0, 1.0, 0.96, 0.95 * k))
		# 细碎火星：短线段拖尾，越飞越淡
		for spark in fx["sparks"]:
			var life := float(spark.get("life", 0.0))
			if life <= 0.0:
				continue
			var pos: Vector2 = spark.get("pos", point)
			var vel: Vector2 = spark.get("vel", Vector2.ZERO)
			var a := clampf(life / float(spark.get("max_life", 0.4)), 0.0, 1.0)
			var tail := pos - vel.normalized() * (6.0 + 10.0 * a)
			draw_line(tail, pos, Color(1.0, 0.82, 0.35, a), float(spark.get("size", 2.0)) * 1.4, true)


## 玩具锤命中：轻快短促的白光反馈，记录在 0.35 秒内自动衰减销毁。
func _toy_strike_fx(point: Vector2) -> void:
	var shards: Array = []
	for i in range(6):
		var angle := TAU * float(i) / 6.0 + randf_range(-0.3, 0.3)
		var speed := randf_range(90.0, 170.0)
		var life := randf_range(0.18, 0.3)
		shards.append({
			"pos": point,
			"vel": Vector2.RIGHT.rotated(angle) * speed,
			"life": life,
			"max_life": life,
			"size": randf_range(2.0, 3.5),
			"spin": randf() * TAU,
		})
	toy_fx.append({"point": point, "t": 0.0, "shards": shards})


## 玩具锤的白色冲击圈：半径只扩到 52px（远小于黄金锤的 124px），两层白光 + 少量白色碎屑。
func draw_toy_fx() -> void:
	for fx in toy_fx:
		var point: Vector2 = fx.get("point", Vector2.ZERO)
		var t := float(fx.get("t", 0.0))
		var p := clampf(t / TOY_FX_LIFE, 0.0, 1.0)
		var radius := lerpf(6.0, 52.0, p)
		draw_arc(point, radius, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.88 * (1.0 - p)), lerpf(4.0, 1.0, p), true)
		draw_arc(point, radius * 0.62, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.45 * (1.0 - p)), 1.0, true)
		for shard in fx["shards"]:
			var life := float(shard.get("life", 0.0))
			if life <= 0.0:
				continue
			var pos: Vector2 = shard.get("pos", point)
			var a := clampf(life / float(shard.get("max_life", 0.25)), 0.0, 1.0)
			var size := float(shard.get("size", 2.5))
			draw_set_transform(pos, float(shard.get("spin", 0.0)), Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-size, -size * 0.5), Vector2(size, -size * 0.7), Vector2(size * 0.6, size)
			]), Color(1.0, 1.0, 1.0, 0.9 * a))
			draw_set_transform(Vector2.ZERO)


## 补上冷却期间按下、还没落下去的那一锤。
## 优先砸回玩家当时瞄准的那一只：它可能已经走了几步，但"我要砸它"这个意图没变；
## 那一只正好碎了/消失了，才退回原来的落点。
func fire_pending_strike() -> void:
	if pending_strike.is_empty():
		return
	var p: Dictionary = pending_strike
	pending_strike = {}
	pending_t = 0.0
	var idx := int(p.get("pig", -1))
	var power := float(p.get("power", 1.0))
	# 排队期间体力先见底了：这一锤直接作废，不能替玩家把这一局结束掉
	if stamina < swing_stamina_cost():
		return
	if idx >= 0 and idx < pigs.size() and int(pigs[idx].hp) > 0:
		schedule_strike(pig_visual_center(pigs[idx]), power)
	else:
		schedule_strike(p.get("point", Vector2.ZERO), power)

## 松手落锤的瞄准修正：按下那一刻瞄的是哪只猪，松手时只要它还在锤头附近，就砸它现在的位置。
## 按住的几百毫秒里猪自己走开，不该算玩家失手 —— 那是"锤子不准"里最冤的一种。
## 真跑远了（超出 2 倍判定范围）才按落点算：它是跑了，不是你手抖。
func strike_release(point: Vector2, power: float) -> void:
	var idx := charge_pig
	charge_pig = -1
	# 与 strike() 内一致：point 就是锤头圆头落点，圆头压到金币上（半径=圆头大小）才算命中。
	if gamble_state == "ready" and gamble_t >= GAMBLE_ROLL_TIME \
			and _fate_coin_hit(point):
		# 金币是玩家拿锤头去对的"大目标"，判定必须认锤头（光标）位置，
		# 不能只认猪的瞄准点（光标 + AIM_OFFSET）—— 否则判定圈偏到金币右上 56px，
		# 点金币左半边/下半边全部落空，看起来就是"卡住敲不动"。
		strike(COIN_SLOT.get_center(), power) # 命中点钉在币心：锤子落在金币上，不落在空气上
		return
	if idx >= 0 and idx < pigs.size() and int(pigs[idx].hp) > 0 \
			and hit_offset(point, pigs[idx]) <= 2.0:
		schedule_strike(pig_visual_center(pigs[idx]), power)
	else:
		schedule_strike(point, power)

## 暴击：连击越高越容易出，封顶 30%。只放大正收益（调用处保证）。
func crit_chance(combo: int) -> float:
	var base := float(settings.get("crit_base_chance", 0.06)) + 0.015 * legacy_level("ring") + run_crit_bonus
	if combo >= 5:
		base += 0.03 * legacy_level("precision")
	var per := float(settings.get("crit_per_combo", 0.015))
	var cap := float(settings.get("crit_max_chance", 0.30))
	return minf(cap, maxf(0.0, base + float(maxi(0, combo - 1)) * per))

func roll_crit(combo: int) -> bool:
	return randf() < crit_chance(combo)

func open_card() -> void:
	# 记住从哪个阶段抽的卡：游玩中还款选完卡回 playing，收工画面核对还账选完卡回 day_end，
	# 不会因为提前还了一张账就把收工画面顶掉、把当天重新开局。
	card_return_phase = phase if phase in ["playing", "day_end"] else "playing"
	card_type = "reward"
	card_offers.clear()
	card_offers = make_card_offers()
	card_pop = 0.0
	card_flip_sfx = 0
	bill_open = false
	bill_detail = -1
	phase = "card"
	Sound.play("card", 1.15) # 奖励卡弹出：气泡弹出音（Mixkit 变体）比纸牌摩擦更"跳"
	Sound.play("page", 1.3, 0.5) # 底下垫一点风扫，弹出更有舞台感
	card_opened.emit()

func is_challenge(t: String) -> bool:
	return t == "collect" or t == "dodge"

func roll_card() -> String:
	# 弹出的牌统一是构筑选择；小游戏留在独立入口，不再打断敲猪节奏。
	return "reward"

func make_card_offers() -> Array[Dictionary]:
	var pool: Array[Dictionary] = [
		{"id":"light", "name":"轻型锤柄", "desc":"每次挥锤少消耗 0.5 点体力", "icon":"↯", "color":"#66c0f4"},
		{"id":"reach", "name":"宽面锤头", "desc":"命中范围扩大 12%", "icon":"⌖", "color":"#75c7b2"},
		{"id":"swift", "name":"顺手轴承", "desc":"挥锤间隔缩短 0.025 秒", "icon":"➤", "color":"#9ec9ff"},
		{"id":"greed", "name":"贪婪本能", "desc":"敲碎小猪收益 +20%", "icon":"¥", "color":"#a4d007"},
		{"id":"stamina", "name":"体力强化", "desc":"本局体力上限 +12，恢复 12 点体力", "icon":"♥", "color":"#f472b6"}
	]
	pool = build.prepare_pool(pool, game_day >= 5)
	var offers: Array[Dictionary] = []
	while offers.size() < 3 and not pool.is_empty():
		var idx := randi() % pool.size()
		offers.append(pool.pop_at(idx))
	return offers


func double_pig_population() -> void:
	if pig_population_doubled or pigs.is_empty():
		return
	var original_count := pigs.size()
	var doubled_count := original_count * 2
	# 加一整桌新猪，再把全体缩小并重排成密集网格，避免 48 只挤在原来的 24 个点上。
	for i in range(original_count):
		var t := pick_pig_type()
		var hp := pig_max_hp(t)
		pigs.append({
			"position": Vector2.ZERO,
			"type": t, "hp": hp, "max_hp": hp, "respawn": 0.0,
			"flash": 0.0, "hop": 0.0, "seed": float(doubled_count + i),
			"hop_phase": randf() * TAU,
			"left": true,
			"velocity": random_pig_velocity(t)
		})
		note_pig_type(t)
		if use_3d:
			var vp := Pig3D.new()
			add_child(vp)
			pig3d.append(vp)
			vp.apply_type(t)
	pig_size_multiplier = 0.68
	var cols := ceili(sqrt(float(doubled_count) * PIG_BOUNDS.size.x / PIG_BOUNDS.size.y))
	var rows := ceili(float(doubled_count) / float(cols))
	for i in range(doubled_count):
		var row := int(i / cols)
		var col := i % cols
		var row_start := row * cols
		var row_items := mini(cols, doubled_count - row_start)
		var centered_col := float(col) + float(cols - row_items) * 0.5
		var pig: Dictionary = pigs[i]
		pig.position = Vector2(
			PIG_BOUNDS.position.x + (centered_col + 0.5) * PIG_BOUNDS.size.x / float(cols),
			PIG_BOUNDS.position.y + (float(row) + 0.5) * PIG_BOUNDS.size.y / float(rows))
	pig_population_doubled = true
	popups.append({"position": Vector2(640, 300), "life": 1.8, "text": "猪群翻倍！" + str(original_count) + " → " + str(doubled_count) + " 只"})
	Sound.play("coin_land", 1.0, 0.9)
	queue_redraw()


func apply_card(choice := -1) -> void:
	if phase != "card":
		return
	Sound.play("card_select", 1.0, 0.75)
	if card_type == "reward" and card_offers.size() == 3:
		if choice < 0 or choice >= card_offers.size():
			choice = 0
		var offer: Dictionary = card_offers[choice]
		card_ui.remember(offer)
		build.acquire(String(offer.id), self) # 卡片2.0：进化/代价/任务卡的等级与一次性效果在 build 里记账
		match String(offer.id):
			"damage":
				hammer_damage_bonus += 1
			"lucky":
				run_crit_bonus += 0.03
			"heavy":
				pass # 重锤改造已进化化，加成由 acquire 按等级结算
			"light":
				stamina_cost_reduction += 0.5
			"reach":
				hammer_reach_multiplier += 0.12
			"swift":
				hammer_cooldown_reduction += 0.025
			"greed":
				earnings_multiplier *= 1.2
			"combo":
				combo_bonus_per_hit += 1
			"stamina":
				settings["stamina_max"] = float(settings.get("stamina_max", 100)) + 12.0
				stamina = minf(float(settings["stamina_max"]), stamina + 12.0)
			"coffee":
				stamina_regen_bonus += 0.15
			"double":
				double_timer = maxf(double_timer, float(settings.get("double_duration", 15.0)))
			"herd":
				double_pig_population()
			"cash":
				score += int(settings.get("reward_card_amount", 20))
				Sound.play("cash")
			"allin":
				# 体力上限砍到六成，收益直接 ×1.8：一局能挥的锤数变少，但每一锤都值钱得多。
				stamina_max_multiplier *= 0.6
				settings["stamina_max"] = maxi(20, int(round(float(settings.get("stamina_max", 100)) * 0.6)))
				stamina = minf(stamina, float(settings.get("stamina_max", 20)))
				earnings_multiplier *= 1.8
			"glasshunter":
				# 从这一刻起，桌上只有玻璃猪值得砸。别的猪照砸不误，只是不值钱。
				type_value_bonus = {"glass": 3.0}
				type_value_penalty = 0.7
			"onehand":
				light_hammer_off = true
				heavy_hammer_multiplier = 2.0
			"overdraft":
				var debt_amount := int(settings.get("overdraft_bill", 150))
				score += int(settings.get("overdraft_cash", 200))
				bills.append({"name": "信用卡透支", "amount": debt_amount,
					"no": "OD" + str(game_day), "due": format_game_date(game_day + 3), "due_day": game_day + 3})
				bills_fx.sync(bills)
				sort_bills()
				Sound.play("cash")
			"miser":
				pay_greed_per_pay += 0.05
		build.note_pick(offer) # 本局构筑条：点亮这张卡所属分支，基础卡也记进 C 面板
		popups.append({"position": Vector2(640, 420), "life": 1.5, "text": String(offer.name) + " 已生效"})
		card_offers.clear()
		_return_from_card()
		return
	if card_type == "reward":
		var amount := int(settings.reward_card_amount)
		score += amount
		Sound.play("cash")
		popups.append({"position": Vector2(640, 420), "life": 1.4, "text": "+¥" + str(amount)})
		_return_from_card()
	elif card_type == "double":
		double_timer = float(settings.double_duration)
		popups.append({"position": Vector2(640, 420), "life": 1.4, "text": "双倍 ×2 激活"})
		phase = "playing"
	else:
		start_challenge()


## 选完奖励卡后回到来的地方（playing 或 day_end）；若是在收工画面核对账单中途还清了一张，
## 继续把剩下的未还账单依次警示完，而不是直接跳回桌面开打。
func _return_from_card() -> void:
	phase = card_return_phase
	card_return_phase = "playing"
	if phase == "day_end" and bill_review_active and bill_review_index() < 0:
		_advance_bill_review() # 刚才那张已结清，接着弹剩下的未还账单
	finish_campaign_if_clear()

## 催收效果挂在没还的房租上：房东催收告示牌用它判断"还有没有账要催"。
func _collection_bill_tag() -> String:
	for bill in bills:
		if String(bill.get("effect_id", "")) == "collection" and BillManagerScript.is_special(bill):
			return String(BillManagerScript.tag_of(bill))
	return ""


## 以下考核函数已从正常流程摘除：账单到期只发通知，房东上门只警告。
## 保留实现仅供既有测试直接调用，游戏里不会再排凑钱或躲债小游戏。
func start_bill_challenge() -> void:
	if pending_challenge.is_empty():
		return
	challenge_bill_tag = String(pending_challenge.get("tag", ""))
	var kind := String(pending_challenge.get("kind", "collect"))
	collection_mode = bool(pending_challenge.get("collection", false))
	pending_challenge = {}
	challenge_warn_t = 0.0 # 开考即消费掉预告
	card_type = kind
	# 记住是哪张账单在催：玩家的第一反应一定是"谁到期了、多少钱"
	challenge_label = ""
	for bill in bills:
		if String(BillManagerScript.tag_of(bill)) == challenge_bill_tag:
			challenge_label = String(bill.name) + " ¥" + str(int(bill.amount))
			break
	start_challenge()
	Sound.play("stamp", 0.9)


## 按编号清掉一张账单（考核成功时用）：它带出来的利息单、滞纳单也一起作废。
func clear_bill_by_tag(tag: String) -> bool:
	if tag.is_empty():
		return false
	for i in range(bills.size()):
		if String(BillManagerScript.tag_of(bills[i])) != tag:
			continue
		bills.remove_at(i)
		for j in range(bills.size() - 1, -1, -1): # 倒着删，免得删完后面的下标全乱
			if String(bills[j].get("source", "")) == tag:
				bills.remove_at(j)
		paid_count += 1
		bills_fx.sync(bills)
		sort_bills()
		clamp_bill_page()
		return true
	return false


func start_challenge() -> void:
	phase = "challenge"
	bill_timer = bill_time
	sync_cursor() # 凑钱关要点桌面上的路子卡、躲债关是鼠标跟手，两种都留着系统箭头
	if card_type == "collect":
		collected = 0
		collect_round = 1
		collect_rounds = maxi(1, int(settings.get("collect_rounds", 4)))
		collect_debt = 0
		collect_pain = 0.0
		coins.clear()
		collect_deal() # 直接摊牌：第一轮的三张路子就在桌上
	else:
		coins.clear() # 上一个凑钱关剩下的钱不许带进躲债关：舞台干净地开演
		dodgers.clear()
		dodger_spawn_timer = 0.0
		dodge_lives = int(settings.dodge_lives)
		invincible_timer = 0.0
		escape.start() # 夺门而出：开场演出后进入双车道跑酷

func finish_challenge(success: bool) -> void:
	challenge_rest_t = float(bill_data.get("challenge_rest_seconds", 6.0)) # 喘息几秒：别背靠背连考，也别刚打完就突袭下一张
	coins.clear()
	collect_cards.clear()
	collect_pick_t = 0.0
	collect_picked = -1
	dodgers.clear()
	var bound_tag := challenge_bill_tag
	challenge_bill_tag = ""
	challenge_label = ""
	if collection_mode: # 房东上门：赢了是"拖延"（房租延期，债务还在），输了当场逾期 —— 躲债不是免单
		collection_mode = false
		var rent: Dictionary = {}
		for b in bills:
			if String(BillManagerScript.tag_of(b)) == bound_tag:
				rent = b
				break
		if success:
			var delay := int(bills_fx.number("collection", "dodge_delay_days", 2))
			if not rent.is_empty():
				rent["due_day"] = maxi(int(rent.get("due_day", game_day)), game_day) + delay
				if bool(rent.get("overdue", false)):
					rent.erase("overdue_since") # 摘掉逾期章，连同已挂的滞纳金一起作废
					_remove_bill_late_fee(BillManagerScript.tag_of(rent))
				rent["overdue"] = false
				rent["due"] = format_game_date(int(rent["due_day"]))
			popups.append({"position": Vector2(640, 420), "life": 1.6,
				"text": "房东被甩掉了 · 房租延期 " + str(delay) + " 天"})
			Sound.play("cash", 1.05)
		else:
			var drain := float(bills_fx.number("collection", "dodge_fail_stamina", 25))
			stamina = maxf(6.0, stamina - drain) # 留一口气：被堵住也不至于直接倒下
			stamina_flash = 0.6
			if not rent.is_empty():
				rent["overdue"] = true # 上门没躲掉：房租当场逾期
			popups.append({"position": Vector2(640, 420), "life": 1.6, "text": "被房东堵住了 · 房租当场逾期"})
			Sound.play("stamp", 0.7)
		phase = "playing"
		collected = 0
		bill_timer = 0.0
		bills_fx.sync(bills)
		sort_bills()
		return
	if success:
		var reward := int(settings.bill_reward)
		score += reward
		# 绑定了账单（到期催缴）：赢的是这张账的免单；没绑定（老式考核）就清最便宜的一张。
		var bill_cleared := clear_bill_by_tag(bound_tag)
		if not bill_cleared:
			bill_cleared = clear_cheapest_bill()
		popups.append({"position": Vector2(640, 420), "life": 1.4, "text": "付清 +¥" + str(reward)})
		Sound.play("cash", 1.05)
		# 考核通过的免单属于挑战结算，不是玩家主动支付；卡牌奖励只由 pay_bill() 触发。
		phase = "playing"
	else:
		score -= bill_amount
		add_interest_bills() # 信用卡：每张没还的卡追加一笔利息（只此一处，不会重复计）
		# 到期催缴考砸了：这张账单当场正式逾期 —— 走统一的逾期规则（当场挂上 1 倍本金的滞纳金，双倍），
		# 日历不再额外补一刀；没有绑定账单的老式考核才另开一张考核滞纳单。
		var bound_overdue := false
		if not bound_tag.is_empty():
			for i in range(bills.size()):
				if String(BillManagerScript.tag_of(bills[i])) == bound_tag:
					mark_bill_overdue(bills[i])
					bound_overdue = true
					break
		if not bound_overdue:
			add_overdue_bill()
		else:
			bills_fx.sync(bills)
			sort_bills()
		Sound.play("stamp") # 盖章：一记实心闷击，比任何一行提示都直接
		if score <= 0:
			score = 0
			phase = "bankrupt"
			settlement_elapsed = 0.0
			award_meta_progress()
			Sound.play("lose")
		else:
			popups.append({"position": Vector2(640, 420), "life": 1.4, "text": "逾期 -¥" + str(bill_amount)})
			phase = "playing"
	collected = 0
	bill_timer = 0.0
	if success:
		finish_campaign_if_clear()

## ---------------------------------------------------------------- 摆钱凑整
## 凑钱关的核心问题不是"手快"，而是"这笔钱你打算从哪儿抠出来"。
## 桌上摊三张路子（稳 / 中 / 猛）：每张给一笔钱，代价也当场记上 ——
## 力气（砸猪的本钱）、或者一张新账（把窟窿挪到以后还）。
## 轮次有限、每轮还带倒计时：犹豫本身也是代价（这一轮就白过了）。

## 三张卡在屏幕上的位置：居中横排，从左到右危险度递增（玩家第二次就认得版式）。
func collect_card_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var n := collect_cards.size()
	if n <= 0:
		return out
	var total := COLLECT_CARD_SIZE.x * float(n) + COLLECT_CARD_GAP * float(n - 1)
	var x0 := 640.0 - total * 0.5
	for i in range(n):
		out.append(Rect2(x0 + float(i) * (COLLECT_CARD_SIZE.x + COLLECT_CARD_GAP),
			COLLECT_CARD_Y, COLLECT_CARD_SIZE.x, COLLECT_CARD_SIZE.y))
	return out

## 卡面金额按账单大小等比缩放：¥50 的单子和 ¥200 的单子，走的是同一套价目表。
func collect_gain(card: Dictionary) -> int:
	var base := float(card.get("gain", 10.0))
	return maxi(3, int(round(base * float(bill_amount) / 50.0)))

## "你现在必须付多少"：剩余轮次平摊下来，这一轮至少得进多少 —— 用于保证牌面不坑人。
func collect_need_now() -> int:
	var left := maxi(1, collect_rounds - collect_round + 1)
	return int(ceil(float(bill_amount - collected) / float(left)))

func collect_round_seconds() -> float:
	return maxf(3.0, float(settings.get("collect_round_seconds", 12.0)))

## 发牌：稳/中/猛各一张（顺序固定 = 玩家一眼看懂风险梯度）。
## 兜底规则：这一轮至少有一张"够用"的卡。否则玩家再会算也凑不够，
## 那就不叫决策、叫抽卡 —— 凑钱关的乐趣必须是"选"，不能是"运气"。
func collect_deal() -> void:
	collect_cards.clear()
	collect_picked = -1
	collect_pick_t = 0.0
	bill_timer = collect_round_seconds()
	var buckets := {1: [], 2: [], 3: []}
	var raw_pool: Variant = settings.get("collect_cards", [])
	if raw_pool is Array:
		for raw in raw_pool:
			if raw is Dictionary:
				var t := int(raw.get("tier", 2))
				if buckets.has(t):
					buckets[t].append(raw)
	for t in [1, 2, 3]:
		var pool: Array = buckets[t]
		if pool.is_empty():
			continue
		collect_cards.append(Dictionary(pool[randi() % pool.size()]).duplicate(true))
	if collect_cards.is_empty():
		return
	var need := collect_need_now()
	var best := 0
	for i in range(collect_cards.size()):
		if collect_gain(collect_cards[i]) > collect_gain(collect_cards[best]):
			best = i
	if collect_gain(collect_cards[best]) < need:
		# 反算回基准值（gain 会按账单大小缩放），让这张卡的实付金额刚好够
		collect_cards[best]["gain"] = float(need) * 50.0 / float(maxi(1, bill_amount))

## 选一张：钱进袋 → 代价立刻生效 → 停顿半秒（卡抬起来、飘字）→ 结算/发下一轮。
func collect_pick(index: int) -> void:
	if collect_pick_t > 0.0 or collect_picked >= 0:
		return
	if index < 0 or index >= collect_cards.size():
		return
	var card: Dictionary = collect_cards[index]
	var gain := collect_gain(card)
	collected += gain
	collect_picked = index
	collect_pick_t = 0.55
	var rect: Rect2 = collect_card_rects()[index]
	popups.append({"position": rect.get_center() + Vector2(0, -18), "life": 1.0, "text": "+¥" + str(gain)})
	Sound.play("cash", 1.0 + 0.04 * float(mini(collect_round, 4)), 0.6)
	var cost_text := collect_apply_cost(card)
	if cost_text != "":
		popups.append({"position": rect.get_center() + Vector2(0, 26), "life": 1.3, "text": cost_text})
	Sound.play("click", 0.9)

## 代价结算。返回飘字用的说明（空字符串 = 这张卡没代价）。
func collect_apply_cost(card: Dictionary) -> String:
	var kind := String(card.get("cost", "none"))
	if kind == "stamina":
		var drain := float(card.get("cost_value", 0.0))
		stamina = maxf(6.0, stamina - drain) # 留一口气：凑钱把自己凑晕就没意思了
		stamina_flash = 0.6
		collect_pain += drain
		return "力气 -" + str(int(drain))
	if kind == "bill":
		var amount := maxi(5, int(round(float(bill_amount) * float(card.get("cost_ratio", 0.4)))))
		bills.append({"name": String(card.get("debt_name", "欠条")), "amount": amount,
			"id": "iou", "no": str(9000 + randi() % 900),
			"due": format_game_date(game_day + 2), "due_day": game_day + 2})
		collect_debt += 1
		sort_bills()
		bills_fx.sync(bills)
		return "多一张 ¥" + str(amount) + " 的账"
	return ""

## 一轮走完：够了就兑现，轮次用尽还不齐就逾期，否则发下一轮。
func collect_advance() -> void:
	collect_pick_t = 0.0
	if collected >= bill_amount:
		finish_challenge(true)
		return
	if collect_round >= collect_rounds:
		finish_challenge(false)
		return
	collect_round += 1
	collect_deal()

func update_collect(delta: float) -> void:
	if collect_pick_t > 0.0: # 结算停顿：卡抬起来、飘字飞出去，这半秒不接受新点击
		collect_pick_t -= delta
		if collect_pick_t <= 0.0:
			collect_advance()
		return
	bill_timer -= delta
	if bill_timer <= 0.0: # 房东在门外砸门：你犹豫的这几秒，路子全凉了
		bill_timer = 0.0
		popups.append({"position": Vector2(640, 500), "life": 1.4, "text": "犹豫太久 · 这一轮白过"})
		Sound.play("stamp", 0.7)
		collect_pick_t = 0.45

## 点击：落在哪张卡上就选哪张。卡外的点击什么都不做（凑钱关没有"挥空"这回事）。
func click_collect(point: Vector2) -> void:
	if collect_pick_t > 0.0:
		return
	var rects := collect_card_rects()
	for i in range(rects.size()):
		if rects[i].has_point(point):
			collect_pick(i)
			return
	Sound.play("click", 0.85, 0.3) # 点在卡外：轻响一声表示点到了空处，不是没反应

## 每种猪碎出来的东西不一样：粉猪是粉色瓷片、木纹猪是细长木屑、波点猪是带斑点的奶白瓷片。
## 颜色直接读 pig_types 配置（改猪的颜色，碎片会跟着变）；老 id 保留兼容色。
func _shard_palette(kind: String) -> Dictionary:
	var base := Color("#f4b3b0")
	var dot := Color("#d9666b")
	var edge := Color("#fff2e2")
	var style := "ceramic"
	for t in settings.get("pig_types", []):
		if String(t.get("id", "")) == kind:
			base = Color(String(t.get("color", "#f2999b")))
			dot = Color(String(t.get("accent", "#d9666b")))
			break
	match kind:
		"wood":
			style = "wood"
			edge = Color("#d0a46d") # 木屑断口别用瓷片那种亮白，压成干木头色
		"dots":
			style = "dots"
			edge = Color("#ffffff")
		"gold":
			base = Color("#d9a94e")
			edge = Color("#fff0b6")
		"mini", "glass", "stripe":
			base = Color("#a8e0ef")
		"debt":
			base = Color("#e0503f")
		"fat":
			base = Color("#c9743f")
	return {"color": base, "edge": edge, "dot": dot, "style": style}


## 随机生成一块碎片轮廓：每块形状都不一样 —— 原来所有碎片共用一个斜切四边形，太假。
func _make_shard_shape(style := "ceramic") -> PackedVector2Array:
	if style == "wood":
		return _make_wood_shard()
	var n := randi_range(4, 6) if style == "dots" else randi_range(3, 6)
	var base := randf_range(9.0, 12.5) if style == "dots" else randf_range(8.0, 11.5)
	var pts := PackedVector2Array()
	for i in range(n):
		var ang := TAU * float(i) / float(n) + randf_range(-0.28, 0.28)
		var r := base * randf_range(0.5, 1.2)
		pts.append(Vector2(cos(ang), sin(ang)) * r)
	return pts


## 木纹猪碎的是细长木屑，不是瓷片：两端尖、中间宽、带一点点歪斜。
func _make_wood_shard() -> PackedVector2Array:
	var length := randf_range(18.0, 30.0)
	var width := randf_range(5.0, 9.0)
	return PackedVector2Array([
		Vector2(-length * 0.5, -width * 0.5 + randf_range(-0.8, 0.8)),
		Vector2(length * randf_range(0.05, 0.25), -width * randf_range(0.3, 0.6)),
		Vector2(length * 0.5, -width * 0.5 + randf_range(-0.8, 0.8)),
		Vector2(length * randf_range(0.25, 0.5), width * 0.5 + randf_range(-0.8, 0.8)),
		Vector2(-length * randf_range(0.35, 0.5), width * randf_range(0.2, 0.5)),
	])


## 波点瓷片上的斑点：从重心往顶点插值，保证落在碎片内部（不会飘在瓷片外）。
func _make_shard_dots(shape: PackedVector2Array) -> Array:
	var dots: Array = []
	if shape.is_empty():
		return dots
	var c := Vector2.ZERO
	for v in shape:
		c += v
	c /= float(shape.size())
	for i in range(randi_range(1, 3)):
		var v: Vector2 = shape[randi_range(0, shape.size() - 1)]
		dots.append({"pos": c.lerp(v, randf_range(0.25, 0.62)), "r": randf_range(2.0, 3.4)})
	return dots


## 生成一块碎片的完整绘制数据：轮廓、明暗、材质类型和斑点都由猪种决定。
func _make_shard_data(kind: String) -> Dictionary:
	var palette := _shard_palette(kind)
	var style := String(palette["style"])
	var shape := _make_shard_shape(style)
	var data := {"shape": shape, "shade": randf_range(0.82, 1.12), "shard_style": style,
		"shard_color": palette["color"], "shard_edge": palette["edge"], "shard_dot": palette["dot"]}
	if style == "dots":
		data["dots"] = _make_shard_dots(shape)
	return data


## 存钱罐碎了：里面攒的钱撒出来，罐子的陶片四溅。
## 金币数量跟着面额走（金猪一把钱，青猪叮当两声），陶片数量固定 —— 一眼就知道这一锤值不值。
func spawn_particles(center: Vector2, kind := "", value := 0) -> void:
	var coins: int = int(settings.get("burst_coin_base", 5)) + int(clampi(value, 0, 40) / int(settings.get("burst_coin_per", 6)))
	coins = mini(coins, int(settings.get("burst_coin_max", 10)))
	if kind == "piggy":
		coins = 0 # 粉猪的硬币只由入账动画生成，碎片特效不重复撒币。
	# 用错开的桌面深度模拟前后散落，靠桌沿时把整个落点范围往桌内挪。
	var coin_depth_span := 100.0
	var coin_depth_start := clampf(center.y - 28.0, DESK_RECT.position.y + 20.0,
		DESK_RECT.end.y - 20.0 - coin_depth_span)
	for i in range(coins + int(settings.get("burst_shards", 8))):
		if particles.size() >= MAX_PARTICLES: # 狂热时一秒连碎好几只，别让金币堆到掉帧
			break # 逐个判断：一批就是十几个，整批判断能从 65 一口气冲过 70
		var is_coin := i < coins
		# 金币飞得比陶片更远更飘（轻、会弹），陶片是闷着往下掉的
		var speed := randf_range(380.0, 680.0) if is_coin else randf_range(130.0, 290.0)
		var vx: float
		var vy: float
		var spawn_at := center
		var ground_y := center.y
		if is_coin:
			# 撒币向四周发散：整圈随机水平方向 + 向上抛起（不再一出来就掉桌面），
			# 飞得远、滞空久，落地后再弹几下散开，像存钱罐被砸碎后钱从罐里崩出来。
			var ang := randf() * TAU
			var spd := speed * randf_range(0.8, 1.12)
			vx = cos(ang) * spd
			vy = -spd * randf_range(0.22, 0.48) * 0.88 # 向上抛：滞空更久，翻转动作看得清
			ground_y = coin_depth_start + (float(i) + randf()) / float(coins) * coin_depth_span
			spawn_at.y = minf(center.y, ground_y - 4.0)
		else:
			# 陶片保持原来的两侧上方抛洒，和四散的金币区分开
			vx = (1.0 if randf() < 0.5 else -1.0) * randf_range(0.35, 1.0) * speed
			vy = -randf_range(0.45, 1.0) * speed
		# 陶片活得久一点、翻滚慢一点：碎片是"砸碎"的视觉主体，不能一闪就没
		var shard_data: Dictionary = {} if is_coin else _make_shard_data(kind)
		# 木屑本来就细长，再乘大倍数会像飞刀；波点瓷片稍大一点才看得清斑点
		var shard_size := 1.0
		if not is_coin:
			shard_size = randf_range(0.95, 1.4) if kind == "wood" else (randf_range(1.1, 1.7) if kind == "dots" else randf_range(1.2, 1.9))
		particles.append({"position": spawn_at, "velocity": Vector2(vx, vy),
			"life": randf_range(1.0, 1.5) if not is_coin else randf_range(1.5, 2.0),
			"coin": is_coin, "tint": kind,
			"coin_variant": "gold" if i % 5 < 3 else "silver", # 撒出的钱三金两银，每批两种都看得见
			"size": shard_size,
			"coin_back": i % 5 == 4, # 每批一枚背面朝上，掉落的币不能全是同一面
			"ground_y": ground_y,
			"flat": 0.0, "bounces": 0,
			"spin": randf_range(0.0, TAU) if is_coin else randf_range(0.0, TAU), # 撒币初相随机整圈：翻转面+平面朝向每枚都不同
			"spin_speed": randf_range(3.0, 7.0) if not is_coin else randf_range(7.0, 12.0)})
		particles[particles.size() - 1].merge(shard_data)


## 命中未碎猪时的少量陶瓷碎屑：普通命中也要有打到东西的粒子反馈
func spawn_hit_shards(center: Vector2, tint := "") -> void:
	for i in range(5):
		if particles.size() >= MAX_PARTICLES:
			break
		var speed := randf_range(90.0, 200.0)
		var vx := (1.0 if randf() < 0.5 else -1.0) * randf_range(0.3, 1.0) * speed
		var vy := -randf_range(0.4, 0.9) * speed
		var shard_data := _make_shard_data(tint)
		var shard_size := randf_range(0.9, 1.2) if tint == "wood" else randf_range(1.0, 1.4)
		particles.append({"position": center, "velocity": Vector2(vx, vy),
			"life": randf_range(0.5, 0.8), "coin": false, "tint": tint,
			"size": shard_size, "spin": randf_range(0.0, TAU), "spin_speed": randf_range(3.0, 7.0)})
		particles[particles.size() - 1].merge(shard_data)


func text_at(value: String, pos: Vector2, size: int, color := Color("#f4e0b8")) -> void:
	draw_string(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func text_center(value: String, center_x: float, y: float, size: int, color := Color("#f4e0b8")) -> void:
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	text_at(value, Vector2(center_x - width / 2, y), size, color)


## 装不下的长行：从给定字号往下缩，直到塞进 max_w 为止（下限 10）
func text_fit_center(value: String, center_x: float, y: float, size: int, max_w: float, color := Color("#f4e0b8")) -> void:
	var s := size
	while s > 10 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > max_w:
		s -= 1
	text_center(value, center_x, y, s, color)


## 更长的句子：贪心折成多行居中画（折不动再靠 text_fit 缩），返回行数
func text_wrap_center(value: String, center_x: float, y: float, size: int, max_w: float, color := Color("#f4e0b8")) -> int:
	if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
		text_center(value, center_x, y, size, color)
		return 1
	var lines: Array[String] = []
	var cur := ""
	for ch in value.split(""):
		var test := cur + ch
		if cur != "" and font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
			lines.append(cur)
			cur = ch.lstrip(" ")
		else:
			cur = test
	if cur != "":
		lines.append(cur)
	var lh := size + 9
	var y0 := y - float(lines.size() - 1) * lh * 0.5
	for i in range(lines.size()):
		text_center(lines[i], center_x, y0 + float(i) * lh, size, color)
	return lines.size()

func panel(rect: Rect2, color: Color, radius := 18, border := 0, border_color := Color.TRANSPARENT) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if border > 0:
		style.set_border_width_all(border)
		style.border_color = border_color
	draw_style_box(style, rect)

func button(rect: Rect2, label: String, active := true, color := UI_GOLD) -> void:
	# 统一按钮配色：深棕底 + 光标同色描边，文字常态与光标同金色；悬停 / 按下变白
	var hovered: bool = active and rect.has_point(get_local_mouse_position())
	var fill := Color("#2a1c12") if active else Color("#211f1d")
	var border := color if active else Color("#3b3734")
	if hovered:
		fill = Color("#422a18")
		border = color.lightened(0.24)
	panel(rect, fill, 12, 2, border)
	var col: Color = (UI_GOLD_HOVER if hovered else UI_GOLD) if active else Color("#6f6558")
	var font_size := 21
	var center := rect.get_center()
	var baseline := center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	text_center(label, center.x, baseline, font_size, col)


## 顶部导航条
func draw_shop_button() -> void:
	panel(NAV_BAR_RECT, Color("#050609", 0.96), 0)
	var xs := [SKILL_TREE_BUTTON_RECT.position.x, SHOP_NAV_RECT.position.x, PIGDEX_NAV_RECT.position.x,
		BAG_NAV_RECT.position.x, GAME_MONEY_RECT.position.x, RESET_RECT.position.x]
	for x in xs:
		draw_line(Vector2(float(x), NAV_BAR_RECT.position.y + 10),
			Vector2(float(x), NAV_BAR_RECT.end.y - 10), Color("#24252b"), 1.0)
	var bag_layer := get_node_or_null("BagLayer")
	var bag_open := bag_layer != null and bag_layer.has_method("is_panel_open") and bool(bag_layer.call("is_panel_open"))
	_draw_nav_item(BILL_NAV_RECT, "账单 · %d" % bills.size(), bill_open or bill_detail >= 0)
	_draw_nav_item(SKILL_TREE_BUTTON_RECT, "技能树 [K]", false)
	_draw_nav_item(SHOP_NAV_RECT, "商店", false)
	_draw_nav_item(PIGDEX_NAV_RECT, "存钱罐", false)
	_draw_nav_item(BAG_NAV_RECT, "背包 [I]", bag_open)
	_draw_nav_item(GAME_MONEY_RECT, "命运金币", false)
	_draw_nav_item(RESET_RECT, "重新开始", false)


func _draw_nav_item(rect: Rect2, label: String, selected: bool) -> void:
	var hovered := rect.has_point(get_local_mouse_position())
	var color: Color = UI_GOLD_HOVER if (hovered or selected) else UI_GOLD # 常态金色，悬停/选中变白
	var fs := 16
	var center := rect.get_center()
	var baseline := center.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	text_center(label, center.x, baseline, fs, color)
	if selected:
		var underline_w := minf(56.0, rect.size.x - 20.0)
		draw_line(Vector2(center.x - underline_w * 0.5, rect.end.y - 4.0),
			Vector2(center.x + underline_w * 0.5, rect.end.y - 4.0), Color("#f2bb35"), 2.5, true)

## 取 story.json 里的文案并把 {broken} / {score} / {bill} / {gap} 换成当前数值
func story_line(key: String, fallback: String) -> String:
	var s := String(story.get(key, fallback))
	var gap := maxi(0, int(settings.get("round_target", 120)) - score)
	var bname := String(bills[0].name) if not bills.is_empty() else "账单"
	return s.replace("{broken}", str(broken)).replace("{score}", str(score)).replace("{bill}", str(bill_amount)).replace("{gap}", str(gap)).replace("{unpaid}", str(unpaid_bills)).replace("{bill_name}", bname)


## 赌徒心理的实时诱导语：按「最该煽动哪一个」排优先级，同一时刻只显示一句
func gamble_hint() -> String:
	if gamble_state == "bet":
		return "选择下注金额：正面赢得双倍下注，反面输掉下注"
	if gamble_state == "ready":
		return "下注 ¥" + str(gamble_bet) + " 已放上赌桌：挥锤砸金币，正面双倍，反面归零"
	var cost := float(settings.get("stamina_cost", 4))
	if stamina < cost * 3.0:
		return story_line("gamble_tired", "手快抬不起来了……再挥一次？")
	if combo_count >= int(settings.get("combo_threshold_fever", 5)):
		return story_line("gamble_fever", "手感正热，趁现在多敲几只")
	if bills.is_empty():
		return "账单暂时还清了 —— 明天还会再来"
	if not bills.is_empty() and score >= int(bills[0].amount):
		return ""
	if score < bill_amount:
		return story_line("gamble_behind", "下一张账单 ¥{bill}，你手上只有 ¥{score}")
	if broken >= 5:
		return story_line("gamble_debt", "已经敲碎 {broken} 只了，你还在敲")
	return ""


func draw_gamble_hint() -> void:
	var line := gamble_hint()
	if line.is_empty():
		return
	text_center(line, 640, 692, 18, Color("#e7c98a")) # 底部信息栏第一行，暗底由 _draw 统一铺


const COIN_SLOT := Rect2(580, 370, 120, 120) # 桌面中央的特殊金币，留出周围挥锤空间
# 砸完后锤子抬回金币右上方待命：锤头落在金币上方，不再垂到画面底部挡住落币
const GAMBLE_HAMMER_REST := Vector2(810.0, 310.0) # 相对金币中心 (640,430) 右上 (170,-120)，避开顶部结果文字
const HAMMER_FACE_RADIUS := 40.0 # 锤头圆头（打击面）的视觉半径：金币判定范围与圆头一样大
const GAMBLE_SLIDER_TRACK := Rect2(456, 574, 368, 14)
const GAMBLE_SLIDER_HIT := Rect2(444, 554, 392, 54)
const GAMBLE_CONFIRM_RECT := Rect2(623, 650, 205, 38)
const GAMBLE_CANCEL_RECT := Rect2(450, 650, 150, 38)
# 命运金币的挥锤节奏跟普通锤子同一套（举锤 → 落地 → 回弹），落地那一刻砸扁金币
const GAMBLE_STRIKE_TIME := SWING_TIME
const GAMBLE_IMPACT_AT := SWING_CONTACT
const GAMBLE_ROLL_TIME := 0.75 # 硬币从天而降、落桌小弹一下并停稳的时间
const GAMBLE_FLIP_TIME := 1.3 # 抛硬币的动画时长
const GAMBLE_RESULT_TIME := 2.2 # 结果定格的时长


## 命运金币进入门槛：首局 50，之后每结算一局累加 200（200 → 400 → 600 …）
const GAMBLE_FIRST_THRESHOLD := 50
const GAMBLE_THRESHOLD_STEP := 200


func gamble_threshold() -> int:
	var base := int(settings.get("gamble_threshold", GAMBLE_FIRST_THRESHOLD))
	if gamble_round <= 0:
		return base
	return GAMBLE_THRESHOLD_STEP * gamble_round + (base - GAMBLE_FIRST_THRESHOLD)


func _set_gamble_bet(amount: int, play_sound := true) -> void:
	var next := clampi(amount, 1, maxi(1, score))
	if next == gamble_bet:
		return
	gamble_bet = next
	if play_sound:
		Sound.play("click")
	queue_redraw()


func _set_gamble_bet_from_x(x: float, play_sound := true) -> void:
	var ratio := clampf((x - GAMBLE_SLIDER_TRACK.position.x) / GAMBLE_SLIDER_TRACK.size.x, 0.0, 1.0)
	_set_gamble_bet(maxi(1, int(round(ratio * float(maxi(1, score))))), play_sound)


func _nudge_gamble_bet(step: int) -> void:
	_set_gamble_bet(gamble_bet + step)


func _cancel_gamble_bet() -> void:
	gamble_dragging = false
	gamble_state = "none"
	Sound.play("click")
	queue_redraw()


func _confirm_gamble_bet() -> void:
	if gamble_state != "bet" or gamble_bet <= 0 or gamble_bet > score:
		return
	gamble_dragging = false
	gamble_state = "ready"
	gamble_t = 0.0
	# 冷却在赌局暂停期间不会走表，会把上一锤的冷却一直带着，导致这枚金币永远敲不动。
	# 上桌时清掉冷却和残留排队锤，保证立刻能挥锤砸金币。
	cooldown = 0.0
	pending_strike = {}
	pending_t = 0.0
	stun_t = 0.0
	Sound.play("bet") # 筹码落在桌布上：下注这个动作要有实感
	Sound.play("coin_roll")
	popups.append({"position": Vector2(COIN_SLOT.get_center().x, 530), "life": 2.2, "text": "下注 ¥" + str(gamble_bet) + " · 命运金币上桌"})
	queue_redraw()


func open_gamble_bet() -> void:
	if phase != "playing" or intro_open or gamble_state != "none" or score < gamble_threshold():
		return
	gamble_state = "bet"
	gamble_t = 0.0
	gamble_bet = mini(score, maxi(1, roundi(float(score) * 0.20)))
	queue_redraw()


## 玩家主动打开赌局后，暂停游戏并播放金币动画。
func update_gamble(delta: float) -> bool:
	# 聚光灯渐入/渐出：点开命运金币即暗场，退出后平滑回到正常桌面亮度
	var dim_target := 0.0
	if gamble_state == "bet":
		dim_target = 0.84
	elif gamble_state in ["ready", "strike", "flip", "result"]:
		dim_target = 0.94
	gamble_dim = lerpf(gamble_dim, dim_target, clampf(delta * 6.0, 0.0, 1.0))
	if gamble_state == "none":
		return false
	if gamble_state == "bet":
		return true
	if gamble_state == "ready":
		hammer_position = get_global_mouse_position() # 待砸金币期间锤子仍要跟手，否则冻在原地没法瞄准
		if gamble_t < GAMBLE_ROLL_TIME and gamble_t + delta >= GAMBLE_ROLL_TIME:
			Sound.play("coin_land") # 滚到位的一声响
		gamble_t += delta
		return true # 赌局进行时暂时冻结猪和收入，保证选中的下注金额不变化
	if gamble_state == "strike":
		var old_t := gamble_t
		gamble_t += delta
		swing = maxf(0.0, swing - delta)
		impact_timer = maxf(0.0, impact_timer - delta)
		if old_t < GAMBLE_IMPACT_AT and gamble_t >= GAMBLE_IMPACT_AT:
			impact_position = COIN_SLOT.get_center()
			impact_timer = 0.18
			impact_broken = false
			shake = maxf(shake, 0.16)
			Sound.play("coin_land", 1.35, 0.9)
			Sound.play("coin_hit", 1.25, 0.7) # 锤子砸在币面上：筹码相撞的"咔"，比闷响更像金属
		if gamble_t >= GAMBLE_STRIKE_TIME:
			gamble_state = "flip"
			gamble_t = 0.0
			Sound.play("flip")
		return true
	gamble_t += delta
	if gamble_state in ["flip", "result"]:
		# 砸完顺手把锤子抬回金币右上方：别停在鼠标点（金币下方）垂在画面底部
		var ease := clampf(delta * 7.0, 0.0, 1.0)
		hammer_position = hammer_position.lerp(GAMBLE_HAMMER_REST, ease)
		swing_duration = GAMBLE_STRIKE_TIME
		swing = lerpf(swing, GAMBLE_STRIKE_TIME - 0.16, ease) # 保持轻微举锤姿态
	if gamble_state == "flip" and gamble_t >= GAMBLE_FLIP_TIME:
		resolve_gamble()
	elif gamble_state == "result" and gamble_t >= GAMBLE_RESULT_TIME:
		gamble_state = "none"
	return true


## 命运金币的命中判定：猪的瞄准点是"光标 + AIM_OFFSET"（锤头悬在命中点右上），
## 但金币是玩家直接拿锤头去盖的目标，所以光标位置与瞄准点都算数。
## 半径 78 覆盖币面 50 + 脉冲光晕 59，再留一圈容错；金币独占桌面中央，不会误吸走对猪的锤。
func _fate_coin_hit(point: Vector2) -> bool:
	var c := COIN_SLOT.get_center()
	return point.distance_to(c) <= 78.0 or (point - AIM_OFFSET).distance_to(c) <= 78.0


## 特殊金币被锤击：保留锤子的挥击动作，再进入空中翻面展示
func start_gamble() -> void:
	if gamble_state != "ready" or gamble_t < GAMBLE_ROLL_TIME:
		return
	gamble_heads = randf() < 0.5
	gamble_assets_before = score
	gamble_state = "strike"
	gamble_t = 0.0
	swing_duration = GAMBLE_STRIKE_TIME
	swing = GAMBLE_STRIKE_TIME
	Sound.play("pop", 0.85, 0.5) # 举锤预备声，接触时再配硬币声


## 硬币落定：只结算玩家选择的下注额，正面返还双倍，反面失去下注额。
func resolve_gamble() -> void:
	gamble_round += 1
	gamble_state = "result"
	gamble_t = 0.0
	if gamble_heads:
		score = gamble_assets_before + gamble_bet
		gamble_wins += 1
		Sound.play("heads")
		popups.append({"position": Vector2(640, 530), "life": 2.4, "text": "正面！下注 ¥" + str(gamble_bet) + " 返还 ¥" + str(gamble_bet * 2)})
	else:
		score = maxi(0, gamble_assets_before - gamble_bet)
		gamble_losses += 1
		shake = 0.6
		Sound.play("tails")
		popups.append({"position": Vector2(640, 530), "life": 2.4, "text": "反面！失去下注 ¥" + str(gamble_bet)})


## 是否在「砸金币」的独立舞台里：确认下注后到结算结束这一段，
## 桌面上原本的猪/账单/筹码/导航条全部不画，只留金币与下注筹码。
func _gamble_stage_active() -> bool:
	return phase == "playing" and not intro_open and gamble_state in ["ready", "strike", "flip", "result"]


## 命运金币的舞台聚光：四周压得很暗，只有桌面中央被一束暖光打亮。
## 用互不重叠的同心椭圆环带做径向渐变（中心几乎透明、越往外越黑），
## 不铺整屏暗底再"挖亮"，否则暗层叠加会把中央也压黑。
func draw_gamble_spotlight() -> void:
	if gamble_dim <= 0.01:
		return
	var c := COIN_SLOT.get_center()
	var dark := Color(0.010, 0.007, 0.005)
	var bands := 36
	var inner := 105.0
	var outer := 980.0 # 椭圆纵向 ×0.72 后仍覆盖整屏四角，不必再铺整屏暗底
	var step := (outer - inner) / float(bands)
	var segs := 40
	# 直接画椭圆环带的小梯形：不用粗 draw_arc（缩放变换下粗弧线会被跳过）
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var a := gamble_dim * (0.02 + 0.94 * pow(t, 0.72))
		var r0 := inner + float(i) * step
		var r1 := r0 + step + 0.8
		var col := Color(dark.r, dark.g, dark.b, a)
		for s in range(segs):
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var quad := PackedVector2Array([
				c + Vector2(cos(a0) * r0, sin(a0) * r0 * 0.72),
				c + Vector2(cos(a1) * r0, sin(a1) * r0 * 0.72),
				c + Vector2(cos(a1) * r1, sin(a1) * r1 * 0.72),
				c + Vector2(cos(a0) * r1, sin(a0) * r1 * 0.72),
			])
			draw_colored_polygon(quad, col)
	draw_set_transform(c, 0.0, Vector2(1.0, 0.72))
	draw_circle(Vector2.ZERO, inner + 0.8, Color(dark.r, dark.g, dark.b, gamble_dim * 0.03))
	draw_set_transform(Vector2.ZERO)
	# 中央暖光：把聚光落点照得发亮，木纹与金币仍清晰可见
	for i in range(7):
		var r := 250.0 - float(i) * 30.0
		draw_circle(c, r, Color(1.0, 0.76, 0.32, 0.018 * gamble_dim))


## 赌局在敲猪的原木桌上进行：桌子由 _draw() 正常绘制，这里压暗四周、打亮中央，
## 再补玩法提示，让金币像落在聚光灯下而不是悬在虚空里。
func draw_gamble_stage() -> void:
	var c := COIN_SLOT.get_center()
	draw_gamble_spotlight()
	text_center("命 运 金 币", 640, 186, 15, Color("#ffe092"))
	if gamble_state != "strike": # strike 阶段 draw_gamble_flip 已经画了同样的提示，别重复两行
		text_center("正面：下注返还双倍　·　反面：失去本次下注", 640, 618, 18, Color("#f2d7a2"))


## 下注金币堆沿命运金币的中心线摆放，从后往前绘制。
func draw_gamble_stake_stack(c: Vector2) -> void:
	var layers := clampi(ceili(float(gamble_bet) / 5.0), 7, 16)
	for row in range(2):
		var columns := 5 if row == 0 else 4
		for col in range(columns):
			var horizontal := float(col) - float(columns - 1) * 0.5
			var base := c + Vector2(horizontal * 45.0, -125.0 + float(row) * 36.0)
			var count := layers + 3 - row * 4 - floori(absf(horizontal))
			draw_coin_pile_shadow(base, 20.0, float(count) * 4.0)
			for layer in range(count):
				draw_balance_coin(base - Vector2(0, float(layer) * 4.0), 20.0, layer == count - 1)


## 特殊金币：攒够阈值后从天而降落到桌面，等待玩家用锤子砸起。
func draw_gamble_coin() -> void:
	if gamble_state not in ["ready", "strike"] or phase != "playing":
		return
	var c := COIN_SLOT.get_center()
	_draw_fate_coin_flat(c)
	text_center("挥锤砸金币 · 正面下注×2 / 反面失去下注", c.x, c.y + 108, 13, Color("#ffe092"))


## 敲金币翻面时的镜头拉近系数：strike 起 0.3s 内拉到 1.16，flip/result 保持，结束回到 1.0。
func _gamble_zoom() -> float:
	if gamble_state in ["strike", "flip", "result"]:
		return lerpf(1.0, 1.16, clampf(gamble_t / 0.3, 0.0, 1.0))
	return 1.0


func _draw_fate_model(center: Vector2, radius: float, angle: float, tilt_deg := -68.0, bright := 1.0) -> void:
	if fate_view == null:
		fate_view = Coin3D.new()
		fate_view.is_fate = true
		add_child(fate_view)
	if fate_view.fate_model == null:
		return
	# 猪脸朝 +Z，绕局部 Y 翻半圈后显示背面的 ×2。
	# tilt_deg 控制币面相对正交俯视相机的倾角：-90° 完全正对镜头，-142° 让币面上沿向桌后方倾倒，投影与 38° 的桌面俯角对应。
	fate_view.fate_model.basis = Basis(Vector3.RIGHT, deg_to_rad(tilt_deg)) * Basis(Vector3.UP, angle)
	var side := radius * 2.3
	draw_texture_rect(fate_view.get_texture(), Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color(bright, bright, bright))


const FATE_COIN_TABLE_TILT := -142.0

func _draw_fate_coin_flat(c: Vector2) -> void:
	if gamble_state == "strike" and gamble_t >= GAMBLE_IMPACT_AT:
		_draw_fate_airborne(c)
		return
	var radius := 50.0 * _gamble_zoom()
	draw_coin_shadow(c, radius, 0.0, 1.0, 0.74, 7.0)
	_draw_fate_model(c, radius, 0.0, FATE_COIN_TABLE_TILT, 1.16)


## 锤子砸中后：金币被砸飞到半空翻面，再落回桌面小弹一下定格。
## strike 后半段与 flip 共用同一条弹道，衔接处不跳帧。
func _draw_fate_airborne(c: Vector2) -> void:
	var flight_total := (GAMBLE_STRIKE_TIME - GAMBLE_IMPACT_AT) + GAMBLE_FLIP_TIME
	var t_since := 0.0
	if gamble_state == "strike":
		t_since = maxf(0.0, gamble_t - GAMBLE_IMPACT_AT)
	elif gamble_state == "flip":
		t_since = (GAMBLE_STRIKE_TIME - GAMBLE_IMPACT_AT) + gamble_t
	else: # result：已经砸落桌面，落桌再补一次小弹跳
		t_since = flight_total
	var u := clampf(t_since / flight_total, 0.0, 1.0)
	var h := -155.0 * sin(u * PI)
	var squash := 1.0
	if gamble_state == "result":
		h = -18.0 * sin(clampf(gamble_t / 0.28, 0.0, 1.0) * PI)
		squash = 1.0 - 0.14 * exp(-pow((gamble_t - 0.28) * 26.0, 2.0))
	else:
		squash = 1.0 - 0.14 * exp(-pow((u - 0.99) * 45.0, 2.0))
	var lift := maxf(0.0, -h)
	var spin := (TAU * 3.0 + (0.0 if gamble_heads else PI)) * u
	# 全程保持向后躺的视角，飞到最高处略正对镜头展示翻面，落桌回到桌面的俯角
	var tilt := FATE_COIN_TABLE_TILT + 12.0 * sin(u * PI)
	var radius := lerpf(50.0, 66.0, sin(u * PI)) * _gamble_zoom()
	draw_coin_shadow(c, radius * squash, lift, 1.0, 0.74, 7.0)
	_draw_fate_model(c + Vector2(0.0, h), radius * squash, spin, tilt, 1.16)


## 选择注额的赌场面板；下注金额和特殊金币分开呈现，避免玩家误以为自动押上全部资产。
func draw_gamble_bet_ui() -> void:
	if gamble_state != "bet":
		return
	text_center("命运金币", 640, 165, 28, Color("#ffe092"))
	text_center("余额 ¥" + str(score) + "　·　下注 ¥" + str(gamble_bet), 640, 536, 24, Color("#fff0bd"))
	var track := GAMBLE_SLIDER_TRACK
	panel(track, Color("#1c130d"), 7)
	var ratio := 0.0 if score <= 0 else clampf(float(gamble_bet) / float(score), 0.0, 1.0)
	var filled := Rect2(track.position, Vector2(track.size.x * ratio, track.size.y))
	if filled.size.x > 0.0:
		panel(filled, Color("#d5a45f"), 7)
	for mark in [0.25, 0.5, 0.75]:
		var mark_x := track.position.x + track.size.x * float(mark)
		draw_line(Vector2(mark_x, track.position.y + 2.0), Vector2(mark_x, track.end.y - 2.0), Color(1.0, 1.0, 1.0, 0.22), 1.0)
	var thumb := Vector2(track.position.x + track.size.x * ratio, track.get_center().y)
	draw_circle(thumb, 12.0, Color("#ffe092"))
	draw_circle(thumb, 6.0, Color("#8a541c"))
	if gamble_dragging or GAMBLE_SLIDER_HIT.has_point(get_local_mouse_position()):
		draw_arc(thumb, 15.0, 0.0, TAU, 32, Color("#fff2d0"), 2.0, true)
	text_center("¥1", track.position.x, track.end.y + 10, 12, Color("#bda27c"))
	text_center("¥" + str(maxi(1, score)), track.end.x, track.end.y + 10, 12, Color("#bda27c"))
	text_fit_center("滚轮/方向键微调 · 正面余额 ¥%d · 反面余额 ¥%d" % [score + gamble_bet, score - gamble_bet], 640, 625, 14, 540, Color("#f2d7a2"))
	button(GAMBLE_CANCEL_RECT, "暂不下注")
	button(GAMBLE_CONFIRM_RECT, "确认下注并上桌", gamble_bet > 0 and gamble_bet <= score, Color("#d5a45f"))


## 赌局专用币面：正面写×2，反面写0；后续收到玩家制作的硬币模型后可替换这一处渲染。
func draw_special_coin_face(c: Vector2, r: float, sx: float, heads: bool) -> void:
	if sx < 0.3:
		panel(Rect2(c - Vector2(r * 0.2, r), Vector2(r * 0.4, r * 2.0)), Color("#8a541c"), 5)
		return
	draw_set_transform(c, 0.0, Vector2(sx, 1.0))
	var rim := Color("#8a541c")
	var face := Color("#f5c65d") if heads else Color("#c98a42")
	var inset := Color("#ffe7a0") if heads else Color("#8d552f")
	draw_circle(Vector2.ZERO, r, rim)
	draw_circle(Vector2.ZERO, r * 0.9, Color("#e9ad43"))
	draw_circle(Vector2.ZERO, r * 0.78, face)
	draw_arc(Vector2.ZERO, r * 0.66, 0.0, TAU, 40, inset, maxf(1.0, r * 0.045), true)
	for i in range(16):
		var a := float(i) / 16.0 * TAU
		draw_line(Vector2(cos(a), sin(a)) * r * 0.91, Vector2(cos(a), sin(a)) * r * 0.99, Color("#6b431e"), 1.4, true)
	text_center("×2" if heads else "0", 0.0, r * 0.34, int(r * 0.82), Color("#704719") if heads else Color("#fff0d0"))
	draw_set_transform(Vector2.ZERO)


## 一枚硬币：sx 是横向压缩（模拟绕竖轴翻转，接近 0 时看到的是侧面）
## 飞在空中的金币：只画三笔（边 + 面 + 一道内圈高光），不做齿边也不印字。
## 齿边和"¥"留给桌上/抛起的那几枚 —— 它们在镜头前停着，弹出去的金币是看不清细节的。
## 每枚省 13 次绘制，狂热时满桌金币才不会掉帧。sx 是横向压缩，模拟绕竖轴翻滚。
# Airborne coins: solid rim, embossed face and highlights that change on rotation.
## 加载 3D 倾角帧：模型真实旋转渲染，倾斜帧带侧壁厚度，避免平面贴图压扁的 2D 感
func _load_coin_frames() -> void:
	var dir := "res://assets/art/coin_frames_hi/" # 金/银都已重烘 512px，旧 256px 目录不再引用
	# 金、银必须是同一枚币（同一个 "$" 浮雕模）：仓库里的 coin_gold_* 是另一套老鹰图案，
	# 直接拿来用会和银币明显对不上。这里统一加载银币的 3D 渲染帧，金色由绘制时按亮度染色。
	var variant := "silver"
	var frames: Array[Texture2D] = []
	for i in range(COIN_TILTS.size()):
		var path := "%scoin_%s_%02d.png" % [dir, variant, i]
		frames.append(_load_png_texture(path)) # 走 Image.load_from_file，不依赖 .import
	# 背面帧：赌正反时必须真的换面，不能只把倾角取反
	var back_frames: Array[Texture2D] = []
	for i in range(COIN_TILTS.size()):
		back_frames.append(_load_png_texture("%scoin_%s_back_%02d.png" % [dir, variant, i]))
	# 平躺帧：真 3D 俯角渲染，自带椭圆币面 + 前缘侧壁厚度，落桌停留时替代 2D 压扁
	var flat: Array[Texture2D] = [
		_load_png_texture("%scoin_%s_flat.png" % [dir, variant]),
		_load_png_texture("%scoin_%s_flat_back.png" % [dir, variant])
	]
	for v in ["silver", "gold"]:
		coin_frames[v] = frames
		coin_frames[v + "_back"] = back_frames
		coin_flat_frames[v] = flat

const GOLD_COIN_TINT := Color(1.38, 1.08, 0.56) # 乘色超过 1 提亮高光，银币白模也能染出有金属层次的金色

func draw_burst_coin(c: Vector2, spin: float, alpha: float, coin_radius := 12.0, variant := "silver", back_face := false, flatness := 0.0) -> void:
	# flatness：0=空中翻滚，1=贴桌平躺。
	# 空中用一整套真 3D 倾角帧做「翻面」：cos 判定正/背面、acos(|cos|) 选倾角（0°正对→75°侧立），
	# 同时在屏幕平面内自转（turn），所以每枚币任意时刻都有不同朝向，不再是一张正脸贴图被横向压扁。
	var flat_t := clampf(flatness, 0.0, 1.0)
	# 金、银共用同一枚 "$" 币模，金色靠染色：乘色会保留银币原有的明暗/浮雕层次
	var coin_tint := GOLD_COIN_TINT if variant == "gold" else Color.WHITE
	var frames: Array = coin_frames.get(variant, [])
	var back_frames: Array = coin_frames.get(variant + "_back", [])
	if back_frames.is_empty():
		back_frames = frames
	var flat_frames: Array = coin_flat_frames.get(variant, [])
	var d: float = coin_radius * 2.0 * (256.0 / 223.0) # 贴图 256px 中币径约 223px，按目标屏幕直径换算
	var turn := spin * 0.62 # 平面内自转角：每枚初相不同，翻滚时朝向一直变化
	if frames.size() == COIN_TILTS.size() and frames[0] != null:
		if flat_t < 0.999:
			var phase := spin + (PI if back_face else 0.0) # 翻面相位：让「落地面」对应当前翻转起点
			var cos_p := cos(phase)
			var sin_p := sin(phase)
			# 真实翻滚：币面法线与视线夹角在 0°(正对)↔75°(侧立，露出齿边)之间连续变化，
			# 正/背面由 cos 符号决定；倾角帧自带侧壁厚度，无需再 2D 压扁。
			var tilt_abs := rad_to_deg(acos(clampf(absf(cos_p), 0.0, 1.0)))
			var tilt_deg := clampf(tilt_abs, 0.0, 75.0) * (1.0 if sin_p >= 0.0 else -1.0)
			var idx := clampi(roundi((tilt_deg + 75.0) / 15.0), 0, COIN_TILTS.size() - 1)
			var tex: Texture2D = (back_frames if cos_p < 0.0 else frames)[idx]
			# 光照：正/背面朝镜头最亮，侧立看见齿边时压暗；再叠一道扫过的高光
			var glint := 0.74 + 0.30 * absf(cos_p)
			glint += 0.12 * pow(maxf(0.0, cos(phase * 2.0 + 1.1)), 6.0)
			var col := Color(glint, glint, glint, alpha * (1.0 - flat_t)) * coin_tint
			draw_set_transform(c, turn, Vector2.ONE)
			draw_texture_rect(tex, Rect2(-d * 0.5, -d * 0.5, d, d), false, col)
		# 落桌：平躺帧自带厚度，按各自的 turn 朝向旋转（不再所有币同一个角度），
		# 再沿屏幕纵轴压扁成桌面透视椭圆——68° 俯角烘出的近圆币面直接贴在斜视桌面上会像浮着的圆片。
		if flat_t > 0.001 and flat_frames.size() == 2 and flat_frames[0] != null:
			var face_tex: Texture2D = flat_frames[1] if back_face else flat_frames[0]
			var settle := 0.88 + 0.12 * absf(cos(spin)) # 轻微明暗差异，避免每枚币一模一样
			# 变换顺序：先绕币心转 turn，再沿屏幕纵轴压扁（桌面透视），最后平移到落点
			var xf := Transform2D(0.0, Vector2(1.0, COIN_TABLE_SQUASH), 0.0, c) * Transform2D(turn, Vector2.ZERO)
			draw_set_transform_matrix(xf)
			draw_texture_rect(face_tex, Rect2(-d * 0.5, -d * 0.5, d, d), false, Color(settle, settle, settle, alpha * flat_t) * coin_tint)
		draw_set_transform(Vector2.ZERO)
		return
	# 回退：无 3D 帧时用原 SubViewport 平面贴图；headless 无渲染视口再退到 2D 手绘币
	var front: SubViewport = coin3d_silver if variant == "silver" else coin3d_gold
	var back: SubViewport = coin3d_silver_back if variant == "silver" else coin3d_gold_back
	var viewport: SubViewport = back if back_face else front
	if viewport == null:
		_draw_burst_coin_2d(c, spin, alpha, coin_radius)
		return
	var facing := cos(spin)
	var width := maxf(absf(facing), 0.08)
	var tilt := sin(spin * 0.43) * 0.45
	var d2: float = coin_radius * 2.0 * (256.0 / 230.0)
	var tex := viewport.get_texture()
	var y_scale := 1.0 - 0.45 * flat_t
	draw_set_transform(c, tilt, Vector2(width, y_scale))
	draw_texture_rect(tex, Rect2(-d2 * 0.5, -d2 * 0.5, d2, d2), false, Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO)

func _draw_burst_coin_2d(c: Vector2, spin: float, alpha: float, coin_radius := 12.0) -> void:
	var facing := cos(spin)
	var width := maxf(absf(facing), 0.08)
	var radius: float = coin_radius
	var tilt := sin(spin * 0.43) * 0.45
	var edge := Color("#805013", alpha)
	var rim := Color("#e5aa35", alpha)
	var shine := Color("#fff0ae", alpha)
	var face := Color("#d69a29").lerp(Color("#ffe18a"), 0.35 + 0.35 * sin(spin + 0.8))
	face.a = alpha
	# Draw the thickness before the face; it remains visible edge-on.
	draw_set_transform(c, tilt, Vector2.ONE)
	draw_line(Vector2(2, -radius + 2), Vector2(2, radius - 2), edge, radius * width * 2.0 + 3.0, true)
	draw_line(Vector2(3, -radius + 3), Vector2(3, radius - 3), rim, radius * width * 2.0 + 1.0, true)
	draw_set_transform(c - Vector2(1, 1).rotated(tilt), tilt, Vector2(width, 1.0))
	draw_circle(Vector2.ZERO, radius, rim)
	draw_circle(Vector2.ZERO, radius * 0.83, face)
	draw_arc(Vector2.ZERO, radius * 0.88, -2.9, -0.55, 12, shine, 1.3, true)
	draw_arc(Vector2.ZERO, radius * 0.69, 0.2, 2.5, 12, edge, 0.8, true)
	if width > 0.3:
		for i in range(12):
			var direction := Vector2.RIGHT.rotated(float(i) * TAU / 12.0)
			draw_line(direction * radius * 0.9, direction * radius * 0.98, edge, 0.8, true)
		# Raised geometric currency mark, with a shadow offset for relief.
		var mark := PackedVector2Array([Vector2(-3, -4), Vector2(0, 0), Vector2(3, -4)])
		draw_polyline(mark, edge, 2.0, true)
		draw_line(Vector2(0, 0), Vector2(0, 5), edge, 2.0, true)
		draw_line(Vector2(-3, 1), Vector2(3, 1), shine, 1.0, true)
		draw_line(Vector2(-3, 3), Vector2(3, 3), shine, 1.0, true)
		draw_polyline(mark, shine, 0.8, true)
	draw_set_transform(Vector2.ZERO)

func draw_coin_simple(c: Vector2, r: float, sx: float, alpha := 1.0) -> void:
	if sx < 0.32: # 侧面：只剩一条厚度
		var e0 := Color("#8a6a1f")
		e0.a = alpha
		panel(Rect2(c - Vector2(r * 0.2, r), Vector2(r * 0.42, r * 2.0)), e0, 4)
		return
	draw_set_transform(c, 0.0, Vector2(sx, 1.0))
	var edge := Color("#8a6a1f")
	var face := Color("#f7cf5c") # 比桌上那枚亮一档：它在往深绿的桌面上飞，暗了就融进去了
	var shine := Color("#ffe89a")
	edge.a = alpha
	face.a = alpha
	shine.a = alpha
	draw_circle(Vector2.ZERO, r, edge)
	draw_circle(Vector2.ZERO, r * 0.85, face)
	draw_arc(Vector2.ZERO, r * 0.6, -0.9, 0.5, 8, shine, r * 0.16)
	draw_set_transform(Vector2.ZERO)


func draw_coin_3d(c: Vector2, r: float, sx: float, heads: bool, tint := Color(1, 1, 1, 1)) -> void:
	# 封面/桌面散币用真 3D 平躺帧（椭圆币面 + 前缘侧壁厚度，见 _load_coin_frames）；
	# 缺帧（极端情况）时退回 2D 手绘币，封面不至于空一块。tint 用于金属反光提亮。
	var frames: Array = coin_flat_frames.get("gold", [])
	var tex: Texture2D = null
	if frames.size() == 2 and frames[0] != null:
		tex = frames[0] if heads else frames[1]
	if tex == null:
		draw_coin_face(c, r, sx, heads)
		return
	var d: float = r * 2.0 * (256.0 / 223.0) # 贴图 256px 中币径约 223px
	draw_set_transform(c, 0.0, Vector2(sx, 1.0))
	draw_texture_rect(tex, Rect2(-d * 0.5, -d * 0.5, d, d), false, tint * GOLD_COIN_TINT)
	draw_set_transform(Vector2.ZERO)


func draw_coin_face(c: Vector2, r: float, sx: float, heads: bool) -> void:
	if sx < 0.3: # 侧面：只剩一条厚度
		panel(Rect2(c - Vector2(r * 0.2, r), Vector2(r * 0.4, r * 2.0)), Color("#8a6a1f"), 5)
		return
	draw_set_transform(c, 0.0, Vector2(sx, 1.0))
	var edge := Color("#8a6a1f")
	var face := Color("#f2c14e") if heads else Color("#a8842f")
	var inner := Color("#ffe08a") if heads else Color("#8a6c2c")
	draw_circle(Vector2.ZERO, r, edge)
	draw_circle(Vector2.ZERO, r * 0.87, face)
	draw_circle(Vector2.ZERO, r * 0.66, inner)
	for i in range(12): # 齿边
		var a := float(i) / 12.0 * TAU
		draw_circle(Vector2(cos(a) * r * 0.94, sin(a) * r * 0.94), r * 0.07, edge)
	text_center("¥" if heads else "0", 0.0, r * 0.36, int(r * 0.95), Color("#7a5410") if heads else Color("#4a3a18"))
	draw_set_transform(Vector2.ZERO)


## 砸飞与落定：硬币被锤子砸起、空中翻面、再落回桌面，这段时间整局是停住的
func draw_gamble_flip() -> void:
	if gamble_state not in ["strike", "flip", "result"]:
		return
	var c := COIN_SLOT.get_center()
	if gamble_state == "strike":
		text_center("重锤砸下！", 640, 206, 36, Color("#ffe092"))
		text_center("正面：下注返还双倍　·　反面：失去本次下注", 640, 618, 18, Color("#f2d7a2"))
		return
	_draw_fate_airborne(c)
	if gamble_state == "result":
		text_center("正面！下注翻倍" if gamble_heads else "反面！下注归零", 640, 226, 38, Color("#ffe092") if gamble_heads else Color("#e7a6a4"))
		text_center("下注 ¥" + str(gamble_bet) + "  →  " + ("返还 ¥" + str(gamble_bet * 2) if gamble_heads else "失去 ¥" + str(gamble_bet)), 640, 274, 26, Color("#f2d7a2"))
		text_center("余额：¥" + str(score), 640, 540, 22, Color("#c9bfae"))
		text_center("下一次进入门槛：¥" + str(gamble_threshold()), 640, 578, 16, Color("#c9a66b"))
	else:
		text_center("硬币正在翻转…", 640, 560, 26, Color("#e7c98a"))


## 一叠没付的账单纸（HUD 里的小图标）
func draw_bill_stack(base: Vector2, count: int) -> void:
	var n := mini(count, 6)
	for i in range(n):
		var off := Vector2(sin(i * 2.1) * 5.0, -float(i) * 6.0) # 偏移要够大，否则叠纸看起来只有一张
		var last: bool = i == n - 1
		# 小图标也换成催缴单的桃色纸张，和打开后的通知单保持一致。
		var paper_rect := Rect2(base + off, Vector2(46, 30))
		draw_colored_polygon(_paper_outline(paper_rect, 17 + i), Color("#f0c19b") if last else Color("#c89573"))
		draw_rect(paper_rect, Color("#81563f", 0.72), false, 1.0)
		draw_rect(Rect2(paper_rect.position.x, paper_rect.end.y - 3, paper_rect.size.x, 3), Color("#9d3735", 0.9))
	# 这里原来在纸右边写着「待还 ¥xxx」，正好压住中部那行提示：HUD 这一条只有 98px 高，
	# 横向再塞一个数字就撞车。待还总额在账本封面和桌上那沓纸上有（「合计 ¥」），不缺这一处。


## 电费没缴 = 停电：屋顶灯泡接触不良般地闪，房间的暗度跟着灯泡走。
## 不再把整屏压得很黑（观感差）：基础暗度从 0.38 降到 0.22，且灯泡蹞亮的瞬间
## 房间也跟着亮一点 —— 明暗节奏本身就是"快去交电费"的提醒。
func draw_blackout() -> void:
	if blackout_fade <= 0.01:
		return
	var b := bulb_brightness()
	var alpha: float = bills_fx.number("blackout", "darkness_alpha", 0.22) * blackout_fade * (1.0 - 0.5 * b)
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.02, 0.011, 0.005, alpha))

## 灯泡亮度：纯函数（传入时间），测试可以精确采样不同时刻的明暗档。
## 缴清 = 恒 1.0；欠费 = 每 0.36 秒一段，段内明暗由确定性伪随机决定，
## 多数时候很暗、偶尔蹞亮 —— 再叠一点高频抖动，像接触不良。
func bulb_brightness_at(t: float) -> float:
	if blackout_fade <= 0.01:
		return 1.0
	var seg := floorf(t / 0.36)
	var r := fposmod(sin(seg * 127.1) * 43758.5453, 1.0)
	var base := 0.16
	if r > 0.82:
		base = 0.85 # 接触不良的"突然来电"
	elif r > 0.55:
		base = 0.45
	var jitter := 0.06 * sin(t * 47.0) + 0.04 * sin(t * 91.3)
	return clampf(lerpf(1.0, base, blackout_fade) + jitter * blackout_fade, 0.05, 1.0)

func bulb_brightness() -> float:
	return bulb_brightness_at(elapsed)

## 屋顶吊灯：优先用精绘贴图（tools/gen_bulb.py 离线生成，玻璃径向渐变 +
## 高斯模糊灯丝辉光 + 黄铜螺纹灯座都在图里），亮度靠调制色压暗 ——
## 暗态是关灯的玻璃剪影，只剩一点火头。贴图缺失时回退矢量画法。
## 画在 _draw 最上层（暗化矩形之后）：它是光源，不该被自己造成的暗压住。
func draw_bulb() -> void:
	var b := clampf(bulb_brightness(), 0.0, 1.0)
	var tip := Vector2(640, 100) # 玻璃泡中心（与贴图内灯丝位置对齐）
	# 天花板吸顶盘 + 吊线
	draw_circle(Vector2(640, 7), 8.0, Color("#3a2c20"))
	draw_arc(Vector2(640, 7), 8.0, 0.0, TAU, 20, Color("#241b13"), 1.5)
	draw_line(Vector2(640, 13), Vector2(640, 58), Color("#2e2620"), 3.0)
	# 三层辉光（径向渐变贴图，无硬边）：桌面大光池、拉长光锥、贴身光晕
	if b > 0.03 and glow_tex != null:
		draw_texture_rect(glow_tex, Rect2(tip.x - 330, tip.y - 60, 660, 660), false,
			Color(1.0, 0.80, 0.48, 0.34 * b))
		draw_texture_rect(glow_tex, Rect2(tip.x - 185, tip.y - 50, 370, 500), false,
			Color(1.0, 0.84, 0.52, 0.30 * b))
		draw_texture_rect(glow_tex, Rect2(tip.x - 92, tip.y - 92, 184, 184), false,
			Color(1.0, 0.88, 0.58, 0.55 * b))
	if bulb_tex != null:
		var lamp_mod := Color(0.30, 0.24, 0.20).lerp(Color.WHITE, b)
		draw_texture_rect(bulb_tex, Rect2(606, 50, 68, 85), false, lamp_mod)
		if b < 0.5: # 熄灭时灯丝只剩一点暗红火头
			draw_circle(tip, 9.0, Color(1.0, 0.45, 0.15, 0.20 * (1.0 - b)))
			draw_circle(tip, 3.5, Color(1.0, 0.55, 0.2, 0.55 * (1.0 - b)))
	else:
		_draw_bulb_vector(tip, b)

## 矢量兜底画法（贴图加载失败时用）：梨形泡 + W 形灯丝 + 简易灯座。
func _draw_bulb_vector(tip: Vector2, b: float) -> void:
	var glass := Color(0.24, 0.21, 0.19).lerp(Color(1.0, 0.94, 0.60), b)
	var pts := PackedVector2Array([
		tip + Vector2(0, -17), tip + Vector2(7, -14), tip + Vector2(11, -8), tip + Vector2(13, 0),
		tip + Vector2(12, 8), tip + Vector2(8, 15), tip + Vector2(0, 18),
		tip + Vector2(-8, 15), tip + Vector2(-12, 8), tip + Vector2(-13, 0),
		tip + Vector2(-11, -8), tip + Vector2(-7, -14),
	])
	draw_colored_polygon(pts, glass)
	var wire_col := Color("#3a2c22")
	draw_line(tip + Vector2(-6, -14), tip + Vector2(-4, -2), wire_col, 1.5)
	draw_line(tip + Vector2(6, -14), tip + Vector2(4, -2), wire_col, 1.5)
	var fil_col := Color(0.55, 0.20, 0.10).lerp(Color(1.0, 0.96, 0.72), b)
	draw_polyline(PackedVector2Array([
		tip + Vector2(-4, -2), tip + Vector2(-2, 4), tip + Vector2(0, -3),
		tip + Vector2(2, 4), tip + Vector2(4, -2),
	]), fil_col, 1.5 + 1.5 * b)
	if b > 0.5:
		draw_circle(tip + Vector2(0, 8), 9.0, Color(1.0, 0.9, 0.55, 0.30 * b))
	draw_circle(tip + Vector2(-6, -7), 4.0, Color(1.0, 1.0, 0.92, 0.65 * (0.25 + 0.75 * b)))
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, Color("#4a382a"), 1.5)
	panel(Rect2(631, 60, 18, 20), Color("#8a6a42"), 4)
	for i in range(3):
		draw_line(Vector2(633, 66 + i * 4), Vector2(647, 66 + i * 4), Color("#5e4526"), 1.5)
	draw_rect(Rect2(629, 78, 22, 3), Color("#5e4526"))

## 考核预告横幅：日历撞到账单到期后先亮出「谁到期了 + 倒计时」，
## 给玩家喘口气、看清要来的是什么 —— 别在某个小游戏一结束就被突然拽进考核。
func draw_challenge_warning() -> void:
	if pending_challenge.is_empty() or challenge_warn_t <= 0.0 or phase != "playing":
		return
	var bill_name := "账单"
	for bill in bills:
		if String(BillManagerScript.tag_of(bill)) == String(pending_challenge.get("tag", "")):
			bill_name = String(bill.get("name", "账单"))
			break
	var kind := String(pending_challenge.get("kind", "collect"))
	var label := bill_name + " 到期 · " + ("躲催债考核 " if kind == "dodge" else "凑钱考核 ") \
		+ str(int(ceilf(challenge_warn_t))) + "s"
	var pulse := 0.72 + 0.28 * sin(elapsed * 9.0) # 红边呼吸：不刺眼但不可能没看见
	# 挂在 HUD 条下方（y≈190）：压不到体力/催收预警板，也不与连击字打架（考核要来时它让位）
	panel(Rect2(640 - 210, 190, 420, 42), Color("#3a1410"), 12)
	draw_rect(Rect2(640 - 210, 190, 420, 42), Color(0.88, 0.24, 0.12, 0.5 * pulse), false, 2)
	text_center(label, 640, 217, 19, Color("#ff9a76"))

## 暗角贴图：中心透明、越靠边越黑，开局生成一次。
## 用贴图而不是叠十几层矩形，一帧就两次 draw，加再多猪也不心疼。
func _make_vignette() -> ImageTexture:
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var ink := Color(0.018, 0.012, 0.008) # 暖黑棕，贴合原作木桌与室内灯光
	for y in range(n):
		for x in range(n):
			var dx := float(x) / float(n - 1) * 2.0 - 1.0
			var dy := float(y) / float(n - 1) * 2.0 - 1.0
			var d := mini(sqrt(dx * dx + dy * dy) / 1.414, 1.0)
			img.set_pixel(x, y, Color(ink.r, ink.g, ink.b, pow(d, 1.7)))
	return ImageTexture.create_from_image(img)


## 聚光灯遮罩：中央桌面是透明光池，越往外越暗，四周保留可见环境（原作那种"一盏灯"的氛围）。
## 椭圆光池按 1280×800 比例拉：横半径比竖半径大，正好罩住桌面猪群；smoothstep 过渡不留硬边。
func _make_spotlight() -> ImageTexture:
	var w := 192
	var h := 120
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var ink := Color(0.016, 0.010, 0.006) # 暖棕近黑：边缘压暗后仍能看清桌沿和墙面
	for y in range(h):
		for x in range(w):
			var nx := (float(x) + 0.5) / float(w) * 2.0 - 1.0
			var ny := (float(y) + 0.5) / float(h) * 2.0 - 1.0
			var dx := nx / 1.05
			var dy := (ny + 0.03) / 1.00
			var d := sqrt(dx * dx + dy * dy)
			var t := clampf((d - 0.42) / 0.64, 0.0, 1.0)
			var a := t * t * (3.0 - 2.0 * t) * 0.46 # 光池扩大、边缘只压到约一半：桌面整体更亮，猪和影子都看得清
			img.set_pixel(x, y, Color(ink.r, ink.g, ink.b, a))
	return ImageTexture.create_from_image(img)


## 灯泡辉光贴图：中心白、越靠边越透明的径向渐变。
## 光晕最忌讳叠几层恒定透明度的圆 —— 暗背景上会显出一圈圈硬边色带，
## 改成一张渐变图按需染色拉伸，光池 / 光锥 / 贴身光晕三个层共用。
func _make_glow_texture() -> ImageTexture:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in range(n):
		for x in range(n):
			var dx := (float(x) + 0.5) / n * 2.0 - 1.0
			var dy := (float(y) + 0.5) / n * 2.0 - 1.0
			var d := clampf(sqrt(dx * dx + dy * dy), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, pow(1.0 - d, 2.6)))
	return ImageTexture.create_from_image(img)


## 赌桌（3D 绒面桌贴图，或回退成 2D 三层面板）。单独抽出来是为了开场序幕能"只铺桌子不画 HUD"。
func draw_desk(clear_table := false) -> void:
	if use_desk_3d and desk3d != null:
		draw_texture(desk3d.get_texture(), Vector2.ZERO) # 3D 赌场赌桌
		return
	# 2D 回退桌：胡桃木外框、深色木台面、黄铜镶边。
	panel(Rect2(98, 272, 1084, 402), Color("#1c120a"), 42)
	panel(Rect2(106, 260, 1068, 398), Color("#38251a"), 40)
	panel(Rect2(120, 274, 1040, 370), Color("#b18a45"), 36)
	panel(Rect2(128, 282, 1024, 354), Color("#402917"), 31)
	panel(Rect2(145, 299, 990, 320), Color("#573a20"), 25)
	# 台面上的柔和走向和暗角，保留足够平整的猪活动区。
	for y in range(315, 610, 38):
		draw_line(Vector2(152, y), Vector2(1128, y + 3), Color(0.78, 0.60, 0.40, 0.05), 1)
	draw_rect(Rect2(142, 296, 996, 326), Color("#d1ad59", 0.72), false, 2)
	draw_rect(Rect2(151, 305, 978, 308), Color("#d1ad59", 0.30), false, 1)
	if clear_table:
		return
	# 椭圆下注圈和庄家区线，线条压在绒面之下，不干扰目标判定。
	draw_set_transform(Vector2(640, 455), 0.0, Vector2(1.65, 0.55))
	draw_arc(Vector2.ZERO, 170, 0.0, TAU, 96, Color("#d4ac51", 0.66), 2.2)
	draw_arc(Vector2.ZERO, 132, 0.0, TAU, 96, Color("#d4ac51", 0.40), 1.5)
	draw_arc(Vector2.ZERO, 34, 0.0, TAU, 64, Color("#e3c36e", 0.76), 2.0)
	draw_set_transform(Vector2.ZERO)
	draw_line(Vector2(220, 350), Vector2(1060, 350), Color("#d4ac51", 0.28), 1.5)
	# 牌角与筹码叠在桌沿区域，中央仍留给小猪和锤子。
	draw_table_chip_stack(Vector2(190, 575), Color("#a63832"), 4)
	draw_table_chip_stack(Vector2(224, 590), Color("#233e70"), 3)
	draw_set_transform(Vector2(1045, 582), -0.13, Vector2.ONE)
	draw_rect(Rect2(-30, -48, 58, 82), Color("#8d3029"), true)
	draw_rect(Rect2(-25, -52, 58, 82), Color("#eee3c8"), true)
	draw_rect(Rect2(-15, -42, 38, 62), Color("#b43f35"), false, 2)
	draw_set_transform(Vector2.ZERO)


## 烟灰缸里那支没掐灭的烟：往上飘一缕淡烟。画在 3D 桌面上方、和桌子同一层视差，
## 所以桌子跟着手部微移时烟也一起动，不会从烟头上飘走。
func draw_desk_smoke() -> void:
	if desk3d == null:
		return
	var origin := desk3d.clutter_anchor_screen("ember")
	if origin == Vector2.INF:
		return
	for i in range(16):
		var t := fmod(elapsed * 0.18 + float(i) / 16.0, 1.0) # 0 = 刚从烟头冒出来，1 = 飘散
		var rise := t * 130.0
		var sway := sin(elapsed * 0.8 + t * 5.5) * (3.0 + t * 18.0)
		var alpha := (1.0 - t) * (1.0 - t) * 0.26
		draw_circle(Vector2(origin.x + sway, origin.y - rise), 2.5 + t * 10.0, Color(0.82, 0.83, 0.86, alpha))


func draw_table_chip_stack(center: Vector2, face: Color, count: int) -> void:
	for i in range(count):
		var c := center + Vector2(0, -float(i) * 6.0)
		draw_circle(c + Vector2(1, 3), 17, Color(0.02, 0.03, 0.02, 0.35))
		draw_circle(c, 16, face.darkened(0.35))
		draw_circle(c, 13, face)
		draw_arc(c, 10, 0.0, TAU, 24, Color("#f3e8d0"), 2)
		for pip in range(6):
			var angle := TAU * float(pip) / 6.0
			draw_line(c + Vector2(cos(angle), sin(angle)) * 11.0, c + Vector2(cos(angle), sin(angle)) * 14.0, Color("#f3e8d0"), 2)


## 站在桌后的那群黑影：看不清脸，就那么默默看着（他们不说话，但一直在）
func draw_watchers() -> void:
	var n := int(settings.get("watchers", 6))
	for i in range(n):
		var j1: float = fmod(absf(sin(float(i) * 12.9898)) * 43758.5453, 1.0) # 每人固定的体型/明暗差异
		var j2: float = fmod(absf(sin(float(i) * 78.233)) * 12345.6789, 1.0)
		var x: float = lerpf(90.0, 1175.0, float(i) / maxf(1.0, float(n - 1))) + (j1 - 0.5) * 46.0
		var bob: float = sin(elapsed * 0.7 + float(i) * 1.3) * 4.0 # 轻微起伏，别站成雕像
		var sway: float = sin(elapsed * 0.45 + float(i) * 2.1) * 3.0
		var shoulder_y: float = 152.0 + j2 * 48.0 + bob # 身高差拉大：高的只露头，矮的露出半肩
		var head_r: float = 22.0 + j1 * 14.0
		var body_w: float = 28.0 + j2 * 20.0
		var col := Color(0.04, 0.06, 0.06, 0.5 + j2 * 0.32)
		draw_colored_polygon(PackedVector2Array([ # 肩与小半个身子（下半部分会被 HUD 面板压住）
			Vector2(x - body_w - sway, 360.0),
			Vector2(x - body_w * 0.62, shoulder_y + sway * 0.3),
			Vector2(x + body_w * 0.62, shoulder_y - sway * 0.3),
			Vector2(x + body_w + sway, 360.0),
		]), col)
		panel(Rect2(x - 9, shoulder_y - head_r - 16, 18, 20), col, 6) # 脖子
		draw_set_transform(Vector2(x, shoulder_y - head_r - 18), sway * 0.01, Vector2(1.0, 1.16))
		draw_circle(Vector2.ZERO, head_r, col)
		draw_set_transform(Vector2.ZERO)
		if j1 > 0.35: # 只有一部分人有眼神 —— 更瘆人
			var eye := Color("#e2cd96", 0.26 + j2 * 0.2)
			draw_circle(Vector2(x - head_r * 0.36, shoulder_y - head_r - 22), 2.0, eye)
			draw_circle(Vector2(x + head_r * 0.36, shoulder_y - head_r - 22), 2.0, eye)


## 开场标题封面：对话剧情已移除，原作是打开即开打，这里只留一个视觉封面
func draw_intro() -> void:
	if title_keyart != null:
		draw_texture_rect(title_keyart, Rect2(0, 0, 1280, 800), false)
	else:
		draw_rect(Rect2(0, 0, 1280, 800), Color("#24160f"))
	if cover_font == null:
		cover_font = SystemFont.new()
		cover_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans SC", "PingFang SC"])
		cover_font.font_weight = 700
	var title := String(story.get("title", "账单必须被支付"))
	var lines := [title.left(2), title.substr(2)]
	for i in range(2):
		var baseline := Vector2(83, 293 + 102 * i)
		var size := 112 if i == 0 else 86
		draw_string(cover_font, baseline + Vector2(2, 6), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("#541e10"))
		draw_string(cover_font, baseline, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("#fff0cb") if i == 0 else Color("#ffc362"))
	var hovered := INTRO_RECT.has_point(get_local_mouse_position())
	panel(INTRO_RECT, Color("#ffda86") if hovered else Color("#efad48"), 9, 2, Color("#ffdb90"))
	var label := String(story.get("intro_button", "敲开第一只"))
	draw_string(cover_font, Vector2(88, 518), label, HORIZONTAL_ALIGNMENT_CENTER, INTRO_RECT.size.x, 22, Color("#391e10"))
	draw_string(cover_font, Vector2(88, 573), "任意键开始", HORIZONTAL_ALIGNMENT_CENTER, INTRO_RECT.size.x, 15, Color("#debd92"))

func draw_cover_texture(texture: Texture2D, center: Vector2, longest_side: float) -> void:
	var texture_size := texture.get_size()
	var cover_size := texture_size * (longest_side / maxf(texture_size.x, texture_size.y))
	draw_texture_rect(texture, Rect2(center - cover_size * 0.5, cover_size), false)


## 封面动画用：绕 pivot 旋转/缩放后再把贴图画回原位（pivot 是屏幕坐标里的支点，如握把末端、猪脚底）
func draw_cover_texture_xform(texture: Texture2D, center: Vector2, longest_side: float, pivot: Vector2, rot: float, scl: float, offset := Vector2.ZERO) -> void:
	var texture_size := texture.get_size()
	var cover_size := texture_size * (longest_side / maxf(texture_size.x, texture_size.y))
	draw_set_transform(pivot + offset, rot, Vector2(scl, scl))
	draw_texture_rect(texture, Rect2(center - pivot - cover_size * 0.5, cover_size), false)
	draw_set_transform(Vector2.ZERO)


## ── 开场剧情导入 ──────────────────────────────────────────────────────
## 封面点「开始」后播几页对话（data/story.json 的 intro_pages），逐字显示、点击翻页。
## 存档 story_done：只首次播放；headless / 截图脚本（story_page=99）一律跳过，不挡测试。

func _begin_game() -> void:
	Sound.play("click") # 点封面/按任意键开工
	intro_open = false
	var pages: Array = story.get("intro_pages", [])
	if story_done or pages.is_empty() or DisplayServer.get_name().contains("headless"):
		_story_finish(false)
	else:
		story_active = true
		story_page = 0
		story_t = 0.0
		sync_cursor() # 剧情是模态，箭头要回来点「继续」
	queue_redraw()


func _story_finish(mark_done := true) -> void:
	story_active = false
	story_page = 99
	if mark_done:
		story_done = true
		save_meta()
	_start_tutorial()


func _story_advance() -> void:
	var pages: Array = story.get("intro_pages", [])
	if pages.is_empty():
		_story_finish()
		return
	Sound.play("click", 0.95, 0.5) # 剧情翻页/补完一行字：给一点轻响，别让点击像点空
	var page: Dictionary = pages[clampi(story_page, 0, pages.size() - 1)]
	var full: String = String(page.get("text", ""))
	if story_t < float(full.length()) * 0.022: # 本页还没打完字：这一下先把字补齐
		story_t = float(full.length()) * 0.022
		return
	story_page += 1
	story_t = 0.0
	if story_page >= pages.size():
		_story_finish()


func _story_tick(delta: float) -> void:
	story_t += delta
	queue_redraw()


func _draw_story() -> void:
	# 盖在桌面之上、HUD 之前；整幅压暗，只留对话框和标题，玩家不会误以为能操作
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.02, 0.01, 0.01, 0.80))
	var pages: Array = story.get("intro_pages", [])
	if pages.is_empty():
		return
	var page: Dictionary = pages[clampi(story_page, 0, pages.size() - 1)]
	var who: String = String(page.get("who", ""))
	var full: String = String(page.get("text", ""))
	var shown: String = full.substr(0, clampi(int(story_t / 0.022), 0, full.length()))
	var box := Rect2(150, 430, 980, 250)
	panel(box, Color(0.07, 0.04, 0.02, 0.94), 16, 2, Color("#8a6238"))
	if who != "":
		var tag := Rect2(box.position.x + 26, box.position.y + 20, 120, 34)
		panel(tag, Color("#7a5426"), 6)
		text_center(who, tag.get_center().x, tag.position.y + 7, 19, Color("#ffe6ad"))
	text_wrap_center(shown, 640, box.position.y + 120, 25, box.size.x - 80, Color("#f3e3c2"))
	var next_hint: String = String(story.get("intro_next", "点击继续 / 空格"))
	var blink := 0.55 + 0.45 * sin(story_t * 4.0)
	text_center(next_hint, 640, box.end.y - 34, 15, Color(1, 0.93, 0.75, blink))
	text_center(String(story.get("intro_skip", "Esc 跳过剧情")), 640, box.end.y + 26, 14, Color(1, 1, 1, 0.5))
	text_center("· " + str(story_page + 1) + " / " + str(pages.size()) + " ·", 640, box.position.y - 18, 14, Color("#a28b73"))


## ── 收工结算指引 ──────────────────────────────────────────────────────
## 局内不弹横幅，只在收工结算页根据真实观测点亮「技能树 [K]」或「商店 [T]」按钮。
## 不改任何数值、命中与结算；配置与文案见 data/guides.json 的 day_end。

func _guide_reset() -> void:
	guide_new_pig_hp = 0
	guide_hard_pig_id = ""
	guide_hard_hits = 0
	guide_hard_broken = false


## 结算页推荐：返回 {"target": "skill"/"shop", "text": "..."}；无需指引时返回空字典。
func _guide_day_end_recommend() -> Dictionary:
	var cfg: Dictionary = guide_cfg.get("day_end", {})
	var min_hp := int(guide_cfg.get("prevent", {}).get("min_hp", 10))
	var min_hits := int(cfg.get("min_hits", 2))
	var has_damage_upgrade: bool = hammer_damage_bonus > 0 or int(build.damage_bonus()) > 0 \
		or (shop != null and shop.hammer_base_damage() > 1.0)
	# 1) 买了硬猪却砸不动、又没加过伤害 → 指向技能树的「握力强化」
	if guide_new_pig_hp >= min_hp and guide_hard_hits >= min_hits and not has_damage_upgrade \
			and legacy_level("force") <= 0:
		var dmg := 1.0 + float(hammer_damage_bonus) + float(build.damage_bonus())
		if shop != null:
			dmg *= shop.hammer_base_damage()
		var dmg_str := str(int(dmg)) if is_equal_approx(dmg, floorf(dmg)) else str(snappedf(dmg, 0.1))
		return {
			"target": "skill",
			"text": _guide_fill(String(cfg.get("skill_text", "")), {
				"pig": _guide_pig_label(guide_hard_pig_id), "hp": guide_new_pig_hp, "dmg": dmg_str
			})
		}
	# 2) 遇到硬猪且余额够换高伤锤 → 指向商店道具页
	if score >= int(cfg.get("hammer_at_least", 100)) and shop != null and shop.current_hammer_id == "iron" \
			and guide_new_pig_hp >= min_hp:
		return {"target": "shop", "text": _guide_fill(String(cfg.get("shop_hammer_text", "")), {"score": score})}
	# 3) 还没买过新猪、余额够解锁 → 指向商店存钱罐页
	if unlocked_pig_ids.size() <= 1 and tutorial_done and score >= int(cfg.get("new_pig_at_least", 65)):
		return {"target": "shop", "text": _guide_fill(String(cfg.get("shop_pig_text", "")), {"score": score})}
	return {}


func _guide_fill(template: String, vars: Dictionary) -> String:
	var out := template
	for k in vars.keys():
		out = out.replace("{" + String(k) + "}", str(vars[k]))
	return out


func _guide_pig_label(id: String) -> String:
	for t in settings.get("pig_types", []):
		if t is Dictionary and String(t.get("id", "")) == id:
			return String(t.get("label", "这只猪"))
	return "这只猪"


## 购入新猪时由 ShopPanel 回调：记下血量，重置硬猪观测计数，但不立刻弹横幅。
func guide_on_pig_unlocked(id: String) -> void:
	var hp := 0
	for t in settings.get("pig_types", []):
		if t is Dictionary and String(t.get("id", "")) == id:
			hp = int(t.get("hp", 0))
			break
	if hp >= int(guide_cfg.get("prevent", {}).get("min_hp", 10)):
		guide_new_pig_hp = maxi(guide_new_pig_hp, hp)
		guide_hard_pig_id = id
		guide_hard_hits = 0
		guide_hard_broken = false


## 命中高血猪时由 _strike 回调：只记录「敲了几次仍没碎」。
func _guide_observe_hit(pig: Dictionary, broken_flag: bool) -> void:
	var max_hp := int(pig.get("max_hp", 0))
	if max_hp < int(guide_cfg.get("prevent", {}).get("min_hp", 10)):
		return
	guide_new_pig_hp = maxi(guide_new_pig_hp, max_hp)
	var ptype = pig.get("type", {})
	if ptype is Dictionary:
		guide_hard_pig_id = String(ptype.get("id", guide_hard_pig_id))
	if broken_flag:
		guide_hard_broken = true
	else:
		guide_hard_hits += 1


## ── 新手引导 ──────────────────────────────────────────────────────────
## 对话剧情已在开场播过（data/story.json 的 intro_pages），进游戏后用一条不打断操作的引导把
## 「瞄准 → 蓄力 → 砸碎 → 入账」演一遍。引导文案在 data/story.json 的 tutorial，
## 存档记 tutorial_done 只教第一次。

func _start_tutorial() -> void:
	# 从标题页进入游戏时启动。存档记 tutorial_done：只带第一次，之后直接开打
	if tutorial_done or not bool(story.get("intro_enabled", true)):
		return
	var tut: Dictionary = story.get("tutorial", {})
	if tut.is_empty():
		return
	tutorial_step = 1


func _tutorial_target() -> Dictionary:
	# 教学目标：挑离桌面中心最近、还活着的猪。碎了/被带走了就自动换目标
	var best: Dictionary = {}
	var best_d := 1e12
	for pig in pigs:
		if int(pig.hp) <= 0 or float(pig.respawn) > 0.0:
			continue
		var d: float = pig.position.distance_to(Vector2(640, 430))
		if d < best_d:
			best_d = d
			best = pig
	return best


func _draw_tutorial() -> void:
	# 游戏内新手引导：只在真正游玩、且没有模态界面压顶时出现
	if tutorial_step <= 0 or tutorial_step >= 4 or phase != "playing":
		return
	if bill_open or bill_detail >= 0 or help_open or build.panel_open or shop_open or day_events.is_open() or (shop != null and shop.is_open()):
		return
	var tut: Dictionary = story.get("tutorial", {})
	if tut.is_empty():
		return
	if tutorial_step <= 2:
		var tgt: Dictionary = _tutorial_target()
		if tgt.is_empty():
			return
		var pulse := 0.5 + 0.5 * sin(elapsed * 4.0)
		var r := pig_size() * 0.5 + 14.0 + 6.0 * pulse
		draw_arc(tgt.position, r, 0, TAU, 48, Color(1.0, 0.9, 0.4, 0.85), 4.0)
		draw_arc(tgt.position, r + 10.0, 0, TAU, 48, Color(1.0, 0.9, 0.4, 0.3 + 0.2 * pulse), 2.0)
		var label := String(tut.get("aim", "移动鼠标，瞄准这只猪")) if tutorial_step == 1 else String(tut.get("charge", "别动，锤子会自己砸下去！"))
		_tutorial_banner(label)
		text_center(String(tut.get("skip_hint", "Esc 跳过教学")), 640, 766, 14, Color(1, 1, 1, 0.55))
	else:
		var alpha := clampf(1.0 - (tutorial_t - 2.2) / 1.0, 0.0, 1.0)
		_tutorial_banner(String(tut.get("done", "金币入账！继续敲，攒钱还债")) + "　+" + str(tutorial_gain) + " 金币", alpha)


func _tutorial_banner(label: String, alpha := 1.0) -> void:
	# 顶部教学横幅：半透明黑底金边，不挡操作
	var w := 620.0
	var rect := Rect2(640 - w * 0.5, 92, w, 56)
	panel(rect, Color(0.10, 0.06, 0.03, 0.82 * alpha), 14)
	draw_rect(rect, Color(0.91, 0.72, 0.4, 0.55 * alpha), false, 2.0)
	text_wrap_center(label, 640, rect.position.y + 28.0, 21, w - 70.0, Color(1, 0.94, 0.78, alpha))


func _draw() -> void:
	if desk3d != null:
		desk3d.begin_coin_frame()
	if desk_grip != null:
		desk_grip.hide()
	for vp in pig3d:
		if is_instance_valid(vp.desk_anchor):
			vp.desk_anchor.hide()
	# 视角跟随：背景视差跟随手部微移，制造纵深；敲金币翻面时镜头再拉近聚焦到金币
	var cam_zoom := _gamble_zoom()
	var cam_center := COIN_SLOT.get_center()
	var _cam_parallax := -(hammer_position - Vector2(640.0, 400.0)) * 0.035
	draw_set_transform(_cam_parallax + cam_center * (1.0 - cam_zoom), 0.0, Vector2.ONE * cam_zoom)
	if bg_tex != null: # 西部酒馆全景：多画一圈边距，视差偏移时不露边
		draw_texture_rect(bg_tex, Rect2(-40.0, -40.0, 1360.0, 880.0), false)
		draw_rect(Rect2(-40.0, -40.0, 1360.0, 880.0), Color(0.0, 0.0, 0.0, 0.20)) # 背景压暗减弱：提亮整体层次
	else:
		draw_rect(Rect2(0, 0, 1280, 800), Color("#241610")) # 背景图没读到时用回纯色底
		draw_circle(Vector2(1050, 180), 380, Color("#312012"))
	var shuffle_open: bool = day_events != null and day_events.active == "shuffle"
	if desk3d != null:
		desk3d.set_shuffle_camera(shuffle_open or _gamble_stage_active() or gamble_state == "bet")
		for item in ["DeskDecor", "Clutter"]:
			var props := desk3d.get_node_or_null(item) as Node3D
			if props != null:
				props.visible = not (shuffle_open or _gamble_stage_active() or gamble_state == "bet")
	if shuffle_open:
		draw_set_transform(Vector2.ZERO)
		day_events.place_shuffle_pigs()
		draw_desk(true)
		day_events.draw(self)
		return
	# 命运金币就在敲猪的这张木桌上砸：桌子照常铺，猪/账单/粒子/钱堆/HUD/导航条不画，
	# 只留下注金币和待砸金币，画面聚焦到这一锤上。
	if gamble_state == "bet":
		draw_set_transform(Vector2.ZERO)
		draw_desk(true)
		draw_gamble_spotlight()
		draw_gamble_stake_stack(COIN_SLOT.get_center())
		draw_gamble_bet_ui()
		return
	if _gamble_stage_active():
		draw_set_transform(Vector2.ZERO)
		draw_desk(true)
		draw_gamble_stage() # 暗场聚光 + 玩法提示
		draw_gamble_stake_stack(COIN_SLOT.get_center()) # 下注筹码全程可见，压在飞行金币之下
		if gamble_state == "ready":
			draw_gamble_coin() # 天降落桌的待砸金币
		elif gamble_state == "strike":
			_draw_fate_coin_flat(COIN_SLOT.get_center())
		draw_hammer() # 砸金币时锤子就是光标，必须画
		draw_gamble_flip() # 砸飞/翻面/结果盖在最上层
		return
	draw_watchers() # 桌后那排黑影：画在桌子之前，才像"站在你身后看着"
	if desk3d != null:
		draw_set_transform(Vector2.ZERO)
	draw_desk() # 桌面先铺，后面的 HUD / 猪 / 卡片都在它上面
	draw_desk_smoke() # 烟灰缸那缕烟：跟桌子同一层视差
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE) # 背景层结束，恢复默认变换
	if story_active: # 开场剧情：盖在桌面之上，遮住 HUD，点击翻页
		_draw_story()
		return
	if intro_open:
		draw_intro()
		if shop_open:
			# 技能树从序幕打开：必须盖在序幕上面画出来。否则输入走商店分支、
			# 画面停在序幕 —— 玩家点哪都没反应，像"进不了游戏"（十三轮踩坑）。
			draw_legacy_shop()
		return
	var stamina_max := float(settings.get("stamina_max", 100))
	var low := stamina <= stamina_max * 0.15
	var bar_color := Color("#e06c5c") if low or stamina_flash > 0.0 else Color("#8fd0a8")
	if stamina_flash > 0.0:
		bar_color = Color("#e06c5c").lerp(Color.WHITE, 0.5 * sin(stamina_flash * 40) + 0.5)

	if not intro_open: # 商店按钮：结算面板（finished/bankrupt）上可见
		if phase == "finished" or phase == "bankrupt":
			button(LEGACY_SHOP_RECT, "技能树")
	# 猪的价目表移到底部整行：中部这块只有 220px 宽，四种猪的名字加金额会被账单纸压住
	# 右上角原来写着「目标 ¥120 摆脱破产」+ 一条进度条，去掉了：账单按天无限来、金额逐日涨，
	# 没有清偿完毕的终点，只有余额归零破产。
	# 靠右摆：原来在 x=700，纸叠有 46px 宽、还往上叠 6 层，正好盖住中部那句提示的"中途"两个字。
	# 右侧 996..1078 是空的，放这儿既压不到字，也离右边的账单面板近、语义连贯。
	if combo_count >= 2:
		var fever: int = int(settings.get("combo_threshold_fever", 5))
		var k: float = combo_timer / float(settings.get("combo_window", 1.5))
		var size: int = 28 + minf(combo_count - 2, 6) * 4
		var color: Color = Color("#a4d007") if combo_count >= fever else Color("#efbc72")
		color.a = 0.55 + k * 0.45
		var txt: String = "连击 ×" + str(combo_count)
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		text_at(txt, Vector2(640 - w / 2.0, 268), size, color) # 下移一点，别被顶部信息面板压住
		if combo_count >= fever:
			text_at("狂热！", Vector2(597, 264), 18, Color("#ffe092"))
	for i in range(pigs.size()):
		draw_pig_shaken(pigs[i], i)
	draw_table_money_stack()
	# 先给空中/落桌的撒币铺一层桌面投影：币在飞的时候影子留在下面并且变淡，落定时收紧，
	# 看起来才是钱砸在桌布上，而不是一排金币贴在屏幕上飘。
	for p in particles:
		if desk3d != null or not p.get("coin", false):
			continue
		var gp := Vector2(p.position.x, float(p.get("ground_y", p.position.y)))
		if shake > 0.0:
			gp += Vector2(shake_x, shake_y)
		draw_coin_shadow(gp, 14.0, maxf(0.0, gp.y - p.position.y), minf(1.0, p.life * 2.0), 0.56, 5.0)
	for p in particles:
		var pp: Vector2 = p.position
		if shake > 0.0:
			pp += Vector2(shake_x, shake_y)
		var alpha: float = minf(1.0, p.life * 2.0) # 最后半秒淡出，不然是一堆碎片凭空消失
		if p.coin:
			if desk3d != null:
				desk3d.show_loose_coin(pp, maxf(0.0, float(p.ground_y) - p.position.y),
					12.5, wrapf(p.spin, -PI, PI), p.flat, p.coin_variant == "gold", p.coin_back, alpha, p.spin * 0.57)
				continue
			# 砸猪爆出的撒币金/银、正/反混搭：每枚初相不同，落桌过程持续翻滚
			draw_burst_coin(pp, float(p.get("spin", 0.0)), alpha, 12.5,
				String(p.get("coin_variant", "silver")), bool(p.get("coin_back", false)),
				float(p.get("flat", 0.0)))
			continue
		# 碎片颜色由猪种决定：粉猪陶瓷片 / 木纹猪木屑 / 波点猪奶白瓷片，老粒子走兜底色
		var color: Color = p.get("shard_color", Color("#f4b3b0"))
		var shard_scale := float(p.get("size", 1.0))
		# 每块碎片自己的随机明暗：同一批碎片有深有浅，不再整屏一个色
		var shade := float(p.get("shade", 1.0))
		color = Color(color.r * shade, color.g * shade, color.b * shade)
		color.a = alpha
		draw_set_transform(pp, float(p.get("spin", 0.0)) * 0.6, Vector2.ONE * shard_scale)
		# 每块碎片自己的不规则轮廓，兜底用四边形兼容旧粒子
		var shard := p.get("shape", PackedVector2Array()) as PackedVector2Array
		if shard.is_empty():
			shard = PackedVector2Array([Vector2(-9, -4), Vector2(2, -9), Vector2(10, 1), Vector2(1, 8)])
		draw_colored_polygon(shard, color)
		var style := String(p.get("shard_style", "ceramic"))
		if style == "wood":
			# 木屑：中间一道深色木纹，和粉色瓷片一眼分得开
			var min_x := INF
			var max_x := -INF
			for v in shard:
				min_x = minf(min_x, v.x)
				max_x = maxf(max_x, v.x)
			var grain := Color(color.r * 0.55, color.g * 0.55, color.b * 0.55, alpha * 0.8)
			draw_line(Vector2(min_x + 2.0, 0.0), Vector2(max_x - 2.0, 0.0), grain, 1.4)
		elif style == "dots":
			# 波点瓷片：斑点从猪种 accent 色取，落在碎片内部
			var dot_color: Color = p.get("shard_dot", Color("#d9666b"))
			dot_color.a = alpha
			for d in p.get("dots", []):
				draw_circle(d["pos"], float(d["r"]), dot_color)
		# 断面高光只描 1~2 条边：真碎瓷只有断口发白，全描边反而显得是贴纸
		var edge: Color = p.get("shard_edge", Color("#fff2e2"))
		edge.a = alpha * 0.85
		var n := shard.size()
		if n > 0:
			var e0 := int(absf(float(p.get("spin", 0.0)))) % n
			draw_line(shard[e0], shard[(e0 + 1) % n], edge, 1.5)
			if n > 3:
				draw_line(shard[(e0 + 1) % n], shard[(e0 + 2) % n], edge, 1.0)
		draw_set_transform(Vector2.ZERO)
	# 凑钱关的飘字（+¥18 / 多一张账）要盖在卡面之上，所以那一关留到最后由 draw_collect 自己画。
	if not (phase == "challenge" and card_type == "collect"):
		draw_popups()
	draw_coin_flights()
	build.draw_effects(self) # 卡片2.0：连锁/爆破的闪电连线
	draw_shock_fx() # 电击锤连锁电弧：画在锤子之前，才不会被锤头压住
	draw_toy_fx() # 玩具锤白色冲击圈 / 碎屑
	draw_golden_fx() # 黄金锤白金爆闪 / 金色冲击波：同样压在锤子下面
	# 聚光灯：四周压暗但保留可见环境、桌面中央留一圈更大的亮池，UI 在这之后绘制所以保持清晰。
	# 3D 场景由实际灯光照明，避免再次叠色冲淡阴影。
	if spotlight_tex != null:
		draw_texture_rect(spotlight_tex, Rect2(0, 0, 1280, 800), false)
	if desk3d == null and glow_tex != null:
		draw_texture_rect(glow_tex, Rect2(640 - 560, 400 - 430, 1120, 860), false,
			Color(1.0, 0.84, 0.56, 0.28 * bulb_brightness())) # 暖光池扩大提亮：桌面中央层次更清楚
	draw_stamina_plate(Rect2(18, 18, 214, 56), stamina_max, bar_color)
	# 五条构筑条横排进体力牌和导航条之间的顶部空档，把左侧整列让回桌面/钱堆
	draw_run_build_plate(Rect2(240, 18, 368, 56))
	draw_shop_button() # 技能树/商店/存钱罐/GAME FOR MONEY/重新开始 五项统一导航条
	if Sound.muted:
		text_at("已静音 · M 恢复", Vector2(1090, 754), 14, Color("#b59a7c"))
	elif Sound.music_on:
		text_at("♪ 房间音乐 · J 关", Vector2(1090, 754), 14, Color("#8a7a66"))
	if double_timer > 0.0:
		text_at("双倍中 ×2 剩 " + ("%.0f" % double_timer) + "s", Vector2(1060, 730), 16, Color("#a4d007"))
	panel(Rect2(0, 664, 1280, 136), Color(0.06, 0.09, 0.09, 0.24), 0) # 3D 桌面是暖色，底部说明要压一条暗底才看得清
	if phase == "playing":
		draw_gamble_hint() # 赌徒心理的实时诱导，放在底部信息栏第一行
	var active_names := active_synergy_names()
	if active_names != "暂无":
		text_center(active_names, 640, 714, 15, Color("#ffb86b"))
	button(HELP_BUTTON, "帮助 [H]")
	button(PIGDEX_BUTTON, "图鉴 [G]")
	if _build_button_visible():
		button(BUILD_BUTTON, "本局卡牌 · %d 种 [C]" % (build.levels.size() + build.base_cards.size()))
	if phase == "playing":
		draw_gamble_coin() # 金币是躺在桌上的实物、锤子是悬在桌面上方的手：币先画，锤头永远压在币上
	if cursor_hidden or gamble_state == "strike":
		draw_hammer() # 锤子是光标：只在它真的顶掉了系统箭头时才画（躲催债那关也要看得见自己）
	if charging and phase == "playing":
		# 蓄满提示只留两个字：满蓄时准心旁浮出「重锤」。不做圈、不做力量条。
		# 画在锤子之后：锤子就是光标本体，画在它前面必然被锤头压住。
		var charge_ratio := clampf(charge_t / CHARGE_MAX, 0.0, 1.0)
		if charge_ratio >= CHARGE_DAMAGE_AT:
			text_at("重锤", get_global_mouse_position() + Vector2(52, 6), 14, Color("#ffd76a"))
	if phase == "playing":
		draw_gamble_bet_ui()
	elif phase == "challenge":
		if card_type == "collect":
			draw_collect()
		else:
			escape.draw(self) # 逃跑场面：横版 2D 自绘，不走 3D 舞台（十五轮）
	elif phase != "day_end":
		draw_rect(Rect2(0, 0, 1280, 800), Color(0.04, 0.07, 0.07, 0.78))
		if phase == "card":
			draw_card()
		elif phase == "finished":
			draw_finished()
		else:
			draw_bankrupt()
	draw_pig_tip() # 新猪的说明书：画在猪之上、卡片之下（打开卡片时别挡着）
	# 停电暗化先压：账单是模态界面，不能被房间的明暗闪到、也不该叠一层灰
	draw_blackout()
	if bill_open:
		draw_ledger()
	if bill_detail >= 0:
		draw_bill_detail(bill_detail)
	draw_collection_flash() # 催收警告：只在屏幕边缘画一圈，不挡任何操作
	if phase == "playing":
		card_ui.draw_receipt(self)
	draw_gamble_flip() # 抛硬币的翻面/落定动画，永远盖在最上层
	if not (bill_open or bill_notice_open or bill_detail >= 0): # 账单是模态的，催收横幅让位
		draw_challenge_warning() # 考核预告横幅：压在暗化之上，断电时也看得见“考核要来了”
	_draw_tutorial() # 新手引导画在场景道具之后：教学横幅不能被场景盖住字
	if help_open:
		draw_rect(Rect2(0, 0, 1280, 800), Color(0, 0, 0, 0.75))
		panel(Rect2(190, 190, 900, 420), Color("#37251a"), 16)
		text_center("玩法与操作", 640, 250, 28)
		text_center("鼠标瞄准 · 锤子自己落锤 · B 打开账本还款", 640, 305, 21)
		text_center("B 全部账单    K 技能树    M 静音    J 关音乐    R 重开    1 / 2 / 3 选卡", 640, 348, 18)
		text_center("结清本局全部 " + str(int(bill_data.get("start_count", 24))) + " 张账单即可通关 · 挥空更耗体力", 640, 390, 19)
		var legend_lines := wrap_text_lines(pig_legend(), 42)
		for i in range(mini(3, legend_lines.size())):
			text_center(legend_lines[i], 640, 435 + i * 25, 16, Color("#c9b08a"))
		text_center("敲碎 " + str(broken) + " 只 · 余额 ¥" + str(score), 640, 531, 17)
		text_center("游戏已暂停 · 点击任意位置或按 H / Esc 返回", 640, 575, 16, Color("#efbc72"))
	build.draw_status(self) # 卡片2.0：C 面板提示与构筑清单
	day_events.draw(self) # 天数小游戏弹窗（当铺/赌桌/电话）：盖在一切之上，输入已被转发
	if shop_open:
		draw_legacy_shop() # 技能树：最顶层。商店只在序幕/结算画面打开，不会和小游戏弹窗同时存在
	if phase == "day_end" and not bill_review_active and not bill_open and bill_detail < 0 and not shop_open and (shop == null or not shop.is_open()):
		draw_day_end()
	if bill_notice_open:
		draw_bill_detail(bill_notice_index())
	if bill_review_active and phase == "day_end":
		if bill_review_bill.is_empty():
			draw_bill_review_summary()
		else:
			draw_bill_detail(bill_review_index())
	draw_paid_stamp()


func draw_paid_stamp() -> void:
	if paid_stamp_elapsed < 0.0 or paid_stamp_bill.is_empty():
		return
	var receipt := paid_stamp_rect
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.02, 0.012, 0.008, 0.45))
	draw_bill_paper(receipt, paid_stamp_bill, true, 0.0, 0.0)
	var drop := clampf(paid_stamp_elapsed / 0.32, 0.0, 1.0)
	var ease_drop := 1.0 - pow(1.0 - drop, 3.0)
	var scale := lerpf(2.4, 1.0, ease_drop)
	if paid_stamp_elapsed > 0.32:
		scale = lerpf(1.0, 0.96, clampf((paid_stamp_elapsed - 0.32) / 0.5, 0.0, 1.0))
	var fade := 1.0 if paid_stamp_elapsed < 0.72 else 1.0 - clampf((paid_stamp_elapsed - 0.72) / 0.23, 0.0, 1.0)
	var stamp_center := receipt.get_center() + Vector2(94, 2)
	draw_set_transform(stamp_center, -0.16, Vector2.ONE * scale)
	draw_rect(Rect2(-82, -37, 164, 74), Color(0.68, 0.12, 0.10, 0.95 * fade), false, 5.0)
	draw_rect(Rect2(-75, -30, 150, 60), Color(0.68, 0.12, 0.10, 0.55 * fade), false, 1.5)
	text_center("已付", 0.0, 14.0, 38, Color(0.68, 0.12, 0.10, fade))
	draw_set_transform(Vector2.ZERO)
	text_center("付款成功　¥" + str(paid_stamp_bill.get("amount", 0)), 640, receipt.end.y + 29, 17, Color("#ffe092", fade))

func draw_pig(pig: Dictionary, index: int) -> void:
	if bool(pig.get("wheel_gold", false)):
		_draw_gold_aura(pig) # 金猪的自发光光晕画在身后，和普通猪一眼区分
	# 桌面优先使用项目里的 3D 雕塑猪。
	if use_3d and index < pig3d.size():
		var s := pig_size() / 190.0 # 阴影 / 裂纹 / 抖动幅度都按绘制尺寸等比缩放
		var pos: Vector2 = pig.position + PIG3D_OFFSET
		if pig.flash > 0.0:
			pos.x += sin(pig.flash * 90) * 8 * s
		if pig.hop > 0.0:
			pos.y -= sin(pig.hop / 0.24 * PI) * 26 * s # 受击向上跳起
		if desk3d != null:
			var gold := bool(pig.get("wheel_gold", false))
			var squash := _gold_squash_scale(pig) if gold else Vector2.ONE
			pig3d[index].place_on_desk(desk3d, pos, pig_size() / 2.9 / 90.0, squash)
			draw_set_transform(pos)
			if gold:
				draw_arc(Vector2.ZERO, pig_size() * 0.5, 0.0, TAU, 44, Color(1, 0.8, 0.3, 0.55), 2.5)
			draw_set_transform(Vector2.ZERO)
			return
		var pig_lift := 0.0 # 受击跳起时影子变淡变大，落地收紧
		if pig.hop > 0.0:
			pig_lift = sin(pig.hop / 0.24 * PI) * 26.0 * s
		draw_soft_contact_shadow(pig.position + Vector2(0, 43 * s), 62 * s, pig_lift, 0.25)
		if bool(pig.get("wheel_gold", false)): # 金猪：压扁回弹形变 + 暖黄描边，走专属分支
			var sq := _gold_squash_scale(pig)
			draw_set_transform(pos, 0.0, sq)
			draw_texture_rect(pig3d[index].get_texture(),
				Rect2(Vector2(-pig_size() / 2.0, -pig_size() / 2.0), Vector2(pig_size(), pig_size())), false)
			draw_arc(Vector2.ZERO, pig_size() * 0.5, 0.0, TAU, 44,
				Color(1.0, 0.8, 0.3, 0.5 + 0.25 * sin(elapsed * 5.0 + float(pig.seed))), 2.5)
			draw_set_transform(Vector2.ZERO)
			return
		var rect := Rect2(pos - Vector2(pig_size() / 2.0, pig_size() / 2.0), Vector2(pig_size(), pig_size()))
		draw_texture_rect(pig3d[index].get_texture(), rect, false)
		return
	draw_pig_flat(pig)


## 贴图猪（AI 西部素材）：移动时按 hop_phase 正弦弹跳 —— 视觉上移 = -abs(sin) × 跳高，
## 落地瞬间（sin 过零点附近）短暂挤压（0.9 / 1.08），空中轻微拉伸（1.05）；
## 被敲中的大跳（hop > 0）、受击抖动、死亡淡出都沿用原参数。
func draw_pig_sprite(pig: Dictionary, tex: Texture2D) -> void:
	var t: Dictionary = pig.get("type", {})
	var side := pig_size() * pig_scale(t) # 贴图最长边的绘制长度：跟整体尺寸与猪种体型走
	var k := side / PIG3D_SIZE # 阴影 / 裂纹 / 抖动幅度按绘制尺寸等比缩放（沿用原 3D 路径）
	var pos: Vector2 = pig.position + PIG3D_OFFSET
	if pig.flash > 0.0:
		pos.x += sin(pig.flash * 90) * 8 * k
	var squash := Vector2.ONE
	if pig.hp > 0:
		var spd: float = pig.velocity.length()
		var bounce := absf(sin(float(pig.get("hop_phase", 0.0))))
		var hop_h := lerpf(20.0, 28.0, clampf(spd / 160.0, 0.0, 1.0)) # 快猪跳高一点
		pos.y -= bounce * hop_h * k
		if bounce < 0.25: # 落地瞬间：短暂挤压
			squash = Vector2(1.08, 0.9)
		else: # 空中：轻微拉伸
			squash = Vector2(1.0, 1.0 + 0.05 * bounce)
	if pig.hop > 0.0:
		pos.y -= sin(pig.hop / 0.24 * PI) * 26 * k # 受击向上跳起（大跳，沿用原参数）
	var pig_lift := 0.0 # 受击跳起时影子变淡变大，落地收紧
	if pig.hop > 0.0:
		pig_lift = sin(pig.hop / 0.24 * PI) * 26.0 * k
	draw_soft_contact_shadow(pig.position + Vector2(0, 43 * k), 62 * k, pig_lift, 0.25)
	var ts := tex.get_size()
	var fit := side / maxf(ts.x, ts.y) # 最长边对齐 side，等比缩放，不拉坏素材比例
	var flip := 1.0 if bool(pig.get("left", true)) else -1.0 # 素材朝左画；往右走时镜像
	if pig.flash > 0.0:
		var compression := sin(clampf(float(pig.flash) / 0.14, 0.0, 1.0) * PI)
		squash *= Vector2(1.0 + 0.34 * compression, 1.0 - 0.38 * compression)
	pos.y += (1.0 - squash.y) * side * 0.5 # 以脚为轴挤压：中心下移，脚底保持贴地
	draw_set_transform(pos, 0.0, Vector2(flip * squash.x * fit, squash.y * fit))
	draw_texture(tex, -ts / 2.0)
	draw_set_transform(Vector2.ZERO)
	var dmg: int = int(pig.get("max_hp", 2)) - int(pig.hp) # 挨了几锤就画几道裂：金猪能裂两道
	draw_set_transform(pos, 0.0, Vector2(flip * k, k))
	_draw_pig_cracks(dmg, 1.0, Color(String(t.get("color", "#f2999b"))))
	draw_set_transform(Vector2.ZERO)

## 釉面裂痕：暗色裂缝本体 + 上缘高光，颜色跟着猪体色走。
## 之前是固定灰紫色折线（#985f69、宽 3），像贴纸浮在 3D 猪上面；
## 现在用体色压暗/提亮做双层细线 + 自然分叉，读起来像瓷釉开裂的凹痕。
func _draw_pig_cracks(dmg: int, s: float, body: Color) -> void:
	if dmg < 1:
		return
	# 低对比、细线：像瓷釉表面浅浅开了一道缝，不是画在脸上的粗折线。
	# 位置放在两侧脸颊（避开眼睛/鼻子/投币口），裂纹短而带小分叉。
	var dark := body.darkened(0.42)
	dark.a = 0.60
	var light := body.lightened(0.26)
	light.a = 0.38
	var main_crack := PackedVector2Array([
		Vector2(-44, -18), Vector2(-37, -8), Vector2(-42, 3), Vector2(-31, 14)])
	var branch_a := PackedVector2Array([Vector2(-37, -8), Vector2(-27, -12)])
	var branch_b := PackedVector2Array([Vector2(-42, 3), Vector2(-49, 10)])
	var second := PackedVector2Array([
		Vector2(31, -20), Vector2(24, -9), Vector2(33, 1), Vector2(25, 15)])
	var branch_c := PackedVector2Array([Vector2(24, -9), Vector2(16, -14)])
	var lines: Array = [main_crack, branch_a, branch_b]
	if dmg >= 2:
		lines.append(second)
		lines.append(branch_c)
	for raw in lines:
		var pts := PackedVector2Array()
		for p in raw:
			pts.append(p * s)
		draw_polyline(pts, dark, 1.8 * s, true)
		var hi := PackedVector2Array()
		for p in pts:
			hi.append(p + Vector2(-1.2, -1.2) * s)
		draw_polyline(hi, light, 0.8 * s, true)


## 2D 回退版（headless / pig_3d: false）：形状照旧，但颜色与大小跟着种类走
func draw_pig_flat(pig: Dictionary) -> void:
	var t: Dictionary = pig.get("type", {})
	var sc := pig_scale(t) * (pig_size() / PIG3D_SIZE) # 2D 回退也跟着整体尺寸缩
	var body := Color(String(t.get("color", "#f0b6b5")))
	if bool(t.get("glass", false)):
		body.a = float(t.get("alpha", 0.42)) # 玻璃罐：罐壁半透明，看得见里面
	var dark := Color(String(t.get("accent", "#d9959a")))
	var eye := Color(String(t.get("eye", "#433b3a")))
	var pos: Vector2 = pig.position
	if pig.flash > 0.0:
		pos.x += sin(pig.flash * 90) * 8
	if pig.hop > 0.0:
		pos.y -= sin(pig.hop / 0.24 * PI) * 26 # 受击向上跳起
	var scale_y := 1.0 - 0.08 * sin(elapsed * 2 + pig.seed)
	draw_set_transform(pos, 0, Vector2(sc, sc * scale_y))
	var flat_lift := 0.0
	if pig.hop > 0.0:
		flat_lift = sin(pig.hop / 0.24 * PI) * 26.0
	draw_soft_contact_shadow(pos + Vector2(0, 43 * sc), 75 * sc, flat_lift, 0.25)
	draw_set_transform(pos, 0, Vector2(sc, sc * scale_y))
	draw_line(Vector2(-64, -5), Vector2(-88, -16), dark.lightened(0.25), 8)
	draw_arc(Vector2(-88, -24), 9, 0.0, PI * 1.6, 16, dark.lightened(0.25), 5)
	draw_rect(Rect2(-44, 34, 18, 22), dark.darkened(0.15))
	draw_rect(Rect2(28, 34, 18, 22), dark.darkened(0.15))
	draw_set_transform(pos, 0, Vector2(1.25 * sc, sc * scale_y))
	draw_circle(Vector2.ZERO, 56, dark)
	if bool(t.get("glass", false)): # 玻璃罐：先把里面那堆钱画上，再盖一层半透明的罐壁
		for i in range(5):
			draw_circle(Vector2(-28 + i * 14, 12 - (i % 2) * 9), 8, Color("#d9a441"))
	var body_col := body
	if float(pig.get("zap_t", 0.0)) > 0.0: # 电击锤连锁：2D 回退形象同样闪蓝
		body_col = body.lerp(pig.get("zap_color", Color(0.62, 0.86, 1.0)), clampf(float(pig.get("zap_t", 0.0)) / 0.45, 0.0, 1.0))
	elif pig.flash > 0.0:
		body_col = Color("#ffe5d3")
	draw_circle(Vector2(0, -5), 52, body_col)
	draw_set_transform(pos, 0, Vector2(sc, sc * scale_y))
	if bool(t.get("striped", false)): # 搪瓷条纹：2D 回退版画几条竖道就够认了
		var stp := Color(String(t.get("stripe", "#4f7d8c")))
		for i in range(3):
			draw_line(Vector2(-34 + i * 24, -40), Vector2(-34 + i * 24, 34), stp, 11)
	draw_colored_polygon(PackedVector2Array([Vector2(23, -39), Vector2(39, -69), Vector2(53, -32)]), dark.lightened(0.2))
	draw_colored_polygon(PackedVector2Array([Vector2(-13, -45), Vector2(0, -71), Vector2(17, -44)]), dark.lightened(0.2))
	draw_line(Vector2(-21, -32), Vector2(8, -34), Color("#81595f"), 5)
	draw_circle(Vector2(31, -13), 5, eye)
	draw_circle(Vector2(33, -15), 1.5, Color.WHITE)
	draw_set_transform(pos + Vector2(53, 10) * sc, 0, Vector2(1.15 * sc, 0.8 * sc * scale_y))
	draw_circle(Vector2.ZERO, 23, dark)
	draw_circle(Vector2(-8, 1), 3.5, Color("#8e5b69"))
	draw_circle(Vector2(8, 1), 3.5, Color("#8e5b69"))
	draw_set_transform(pos, 0, Vector2(sc, sc * scale_y))
	var dmg: int = int(pig.get("max_hp", 2)) - int(pig.hp)
	_draw_pig_cracks(dmg, 1.0, body)
	draw_set_transform(Vector2.ZERO)

## 第一次遇到某种猪时那句说明：横在桌面顶上，不挡猪也不挡底部说明
func draw_pig_tip() -> void:
	if tip_text == "":
		return
	var w: float = font.get_string_size(tip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 44
	var a: float = minf(1.0, tip_timer / 0.4) # 最后 0.4 秒淡出
	var bg := Color(0.06, 0.09, 0.09, 0.82)
	bg.a *= a
	panel(Rect2(640 - w / 2.0, 246, w, 42), bg, 10)
	var col := Color("#e7c98a")
	col.a = a
	text_center(tip_text, 640, 275, 18, col)


func draw_pig_shaken(pig: Dictionary, index: int) -> void:
	var sh: Vector2 = Vector2(shake_x, shake_y) if shake > 0.0 else Vector2.ZERO
	if sh.is_zero_approx():
		if pig.hp > 0:
			draw_pig(pig, index)
		else:
			draw_set_transform(pig.position)
			draw_arc(Vector2.ZERO, 36, 0, TAU, 32, Color("#765d45"), 2)
			draw_set_transform(Vector2.ZERO)
		return
	if pig.hp > 0:
		var saved: Vector2 = pig.position
		pig.position = saved + sh
		draw_pig(pig, index)
		pig.position = saved
	else:
		draw_set_transform(pig.position + sh)
		draw_arc(Vector2.ZERO, 36, 0, TAU, 32, Color("#765d45"), 2)
		draw_set_transform(Vector2.ZERO)

const ARM_ANCHOR := Vector2(1540, 1010) # 黑影持锤者的手从画面右下伸进来（屏幕外）
## 手上路暂时关掉：程序化堆出来的手不像手，先让锤子自己浮着；等有更好的画法（比如剪影贴图）再打开
const SHOW_HAND := false


## 锤子（SHOW_HAND 为 true 时，会有一只从画外伸进来的黑影手攥着它）
## 鼠标停在一个按钮上时要把锤子"举起来"：系统光标已经藏了，锤子是唯一的指针，
## 它要是正好压住按钮，玩家就看不见自己在点什么。
func _build_button_visible() -> bool:
	return phase == "playing" and gamble_state == "none" and (not build.levels.is_empty() or not build.base_cards.is_empty())


func ui_hover_at(p: Vector2) -> bool:
	if _build_button_visible() and BUILD_BUTTON.has_point(p):
		return true
	if HELP_BUTTON.has_point(p) or help_open:
		return true
	if PIGDEX_BUTTON.has_point(p) or pigdex_open: # 底部图鉴按钮同理：悬停要还回箭头
		return true
	if RESET_RECT.has_point(p):
		return true
	if (phase == "card" or phase == "finished" or phase == "bankrupt") and CONTINUE_RECT.has_point(p):
		return true
	return BILL_NAV_RECT.has_point(p) or SKILL_TREE_BUTTON_RECT.has_point(p) or SHOP_NAV_RECT.has_point(p) or PIGDEX_NAV_RECT.has_point(p) or BAG_NAV_RECT.has_point(p) \
		or GAME_MONEY_RECT.has_point(p) or bill_open or bill_detail >= 0 or bill_review_active \
		or (phase == "day_end" and (DAY_END_SHOP_RECT.has_point(p) or DAY_END_SKILL_RECT.has_point(p) or DAY_END_PAY_RECT.has_point(p) or DAY_END_NEXT_RECT.has_point(p))) # 点功能按钮或翻账本时手本来就该放下


## 手臂跟随：整条手+锤像从屏幕右下角伸出来的胳膊，绕着锤头（打击面）转 ——
## 鼠标在桌上走到哪，胳膊就指向哪：鼠标靠左，手臂被拉平（手往右下倒）；鼠标靠右，手收得竖直。
## 位置驱动（不是靠甩鼠标的速度），所以鼠标停着不动时手也保持一个自然角度，不会自己"回正变死"。
## 锤头圆面是旋转中心，判定点始终钉在 AIM_OFFSET 处，转动不影响瞄准。
const HAMMER_ARM_ANCHOR := Vector2(1120.0, 830.0) # 手臂基点：屏幕右下画外（手臂从这里伸进来）
const HAMMER_LEAN_NEUTRAL := Vector2(640.0, 430.0) # 鼠标在这附近时是美术资产默认姿态（角度 0）
const HAMMER_LEAN_MAX := 0.85 # 绕打击面最多转约 ±49°，再大手臂会甩出画外
const HAMMER_LEAN_GAIN := 2.4 # 方位角放大倍数：基点偏在右下角，靠左时角变化偏小，放大后左右摆幅才对称
func update_hammer_lean(delta: float) -> void:
	var to_mouse := hammer_position - HAMMER_ARM_ANCHOR
	var neutral := HAMMER_LEAN_NEUTRAL - HAMMER_ARM_ANCHOR
	var target := wrapf(to_mouse.angle() - neutral.angle(), -PI, PI) * HAMMER_LEAN_GAIN
	target = clampf(target, -HAMMER_LEAN_MAX, HAMMER_LEAN_MAX)
	hammer_lean = lerp_angle(hammer_lean, target, minf(1.0, delta * 12.0)) # 约 0.1 秒跟上鼠标，不生硬也不拖沓

func _hammer_contact_clearance(point: Vector2) -> float:
	var target := strike_target(point)
	if target.is_empty():
		return 0.02
	return 0.02 + 1.48 * pig_size() / 2.9 / 90.0 * pig_scale(target.type)


## 手+锤是独立透明视口，和 3D 猪没有深度交互。锤头压着的猪由 _hammer_contact_clearance 抬高，
## 但拳头在锤头下方约 110px，压到别的猪身上时没人抬它 —— 整只手就从猪身里穿过去了。
## 所以额外检查拳头落点：只要有猪在拳头底下，就把整只手一起抬到那猪头顶之上。
func _hand_clearance(anchor: Vector2, angle: float, k: float, lift: float) -> float:
	var result := _hammer_contact_clearance(anchor)
	var face := anchor + Vector2(42.0 * lift * lift, -clampf(anchor.y - 58.0, 60.0, 165.0) * lift)
	var fist := face + Vector2(0.041, 0.238).rotated(angle) * 380.0 * k
	for pig in pigs:
		if pig.hp <= 0:
			continue
		if hit_offset(fist, pig) > 1.15:
			continue
		result = maxf(result, 0.02 + 1.48 * pig_size() / 2.9 / 90.0 * pig_scale(pig.type))
	return result


## 背包切换锤子：替换桌面 3D 模式实际驱动的手+锤模型（desk_grip）。
## hammer3d.set_hand_model 只换独立光标视口，桌面模式走这里；path 传空恢复默认铁锤。
func set_hammer_hand_model(path: String) -> void:
	var target := path if path != "" else Hammer3DScript.GRIP_ASSET
	if target == _desk_grip_path and is_instance_valid(desk_grip):
		return
	if desk3d == null:
		return # 2D/headless 模式没有桌面 3D 握锤
	if not ResourceLoader.exists(target):
		push_warning("握锤模型缺失：" + target)
		return
	var scene := load(target) as PackedScene
	if scene == null:
		return
	if is_instance_valid(desk_grip):
		desk_grip.hide()
		desk_grip.queue_free()
	desk_grip = null
	var grip := scene.instantiate() as Node3D
	if grip == null:
		return
	grip.hide()
	(grip3d if grip3d != null else desk3d).add_child(grip)
	desk_grip = grip
	_desk_grip_path = target
	if target.contains("golden"):
		Hammer3DScript._tune_golden(grip) # 黄金锤是无贴图白模：给金色材质，避免发灰发黑
	_rebuild_grip_low_table()


## 预计算：模型绕打击面转到每个仰角时，最低顶点比打击面低多少（只跟局部 x/y 有关；
## 绕竖直轴的转向不改变高度）。按 0.01 的 dx 分格只留每格最低 dy，避免逐帧扫几十万顶点。
func _rebuild_grip_low_table() -> void:
	_grip_low_table = PackedFloat32Array()
	if desk_grip == null:
		return
	var face := Hammer3DScript.FACE_CENTER
	const BINS := 800
	const X_MIN := -4.0
	const BIN_SCALE := 100.0
	var low_dy := PackedFloat32Array()
	low_dy.resize(BINS)
	low_dy.fill(INF)
	var low_dx := PackedFloat32Array()
	low_dx.resize(BINS)
	for node in desk_grip.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.size() <= Mesh.ARRAY_VERTEX:
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var stride := 1 if verts.size() <= 120000 else 4 # 高面数换装模型抽样，安全间隙兜住误差
			var i := 0
			while i < verts.size():
				var v := verts[i]
				var dx := v.x - face.x
				var dy := v.y - face.y
				var b := int((dx - X_MIN) * BIN_SCALE)
				if b >= 0 and b < BINS and dy < low_dy[b]:
					low_dy[b] = dy
					low_dx[b] = dx
				i += stride
	_grip_low_table.resize(91)
	for deg in range(91):
		var th := deg_to_rad(float(deg))
		var c := cos(th)
		var sn := sin(th)
		var best := INF
		for b in range(BINS):
			if low_dy[b] == INF:
				continue
			var val := low_dx[b] * c + low_dy[b] * sn
			if val < best:
				best = val
		_grip_low_table[deg] = -best if best != INF else 0.0


func _grip_low_at(elevation_deg: float) -> float:
	if _grip_low_table.is_empty():
		return 0.0
	var d := clampf(elevation_deg, 0.0, 90.0)
	var i := mini(int(floor(d)), 89)
	return lerpf(_grip_low_table[i], _grip_low_table[i + 1], d - float(i))


func draw_hammer() -> void:
	var over := ui_hover_at(get_local_mouse_position())
	# 身体先带动手腕，锤头稍后加速。角度和位移共用落地时刻。
	var lift := 0.0
	var elevation := 14.0
	if swing > 0.0:
		var t := swing_duration - swing # 所有锤子统一时间轴
		if t < SWING_RAISE:
			lift = smoothstep(0.0, SWING_RAISE, t)
			elevation = lerpf(14.0, 76.0, lift)
		elif t < SWING_CONTACT:
			var d := (t - SWING_RAISE) / SWING_DROP
			lift = 1.0 - pow(d, 1.45)
			elevation = 76.0 * (1.0 - d * d)
		elif t < SWING_CONTACT + SWING_HOLD:
			elevation = 0.0
		else:
			var r := clampf((t - SWING_CONTACT - SWING_HOLD) / SWING_SETTLE, 0.0, 1.0)
			lift = 0.12 * sin(PI * r) * (1.0 - r)
			elevation = 14.0 * smoothstep(0.0, 0.65, r) + 16.0 * sin(PI * r) * (1.0 - r)
	var angle := -0.42 + hammer_lean * 0.36 - lift * 0.13
	var k := (0.68 if over else 1.0) * (1.0 + 0.16 * lift)
	var anchor := hammer_position + AIM_OFFSET
	if over:
		anchor += Vector2(58, 46)
	const HS := 380.0
	var face_uv := Vector2(0.385, 0.345)
	var fist_uv := Vector2(0.426, 0.583)
	var shared := desk_grip != null and not _gamble_stage_active()
	if shared:
		if _grip_cam != null and desk3d._cam != null:
			_grip_cam.global_transform = desk3d._cam.global_transform
			_grip_cam.fov = desk3d._cam.fov
			_grip_cam.force_update_transform()
		var clearance := _hand_clearance(anchor, angle, k, lift)
		var scl := 0.85 if over else 1.24
		var contact := Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT)
		var pose := Basis(Vector3.UP, -angle) * Basis(Vector3.RIGHT, deg_to_rad(elevation)) * contact
		pose = pose.scaled(Vector3.ONE * scl)
		var surface := desk3d._surface_y()
		var y := surface + clearance + 1.55 * lift
		# 仰角越大，手+柄越容易被转到桌面以下：按该仰角的最低点把整件垫高到桌面上方（角度不变）。
		var safe_y := surface + GRIP_SAFE_GAP + _grip_low_at(elevation) * scl
		y = maxf(y, safe_y)
		var point := desk3d.at_height(anchor + Vector2(42.0 * lift * lift, -clampf(anchor.y - 58.0, 60.0, 165.0) * lift), y)
		desk_grip.transform = Transform3D(pose, point - pose * Hammer3DScript.FACE_CENTER)
		desk_grip.show()
	elif hammer3d != null:
		var projected: PackedVector2Array = hammer3d.pose_strike(deg_to_rad(elevation))
		face_uv = projected[0]
		fist_uv = projected[1]
	var height := clampf(anchor.y - 58.0, 60.0, 165.0)
	var face := anchor + Vector2(42.0 * lift * lift, -height * lift)
	var grip_pivot := face - (face_uv - fist_uv).rotated(angle) * HS * k
	if shared:
		# 手+锤在独立透明视口，绘制顺序压在钱堆/小猪之后：锤子悬在桌面上方，不该被桌上物件切穿。
		if grip3d != null:
			draw_set_transform(Vector2.ZERO)
			draw_texture(grip3d.get_texture(), Vector2.ZERO)
	elif not over:
		draw_hammer_shadow(face, grip_pivot, -0.42 * lift)
	if impact_timer > 0.0:
		var progress := 1.0 - impact_timer / 0.18
		var radius := lerpf(9.0, 48.0 if impact_broken else 30.0, progress)
		var color := Color(1.0, 0.85, 0.48, (1.0 - progress) * 0.85)
		draw_arc(impact_position, radius, 0.0, TAU, 32, color, 3.0 * (1.0 - progress) + 1.0, true)
		for i in range(6):
			var direction := Vector2.RIGHT.rotated(float(i) * TAU / 6.0 + 0.2)
			draw_line(impact_position + direction * radius * 0.6, impact_position + direction * (radius + 9.0), color, 2.0, true)
	if shared:
		return
	if hammer3d != null: # 3D 锤：独立透明视口的立体锤光标（贴图锤已退役，hammer_tex 只留给序幕封面）
		draw_set_transform(grip_pivot, angle, Vector2(k, k))
		draw_texture_rect(hammer3d.get_texture(),
			Rect2(-fist_uv.x * HS, -fist_uv.y * HS, HS, HS), false)
		draw_set_transform(Vector2.ZERO)
		if SHOW_HAND:
			draw_shadow_arm(grip_pivot + Vector2(19, 74).rotated(angle))
			draw_shadow_fist(grip_pivot, angle)
		return
	# 贴图锤备用路径（hammer3d 缺失时）：face 已在外层算好，同样按绕肩圆弧摆位
	var pivot := face - Vector2(-60.0, -48.0).rotated(angle)
	if SHOW_HAND:
		draw_shadow_arm(pivot + Vector2(19, 74).rotated(angle))
	draw_set_transform(pivot, angle, Vector2(k, k))
	panel(Rect2(11, -2, 17, 100), Color("#5e412f"), 6)
	panel(Rect2(8, -5, 15, 98), Color("#c59859"), 5)
	panel(Rect2(-42, -30, 108, 47), Color("#172323"), 9)
	panel(Rect2(-47, -37, 108, 47), Color("#9aafb0"), 9)
	draw_line(Vector2(-35,-27), Vector2(44,-27), Color("#d7e1d8"), 4)
	draw_set_transform(Vector2.ZERO)
	if SHOW_HAND:
		draw_shadow_fist(pivot + Vector2(19, 74).rotated(angle), angle) # 拳头画在锤子之上，才像真的攥着柄


## 手+锤投在桌面上的影子：统一光源=画面正上方吊灯(俯视)，影子落在物体正下方、不横偏。
## 由锤头真实位置(face)和拳头位置(grip)驱动——抬锤时锤头走到哪影子就跟到哪，不是钉在命中点。
## 形状按锤子的真实轮廓拆三段：锤头椭圆影 + 锤柄带 + 拳头椭圆影，都贴桌、顺锤身朝向。
## 抬锤越高影子越淡越大越散，落锤收紧。画在锤本体之前(桌面层)。
func draw_hammer_shadow(face: Vector2, grip: Vector2, arc: float) -> void:
	var lift := clampf(absf(arc) / 0.42, 0.0, 1.0) * 70.0 # 抬锤越高影子越散
	var fade := clampf(lift / 70.0, 0.0, 1.0)
	var grow := 1.0 + fade * 0.28
	var a: float = lerp(0.26, 0.10, fade)
	# 俯视光源：影子只在物体正下方一点点，不往右下拖（之前往右下偏是用了侧光的逻辑）
	var drop := Vector2(0.0, lerp(9.0, 20.0, fade))
	# 锤柄带：从锤头到拳头的一条压扁暗带，顺着两者连线（锤身朝向）
	var mid := (face + grip) * 0.5 + drop
	draw_set_transform(mid, 0.0, Vector2(1.0, 0.34))
	draw_limb(face - mid, grip - mid, 30.0 * grow, 44.0 * grow, Color(0.04, 0.026, 0.015, a * 0.72))
	draw_set_transform(Vector2.ZERO)
	# 锤头椭圆影 + 拳头椭圆影：绑真实位置，抬锤跟着走；拳头影略小、略淡
	# 内部 draw_soft_contact_shadow 已自带正下方 drop，这里不再额外叠加，保持三段对齐
	draw_soft_contact_shadow(face, 42.0 * grow, lift, 0.30, 1.0)
	draw_soft_contact_shadow(grip, 30.0 * grow, lift, 0.30, 0.85)


## 一段肢体：从 a 到 b 的锥形胶囊（起点粗 → 终点细），两端补圆当关节
func draw_limb(a: Vector2, b: Vector2, wa: float, wb: float, col: Color) -> void:
	var n := Vector2(-(b - a).y, (b - a).x).normalized()
	draw_colored_polygon(PackedVector2Array([
		a + n * wa * 0.5, b + n * wb * 0.5, b - n * wb * 0.5, a - n * wa * 0.5,
	]), col)
	draw_circle(a, wa * 0.5, col)
	draw_circle(b, wb * 0.5, col)


## 一根弯着的手指：指根粗 → 指节鼓出（bend 越大拱得越厉害）→ 指尖细，再压一道关节纹
func draw_finger_bent(base: Vector2, tip: Vector2, w: float, bend: float, col: Color, seam: Color) -> void:
	var mid := base.lerp(tip, 0.46) + Vector2(0.0, bend) # 指节：往下拱，手指才是弯的
	draw_line(base, mid, col, w)
	draw_line(mid, tip, col, w * 0.84) # 指尖略细
	draw_circle(mid, w * 0.54, col)
	draw_circle(tip, w * 0.42, col)
	var perp := Vector2(-(tip - base).y, (tip - base).x).normalized() * w * 0.36
	draw_line(mid + perp, mid - perp, seam, 2) # 指关节那道横纹


## 从画外伸进来的手臂：上臂粗、前臂收细，再加一道边缘光（纯黑会糊成一坨）
func draw_shadow_arm(grip: Vector2) -> void:
	var elbow := (ARM_ANCHOR + grip) * 0.5 + Vector2(-60, 46)
	var arm := Color(0.04, 0.06, 0.06, 0.86)
	var rim := Color("#f2e2c0", 0.2)
	var wrist := grip + Vector2(24, 16) # 手腕偏右侧接进来，别把柄尾盖掉
	draw_limb(ARM_ANCHOR, elbow, 84, 60, arm) # 上臂
	draw_limb(elbow, wrist, 60, 44, arm) # 前臂：往手腕收细
	var perp := Vector2(-(wrist - elbow).y, (wrist - elbow).x).normalized()
	draw_line(wrist + perp * 23, wrist - perp * 23, Color(0.1, 0.13, 0.13, 0.45), 3) # 袖口褶皱
	draw_line(elbow + perp * 28, wrist + perp * 21, rim, 3) # 前臂上缘的边缘光
	draw_line(ARM_ANCHOR + perp * 40, elbow + perp * 28, rim, 3)


## 攥住锤柄的手：手腕 → 掌根 → 掌背（先垫一层暗）→ 四根弯指绕在柄上 → 拇指斜压 → 边缘光
func draw_shadow_fist(grip: Vector2, angle: float) -> void:
	var skin := Color("#2b221d") # 手背：暗暖棕。比手臂亮一档 —— 手在桌灯下，人还在暗处
	var finger_col := Color("#1f1915") # 手指背光，比手背更暗
	var shade := Color("#120d0b", 0.8) # 掌心 / 掌指关节的暗部
	var seam := Color("#55463a", 0.55) # 指缝与关节纹
	var rim := Color("#f0d8ab", 0.45) # 边缘光：一圈亮边，手才不会糊成一坨
	var hand_scale := Vector2(1.42, 1.34) # 第一人称视角的手本来就该占画面
	draw_set_transform(grip, angle, hand_scale)
	draw_limb(Vector2(8, 80), Vector2(4, 44), 40, 54, Color("#151110")) # 手腕：先是一段黑影
	draw_limb(Vector2(6, 52), Vector2(3, 34), 46, 48, skin) # 靠近手背处过渡到肤色
	draw_set_transform(grip, angle, hand_scale * Vector2(1.12, 1.0))
	draw_circle(Vector2(2, 20), 34, shade) # 掌心暗部
	draw_set_transform(grip, angle, hand_scale * Vector2(1.06, 0.97))
	draw_circle(Vector2(1, 18), 30, skin) # 掌背
	draw_set_transform(grip, angle, hand_scale)
	draw_line(Vector2(-20.0, -38.0), Vector2(-17.0, 20.0), shade, 4) # 掌指关节那道折痕
	var lens := [50.0, 48.0, 43.0, 36.0] # 食指最长，小指最短
	var ys := [-32.0, -17.0, -2.0, 13.0] # 间距≈指宽：四指并排握住，不该挤成一片
	for i in range(4): # 四指横过锤柄，每根都往下拱一点（握的真实感全在这个弯曲上）
		var w := 14.0 - float(i) * 0.5
		var base := Vector2(-22.0, ys[i] - 2.0)
		var tip := Vector2(-22.0 + lens[i], ys[i] + 14.0) # 指尖往掌心勾下去，才像"扣住"而不是"贴着"
		draw_finger_bent(base, tip, w, 4.5, finger_col, seam)
		# 指缝是暗的（光进不去）：亮指背 + 暗指沟，手指才分得开
		draw_line(base + Vector2(6.0, w * 0.62), tip + Vector2(-4.0, w * 0.62), Color(0.03, 0.02, 0.02, 0.78), 4.0)
		var mx: float = -22.0 + float(lens[i]) * 0.46
		draw_line(Vector2(mx - 9.0, ys[i] - 6.0), Vector2(mx + 9.0, ys[i] - 7.0), rim, 2.5) # 指节凸起处一小段高光
		draw_line(Vector2(-18.0, ys[i] - 9.0), Vector2(-5.0, ys[i] - 8.5), Color(rim, 0.22), 2.0) # 指根一小段
	draw_finger_bent(Vector2(-16.0, 30.0), Vector2(6.0, -20.0), 17.0, -5.0, finger_col, seam) # 拇指：从掌根绕到柄前，压住食指
	draw_line(Vector2(-2.0, -16.0), Vector2(-12.0, 18.0), Color(seam, 0.6), 2) # 虎口那道缝
	draw_line(Vector2(-13.0, 22.0), Vector2(4.0, -24.0), rim, 2.5) # 拇指上缘
	for i in range(2): # 手背上两道极淡的肌腱：从腕部往指根发散
		draw_line(Vector2(3.0 + float(i) * 4.0, 38.0), Vector2(-16.0 + float(i) * 9.0, -18.0), Color(rim, 0.1), 2.0)
	draw_set_transform(Vector2.ZERO)

## 卡片外壳：投影 + 描边 + 顶部卡头条（标题在卡内，不再浮在卡片上方）
func card_shell(title: String, accent: Color) -> void:
	panel(Rect2(CARD_RECT.position + Vector2(2, 9), CARD_RECT.size + Vector2(14, 14)), Color(0.05, 0.03, 0.01, 0.55), 22) # 投影
	panel(Rect2(CARD_RECT.position + Vector2(-3, -3), CARD_RECT.size + Vector2(6, 6)), Color("#3a2412"), 20) # 深棕做旧描边
	var inner := CARD_RECT.grow(-5)
	panel(inner, Color("#e6d3a3"), 16) # 牛皮纸卡面（做旧）
	panel(inner.grow(-7), Color("#efe0bd"), 13) # 内圈亮纸边
	draw_rect(inner.grow(-7), Color("#8a2f24"), false, 2.0) # 复古红细描边
	panel(Rect2(inner.position.x + 7, inner.position.y + 7, inner.size.x - 14, 44), Color("#8a2f24"), 10) # 复古红标题带
	text_center(title, CARD_RECT.get_center().x, inner.position.y + 37, 24, Color("#f7e8c8"))
	text_at('♠', inner.position + Vector2(13, 27), 18, Color("#2a2018")) # 四角花色
	text_at('♥', Vector2(inner.end.x - 29, inner.position.y + 27), 18, Color("#8a2f24"))
	text_at('♥', Vector2(inner.position.x + 13, inner.end.y - 12), 18, Color("#8a2f24"))
	text_at('♠', Vector2(inner.end.x - 29, inner.end.y - 12), 18, Color("#2a2018"))


## 卡片中间的圆形徽章，放主数字（金额 / ×2），比纯文字更醒目
func card_badge(accent: Color, value: String, size: int) -> void:
	var c := Vector2(CARD_RECT.get_center().x, CARD_RECT.position.y + 110)
	draw_circle(c, 48, Color("#7a4f18")) # 复古金徽章
	draw_circle(c, 42, Color("#c9973f"))
	draw_arc(c, 42, 0.0, TAU, 32, Color("#f0c96a"), 3)
	draw_arc(c, 35, 0.0, TAU, 32, Color("#8a5a1a"), 1.5)
	text_center(value, c.x, c.y + size * 0.36, size, Color("#fff6e2"))


func draw_card() -> void:
	if card_type == "reward" and card_offers.size() == 3:
		draw_upgrade_choices()
		return
	var t := clampf(card_pop / 0.16, 0.0, 1.0)
	var s := 0.9 + 0.1 * (1.0 - pow(1.0 - t, 3.0)) # 弹出：0.9 → 1.0，ease-out
	draw_set_transform(CARD_RECT.get_center() * (1.0 - s), 0.0, Vector2(s, s))
	var title := "账单到期"
	var accent := Color("#efbc72")
	var label := "开始应付"
	var hint := "也可按空格开始"
	if card_type == "reward":
		title = "奖励卡"
		accent = Color("#8fd05a")
		label = "收下奖励"
		hint = "也可按空格收下"
	elif card_type == "double":
		title = "双倍卡"
		accent = Color("#ffd166")
		label = "收下"
		hint = "也可按空格收下"
	elif card_type == "dodge":
		accent = Color("#e8836b") # 催债比账单更"危险"，用偏红的橙
	card_shell(title, accent)
	if card_type == "reward":
		card_badge(accent, "+¥" + str(int(settings.reward_card_amount)), 32)
		text_center("直接到账", 640, 490, 20, Color("#c7d5e0"))
	elif card_type == "double":
		card_badge(accent, "×2", 52)
		text_center("接下来 " + str(int(settings.double_duration)) + " 秒", 640, 480, 19, Color("#c7d5e0"))
		text_center("敲猪收益翻倍", 640, 504, 19, Color("#c7d5e0"))
	elif card_type == "collect":
		card_badge(accent, "¥" + str(bill_amount), 32)
		text_center(str(int(settings.get("collect_rounds", 4))) + " 轮 · 每轮 "
			+ str(int(collect_round_seconds())) + " 秒", 640, 464, 18, Color("#c7d5e0"))
		text_center("摆钱凑整 · 点一张路子", 640, 486, 18, Color("#c9b08a"))
		text_center("代价会跟着钱一起记上", 640, 508, 16, Color("#e7a6a4"))
	else: # dodge
		card_badge(accent, "¥" + str(bill_amount), 32)
		text_center("限时 " + str(int(bill_time)) + " 秒", 640, 464, 18, Color("#c7d5e0"))
		text_center("夺门而逃 · 鼠标上下躲", 640, 486, 18, Color("#c9b08a"))
		text_center("被抓满 3 次就失败", 640, 508, 16, Color("#e7a6a4"))
	button(CONTINUE_RECT, label, true, accent)
	text_center(hint, 640, 652, 17, Color("#b1c0b8"))
	draw_set_transform(Vector2.ZERO)


func draw_upgrade_choices() -> void:
	card_ui.draw_choices(self, UPGRADE_CARD_RECTS)

## —— 顶部 HUD：一条酒馆木梁，上面钉四块统一小铜牌 ——
## 统一的容器感是 HUD 不显廉价的关键：同一底色、同一铜边、同一两级字号。

func draw_beam(rect: Rect2) -> void:
	panel(rect, Color("#2e1d12"), 12)
	# 上下沿各压一条受光/背光，木梁才有圆边体积
	panel(Rect2(rect.position.x + 8, rect.position.y + 3, rect.size.x - 16, 6), Color("#3d2a18"), 3)
	panel(Rect2(rect.position.x + 8, rect.end.y - 9, rect.size.x - 16, 6), Color("#1e1209"), 3)
	draw_rect(rect.grow(-2), Color("#4a3018"), false, 2.0)


func draw_hud_plate(rect: Rect2) -> void:
	panel(rect, Color("#1f130b"), 10)
	draw_rect(rect.grow(-2.5), Color("#8a6a42"), false, 1.6)
	draw_line(rect.position + Vector2(8, 5), rect.position + Vector2(rect.size.x - 8, 5),
		Color(0.85, 0.70, 0.45, 0.22), 1.5) # 左上一线受光


func balance_coin_total(balance: float) -> int:
	# 1 枚硬币 = ¥1：余额多少就摞多少枚，不再用对数压缩成 1~12 枚的"假币"。
	# 砸猪赚到的钱因此看得见一枚一枚落到钱堆上；超出桌面容量后封顶，¥ 数字照常显示真实余额。
	if balance <= 0.0:
		return 0
	return clampi(int(floor(balance)), 0, PILE_MAX_COINS)


## 第 index 枚硬币落在第几摞、第几层：先从左往右把 24 摞各摞到 50 枚；
## 一排放满后不再开新排，余下的硬币轮流往上加，整排一起长高。
func pile_stack_of(index: int) -> Vector2i:
	var row_coins := PILE_COINS_PER_STACK * PILE_MAX_STACKS
	if index < row_coins:
		return Vector2i(index / PILE_COINS_PER_STACK, index % PILE_COINS_PER_STACK)
	var extra := index - row_coins
	return Vector2i(extra % PILE_MAX_STACKS, PILE_COINS_PER_STACK + extra / PILE_MAX_STACKS)


## 最高一摞的层数：决定层距压缩到多少，保证摞顶不顶进顶部 HUD。
func pile_tallest_layers(total: int) -> int:
	var layers := PILE_COINS_PER_STACK
	if total > PILE_COINS_PER_STACK * PILE_MAX_STACKS:
		layers += ceili(float(total - PILE_COINS_PER_STACK * PILE_MAX_STACKS) / float(PILE_MAX_STACKS))
	return mini(layers, PILE_MAX_LAYERS)


## 层距：50 枚以内保持 1.7px；继续往上摞时压缩层距，最高一摞的顶边固定停在 y≈104。
func pile_layer_step(total: int) -> float:
	return clampf(86.0 / float(maxi(1, pile_tallest_layers(total) - 1)), 0.58, PILE_LAYER_STEP)


func coin_slot_pos(index: int, total: int = 0) -> Vector2:
	var slot := pile_stack_of(index)
	return PILE_ORIGIN + Vector2(float(slot.x) * PILE_STACK_GAP, -float(slot.y) * pile_layer_step(total))


func draw_table_money_stack() -> void:
	# 桌边钱堆：真实硬币，1 枚 = ¥1，50 枚一摞、一排 24 摞；一排满了继续向上摞。
	# 逐枚绘制 pile_coins_shown（它以 PILE_FILL_RATE 追平余额），所以砸猪时能看见硬币一枚一枚摞上去。
	var shown := int(pile_coins_shown)
	var step := pile_layer_step(shown)
	if shown > 0:
		var stacks := mini(
			PILE_MAX_STACKS,
			ceili(float(mini(shown, PILE_COINS_PER_STACK * PILE_MAX_STACKS)) / float(PILE_COINS_PER_STACK))
		)
		for stack in range(stacks):
			# 贴桌阴影：往右下拖出的投影 + 底缘接触暗弧，整摞硬币像压在 3D 桌面上而不是浮着
			var base := PILE_ORIGIN + Vector2(float(stack) * PILE_STACK_GAP, 0.0)
			var layers := clampi(shown - stack * PILE_COINS_PER_STACK, 1, PILE_COINS_PER_STACK)
			draw_coin_pile_shadow(base, PILE_COIN_RADIUS, float(layers - 1) * step)
		for index in range(shown):
			var slot := pile_stack_of(index)
			var is_top := index == shown - 1
			# 钱堆金银相间：每三枚夹一枚银币，一眼能看出两种钱
			var coin_variant := "silver" if index % 3 == 1 else "gold"
			var radius := PILE_COIN_RADIUS + (coin_land_pulse * 1.6 if is_top else 0.0)
			var pos := PILE_ORIGIN + Vector2(
				float(slot.x) * PILE_STACK_GAP,
				-float(slot.y) * step
			)
			draw_balance_coin(pos, radius, is_top, coin_variant)
	# ¥ 数字：没铺满时贴着最新一摞的实际高度；铺满后固定在最右一摞上方
	var label_x := PILE_ORIGIN.x
	var label_layers := 0
	if shown <= PILE_COINS_PER_STACK * PILE_MAX_STACKS:
		var last_stack := maxi(0, (shown - 1) / PILE_COINS_PER_STACK)
		label_x = PILE_ORIGIN.x + float(last_stack) * PILE_STACK_GAP
		label_layers = clampi(shown - last_stack * PILE_COINS_PER_STACK, 0, PILE_COINS_PER_STACK)
	else:
		label_x = PILE_ORIGIN.x + float(PILE_MAX_STACKS - 1) * PILE_STACK_GAP
		label_layers = pile_tallest_layers(shown)
	var label_y := (
		PILE_ORIGIN.y
		- float(maxi(0, label_layers - 1)) * step
		- PILE_COIN_RADIUS
		- 14.0
	)
	text_fit_center("¥" + str(score), label_x, label_y, 18, 100.0, Color("#ffe092"))


func draw_balance_coin(center: Vector2, radius: float, is_top: bool, variant := "gold") -> void:
	# 钱堆用真 3D 俯角渲染的平躺帧：椭圆币面 + 前缘侧壁厚度。
	# 上一枚盖住下一枚的币面，只露出下面那条侧壁 —— 摞起来才是真的硬币叠硬币。
	var flat_frames: Array = coin_flat_frames.get(variant, [])
	if flat_frames.size() == 2 and flat_frames[0] != null:
		var d: float = radius * 2.0 * (256.0 / 223.0) # 贴图 256px 中币径约 223px
		draw_set_transform(center, 0.0, Vector2.ONE)
		draw_texture_rect(flat_frames[0], Rect2(-d * 0.5, -d * 0.5, d, d), false, GOLD_COIN_TINT if variant == "gold" else Color.WHITE)
		draw_set_transform(Vector2.ZERO)
		return
	var viewport: SubViewport = coin3d_silver if variant == "silver" else coin3d_gold
	if viewport == null:
		_draw_balance_coin_2d(center, radius, is_top)
		return
	var d2: float = radius * 2.0 * (256.0 / 230.0)
	var tex := viewport.get_texture()
	draw_set_transform(center, 0.0, Vector2(1.0, 0.48))
	draw_texture_rect(tex, Rect2(-d2 * 0.5, -d2 * 0.5, d2, d2), false)
	draw_set_transform(Vector2.ZERO)


func _draw_balance_coin_2d(center: Vector2, radius: float, is_top: bool) -> void:
	draw_set_transform(center, 0.0, Vector2(1.0, 0.48))
	draw_circle(Vector2(0, 2.0), radius, Color("#805013"))
	draw_circle(Vector2.ZERO, radius * 0.92, Color("#d69a29"))
	draw_circle(Vector2(0, -0.5), radius * 0.73, Color("#ffe18a"))
	draw_arc(Vector2(0, -0.5), radius * 0.60, -2.9, -0.7, 10, Color("#fff0ae"), 1.1)
	if is_top:
		draw_line(Vector2(-2.5, 0.0), Vector2(2.5, 0.0), Color("#a8742a"), 1.0)
	draw_set_transform(Vector2.ZERO)


func spawn_balance_coin_flight(origin: Vector2, value: int, requested_count := 3) -> void:
	if value <= 0:
		return
	var displayed_total := balance_coin_total(hud_coin_balance)
	var pending_count := coin_flights.size()
	var target_total := balance_coin_total(float(score))
	# 币枚数随金额档位走：低档少、高档多（大额时撒一大把），但不超过总值且给个上限防卡顿
	var count := clampi(requested_count, 1, mini(value, 16))
	var assigned := 0
	var silver_index := randi_range(0, count - 1) # 银币落点每轮随机，不再总是最右那枚
	for i in range(count):
		var portion := int(value / count) if i < count - 1 else value - assigned
		assigned += portion
		var slot := mini(displayed_total + pending_count + i, maxi(0, target_total - 1))
		var target := coin_slot_pos(maxi(0, slot), target_total)
		# 桌面落点：绕猪一圈径向散开（而不是排成整齐的横排），每枚角度/距离/先后都随机，
		# 看起来像金币从碎掉的罐子里向四周崩出来再落桌。
		var base_ang := randf() * TAU
		var ang := base_ang + TAU * (float(i) / float(count)) + randf_range(-0.32, 0.32)
		var radius := randf_range(95.0, 205.0) # 弹得更远：从猪位置向四周崩开再落桌
		var table_spot: Vector2 = origin + Vector2(
			cos(ang) * radius,
			sin(ang) * radius * 0.58 + 30.0 # 纵向压扁贴合桌面透视，整体略偏下
		) + Vector2(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0))
		coin_flights.append({
			"from": origin + Vector2(randf_range(-14.0, 14.0), randf_range(-12.0, 6.0)),
			"table_spot": table_spot,
			"to": target, "value": portion, "elapsed": 0.0,
			"variant": "silver" if i == silver_index else "gold", # 每把里一枚银，位置随机
			"table_spin": randf_range(0.0, TAU), # 落桌朝向随机整圈：每枚币躺下时的方向/正反都不一样
			"back": randf() < 0.5, # 正反面随机混搭
			"duration": randf_range(1.25, 1.6),
			"delay": randf_range(0.0, 0.26), # 弹出先后每轮随机，不再固定 0/1/2 顺序
			"arc": randf_range(62.0, 132.0),
			"spin": randf_range(0.0, TAU),
			"spin_speed": randf_range(12.0, 18.0),
			"pop_height": randf_range(58.0, 108.0),
			"return_arc": randf_range(85.0, 140.0)
		})


func update_coin_flights(delta: float) -> void:
	coin_land_pulse = maxf(0.0, coin_land_pulse - delta * 3.5)
	for i in range(coin_flights.size() - 1, -1, -1):
		var flight: Dictionary = coin_flights[i]
		flight["elapsed"] = float(flight.get("elapsed", 0.0)) + delta
		if float(flight["elapsed"]) >= float(flight["duration"]) + float(flight.get("delay", 0.0)):
			hud_coin_balance = minf(float(score), hud_coin_balance + float(flight["value"]))
			coin_land_pulse = 0.34
			Sound.play("deposit", randf_range(0.95, 1.08), 0.25)
			coin_flights.remove_at(i)
		else:
			coin_flights[i] = flight
	if hud_coin_balance > float(score):
		hud_coin_balance = float(score)
	if coin_flights.is_empty():
		var difference := float(score) - hud_coin_balance
		hud_coin_balance = move_toward(hud_coin_balance, float(score), maxf(1.0, absf(difference) * delta * 2.2))
	# 钱堆逐枚追平余额：赚的钱一枚一枚摞上去（花钱时一枚一枚撤下来），而不是整堆瞬间变样。
	# 基础速度 PILE_FILL_RATE 保证"看得清一枚一枚落定"；余额差很大时按比例提速，免得大额入账拖好几秒。
	var pile_target := float(balance_coin_total(hud_coin_balance))
	if pile_coins_shown < pile_target:
		var gain_rate := maxf(PILE_FILL_RATE, (pile_target - pile_coins_shown) * 1.6)
		pile_coins_shown = minf(pile_target, pile_coins_shown + gain_rate * delta)
	elif pile_coins_shown > pile_target:
		var drop_rate := maxf(PILE_FILL_RATE * 4.0, (pile_coins_shown - pile_target) * 6.0)
		pile_coins_shown = maxf(pile_target, pile_coins_shown - drop_rate * delta)


func draw_coin_flights() -> void:
	## 三段式：弹出（小抛物线落桌）→ 桌上躺一拍（币面朝上，明显可见）→ 弧线飞向钱堆
	var visuals: Array[Dictionary] = []
	for flight in coin_flights:
		var delay := float(flight.get("delay", 0.0))
		var raw_t := (float(flight["elapsed"]) - delay) / float(flight["duration"])
		if raw_t <= 0.0:
			continue # 还没轮到这枚弹出
		var t := clampf(raw_t, 0.0, 1.0)
		var start: Vector2 = flight["from"]
		var finish: Vector2 = flight["to"]
		var spin := float(flight["spin"]) + t * float(flight["duration"]) * float(flight.get("spin_speed", 16.0))
		var rest_spin := float(flight.get("table_spin", 0.0)) # 落地后的平躺角度
		var land_blend := 0.0 # 0=飞行翻滚，1=已倒下贴桌
		var pos: Vector2
		var ground: Vector2 = pos # 币正下方的桌面投影点
		var lift := 0.0 # 离桌高度：越高影子越淡越大
		if flight.has("table_spot"):
			var table_spot: Vector2 = flight["table_spot"]
			var pop_t := 0.34 # 弹出段结束：落在桌上（拉长翻滚滞空，不再一闪就躺平）
			var rest_t := 0.66 # 桌面停留段结束：起飞（停留占比拉长，看得清币面）
			if t < pop_t:
				var raw_k := t / pop_t
				var arc := float(flight.get("pop_height", 42.0)) * 4.0 * raw_k * (1.0 - raw_k)
				ground = start.lerp(table_spot, raw_k * 0.86)
				pos = ground + Vector2(0.0, -arc)
				lift = arc
				land_blend = 0.45 * smoothstep(0.7, 1.0, raw_k)
			elif t < rest_t:
				var settle := (t - pop_t) / (rest_t - pop_t)
				var bounce := settle / 0.42 if settle < 0.42 else (settle - 0.42) / 0.21
				var peak := 0.16 if settle < 0.42 else 0.035
				lift = float(flight["pop_height"]) * peak * maxf(0.0, 4.0 * bounce * (1.0 - bounce))
				ground = start.lerp(table_spot, 1.0 - 0.14 * pow(1.0 - settle, 2.0))
				pos = ground + Vector2.UP * lift
				land_blend = lerpf(0.45, 1.0, smoothstep(0.0, 0.75, settle))
			else:
				var k2 := (t - rest_t) / (1.0 - rest_t)
				var eased := 1.0 - pow(1.0 - k2, 2.0)
				var return_arc := float(flight.get("return_arc", 90.0))
				var control := table_spot.lerp(finish, 0.5) + Vector2(0.0, -return_arc)
				pos = table_spot * (1.0 - eased) * (1.0 - eased) + control * 2.0 * (1.0 - eased) * eased + finish * eased * eased
				ground = table_spot.lerp(finish, eased) # 影子沿桌面走直线，币身走拱线
				lift = 2.0 * return_arc * (1.0 - eased) * eased
				# 离开桌面重新翻滚：起飞前 25% 从平躺姿态平滑翻起，避免角度突跳
				land_blend = 1.0 - smoothstep(0.0, 0.25, k2)
		else:
			# 旧数据兜底：无桌面落点时保持原来的单段弧线
			var eased := 1.0 - pow(1.0 - t, 2.0)
			var arc := float(flight["arc"])
			var control := start.lerp(finish, 0.5) + Vector2(0.0, -arc)
			pos = start * (1.0 - eased) * (1.0 - eased) + control * 2.0 * (1.0 - eased) * eased + finish * eased * eased
			ground = start.lerp(finish, eased)
			lift = 2.0 * arc * (1.0 - eased) * eased
		# 飞行中持续翻滚，落地末段沿最短角度差倒向平躺；回飞钱堆时重新翻滚
		var spin_delta := fmod(rest_spin - spin + PI, TAU)
		if spin_delta < 0.0:
			spin_delta += TAU
		spin_delta -= PI
		var render_spin: float = spin + spin_delta * land_blend
		if desk3d != null:
			# 以落桌时刻为旋转零点，避免翻面过程中突然反转。
			var spin_speed := float(flight.get("spin_speed", 16.0))
			render_spin = (t - clampf(t, 0.45, 0.66)) * float(flight.duration) * spin_speed
		# 透视大小：越靠桌面近端（y 越大）币略大、远端略小，散币才有前后层次
		var depth := clampf((ground.y - 320.0) / 310.0, 0.0, 1.0)
		visuals.append({
			"pos": pos, "spin": render_spin, "ground": ground, "lift": lift, "yaw": rest_spin,
			"flatness": land_blend, "radius": lerpf(17.2, 21.2, depth),
			"variant": String(flight.get("variant", "gold")), "back": bool(flight.get("back", false))
		})
	# 先画所有贴桌投影再画币，避免后一枚的影子盖住前一枚币面
	if desk3d == null:
		for v in visuals:
			var vr := float(v["radius"])
			draw_coin_shadow(v["ground"], vr, float(v["lift"]), 1.0, 0.56, 5.0)
	for v in visuals:
		if desk3d != null:
			desk3d.show_loose_coin(v.pos, v.lift, v.radius, v.spin, v.flatness, v.variant == "gold", v.back, 1.0, v.yaw)
			continue
		draw_burst_coin(v["pos"], float(v["spin"]), 1.0, float(v["radius"]), String(v["variant"]), bool(v["back"]), float(v["flatness"]))


## 通用柔和接触阴影：三层同心椭圆（外淡内深），贴桌、跟着物体走、边缘不硬。
## 供猪脚 / 手+锤 / 道具共用，比单层 draw_circle(0.27) 更有重量感、又不像一团死黑。
## ground=桌面落点，radius=基准半径，lift=离桌高度(0 贴桌→越大影子越淡越散)，squash=纵向压扁比。
func draw_soft_contact_shadow(ground: Vector2, radius: float, lift: float, squash: float, strength := 1.0) -> void:
	var fade := clampf(lift / 70.0, 0.0, 1.0)
	var grow := 1.0 + fade * 0.30
	var drop: float = lerp(6.0, 20.0, fade)
	var a: float = lerp(0.30, 0.09, fade) * clampf(strength, 0.0, 1.0)
	draw_set_transform(ground + Vector2(0.0, drop), 0.0, Vector2(1.0, squash))
	draw_circle(Vector2.ZERO, radius * grow * 1.20, Color(0.05, 0.035, 0.02, a * 0.30)) # 外层柔和散开
	draw_circle(Vector2.ZERO, radius * grow, Color(0.04, 0.026, 0.015, a * 0.62)) # 中层
	draw_circle(Vector2.ZERO, radius * grow * 0.70, Color(0.03, 0.02, 0.012, a)) # 接触核心最深
	draw_set_transform(Vector2.ZERO)


func draw_coin_shadow(ground: Vector2, coin_radius: float, lift: float, alpha_scale := 1.0, rest_squash := 0.40, rest_drop := 8.0) -> void:
	## 硬币贴桌接触阴影：停留时阴影紧贴币底（只露出一圈深弧），币像坐实在桌面上；
	## 弹起/回飞时阴影下移、变大、变淡。之前中心下移 16px 会在币底和影子之间留一道亮缝，看着像悬浮。
	## rest_squash/rest_drop 供落桌金币传入与压扁币面匹配的椭圆比例和贴合下移量。
	var fade := clampf(lift / 70.0, 0.0, 1.0)
	var drop: float = lerp(rest_drop, 20.0, fade)
	var y_squash: float = lerp(rest_squash, 0.26, fade)
	var radius: float = coin_radius * (1.10 + fade * 0.30)
	var a: float = lerp(0.34, 0.08, fade) * clampf(alpha_scale, 0.0, 1.0)
	draw_set_transform(ground + Vector2(1.0, drop), 0.0, Vector2(1.0, y_squash))
	draw_circle(Vector2.ZERO, radius * 1.16, Color(0.05, 0.035, 0.02, a * 0.34)) # 外层柔和
	draw_circle(Vector2.ZERO, radius, Color(0.04, 0.026, 0.015, a * 0.62)) # 中层
	draw_circle(Vector2.ZERO, radius * 0.72, Color(0.03, 0.02, 0.012, a)) # 接触核心：币正下方最深
	draw_set_transform(Vector2.ZERO)


## 硬币摞的落桌阴影：按桌面台灯方向（左上照、右下投影）拖出柔影，
## 再在币柱底缘压一圈最深的接触暗弧，让整摞硬币像实实在在坐在 3D 桌面上。
## ground = 最底一枚硬币的中心，height = 币柱高度（越高投影拖得越长）。
func draw_coin_pile_shadow(ground: Vector2, radius: float, height: float) -> void:
	var stretch := clampf(height / 90.0, 0.0, 1.0)
	var rx := radius * (1.42 + stretch * 0.38)
	var ry := radius * (0.58 + stretch * 0.20)
	var dir := Vector2(6.0 + stretch * 11.0, 8.0 + stretch * 8.0)
	var shadow_center := ground + dir * 0.62
	draw_set_transform(shadow_center, 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx * 1.26, Color(0.03, 0.02, 0.012, 0.16))
	draw_circle(Vector2.ZERO, rx * 0.96, Color(0.025, 0.016, 0.010, 0.30))
	draw_circle(Vector2.ZERO, rx * 0.66, Color(0.02, 0.013, 0.008, 0.46))
	draw_set_transform(Vector2.ZERO)
	# 币柱底缘接触暗弧：画在硬币之前，硬币盖住上半，只露出底边一圈深色压痕
	draw_set_transform(ground + Vector2(2.0, 5.5), 0.0, Vector2(1.0, 0.44))
	draw_circle(Vector2.ZERO, radius * 1.06, Color(0.02, 0.013, 0.008, 0.58))
	draw_set_transform(Vector2.ZERO)


func draw_stamina_plate(rect: Rect2, stamina_max: float, bar_color: Color) -> void:
	draw_hud_plate(rect)
	# 闪电图标
	var b := rect.position + Vector2(14, 14)
	draw_colored_polygon(PackedVector2Array([
		b + Vector2(10, 0), b + Vector2(2, 14), b + Vector2(8, 14),
		b + Vector2(4, 26), b + Vector2(16, 11), b + Vector2(9, 11), b + Vector2(15, 0)
	]), bar_color)
	text_at("体力", rect.position + Vector2(40, 30), 13, Color("#c9b08a"))
	var num := str(int(stamina)) + " / " + str(int(stamina_max))
	var nw := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	text_at(num, Vector2(rect.end.x - 12.0 - nw, rect.position.y + 30), 13, Color("#e8f5e0"))
	var bar := Rect2(rect.position.x + 14, rect.position.y + 38, rect.size.x - 28, 15)
	panel(bar, Color("#120c07"), 7)
	draw_rect(bar.grow(-1), Color("#5a4126"), false, 1.2)
	var fill_w := bar.size.x * clampf(stamina / stamina_max, 0.0, 1.0)
	panel(Rect2(bar.position, Vector2(fill_w, bar.size.y)), bar_color, 6)
	# 低体力警戒刻度（15%）：条内嵌一道亮线，掉到线左就发红
	var tick_x := bar.position.x + bar.size.x * 0.15
	draw_line(Vector2(tick_x, bar.position.y - 1.0), Vector2(tick_x, bar.end.y + 1.0),
		Color("#ffe092"), 1.5)


## 五条分支的当前数值 + 归一化比例。比例只用来画条，数值才是给玩家看的真数。
## 卡片、商店锤子、跨局技能树的加成都会汇到同一处，所以条长和数值永远对得上。
func build_branch_values() -> Array[Dictionary]:
	var stamina_cap := float(settings.get("stamina_max", 100.0))
	var lucky_bonus := 0.10 if build.level("lucky") >= 2 else (0.05 if build.level("lucky") == 1 else 0.0)
	var crit := clampf(crit_chance(1) + lucky_bonus, 0.0, 1.0)
	var damage := 1 + hammer_damage_bonus
	var income: float = earnings_multiplier * build.income_multiplier()
	var base_cooldown := float(settings.get("swing_cooldown", 0.4)) * swing_cooldown_mul()
	var saved_cooldown := maxf(0.0, base_cooldown - build.cooldown(self))
	return [
		{"text": str(int(stamina_cap)), "ratio": clampf((stamina_cap - 80.0) / 100.0, 0.0, 1.0)},
		{"text": str(int(round(crit * 100.0))) + "%", "ratio": clampf(crit / 0.40, 0.0, 1.0)},
		{"text": "伤害 " + str(damage), "ratio": clampf(float(damage - 1) / 8.0, 0.0, 1.0)},
		{"text": "×" + String.num(income, 2), "ratio": clampf((income - 1.0) / 1.5, 0.0, 1.0)},
		{"text": "−" + String.num(saved_cooldown, 2) + "s", "ratio": clampf(saved_cooldown / 0.35, 0.0, 1.0)},
	]


## 本局构筑：五条细进度条横排在顶部空档（体力牌右侧、导航条左侧）。
## 选卡时对应分支闪白一下，玩家能立刻看出"这一张加到了哪条属性、条变长多少"。
func draw_run_build_plate(rect: Rect2) -> void:
	draw_hud_plate(rect)
	var values: Array[Dictionary] = build_branch_values()
	var pad := 10.0
	var gap := 6.0
	var group_w := (rect.size.x - pad * 2.0 - gap * 4.0) / 5.0
	for i in range(BUILD_BRANCH_NAMES.size()):
		var flash := float(build.branch_flash[i])
		var color: Color = BUILD_BRANCH_COLORS[i]
		var group_x := rect.position.x + pad + float(i) * (group_w + gap)
		var label_y := rect.position.y + 27.0
		text_at(BUILD_BRANCH_NAMES[i], Vector2(group_x, label_y), 12,
			color.lerp(Color.WHITE, flash * 0.6))
		var value := String(values[i]["text"])
		var value_width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		text_at(value, Vector2(group_x + group_w - value_width, label_y), 11,
			Color("#e8dcc0").lerp(Color.WHITE, flash))
		var bar := Rect2(group_x, rect.position.y + 34.0, group_w, 8.0)
		panel(bar, Color("#120c07"), 4)
		var ratio := float(build_bars[i])
		if ratio > 0.01:
			panel(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)),
				color.lerp(Color.WHITE, flash * 0.35), 3)
		if flash > 0.0:
			draw_rect(bar.grow(1.0), Color(1.0, 0.95, 0.80, 0.55 * flash), false, 1.0)


func draw_date_plate(rect: Rect2) -> void:
	draw_hud_plate(rect)
	var head := Rect2(rect.position.x + 11, rect.position.y + 8, rect.size.x - 22, 17)
	panel(head, Color("#8a3030"), 5)
	text_center("第 " + str(game_day) + " 天", head.get_center().x, head.end.y - 4.0, 11, Color("#ffe0d0"))
	text_center(format_game_date(game_day), rect.get_center().x, rect.end.y - 11.0, 19, Color("#ffe092"))


## 催收预警牌：一块用麻绳挂在梁上的小木牌。只报信、不可点 —— 躲债只由条件触发，
## 这块牌子告诉玩家"房东还有多远来堵门"。房租还清就剩一块灰牌晃着。
## 上门那一瞬间（collection_flash>0）牌子绕挂钉来回晃，晃幅随脉冲衰减。
func draw_collect_board() -> void:
	if phase != "playing":
		return
	var rent_tag := _collection_bill_tag()
	var rent_due := not rent_tag.is_empty()
	var cap := int(bills_fx.number("collection", "max_triggers_per_run", 3))
	var left := maxi(0, cap - bills_fx.collection_count)
	var gap := maxi(0, int(ceilf(bills_fx.collection_next - earned_total))) if rent_due else 0
	var threshold := maxf(1.0, bills_fx.number("collection", "progress_threshold", 100.0))
	var imminent := rent_due and left > 0 and float(gap) <= threshold * 0.3
	var rect := COLLECT_BOARD_RECT
	var pivot := Vector2(rect.get_center().x, rect.position.y - 15.0) # 挂钉位置
	var swing := 0.0
	if collection_flash > 0.0:
		swing = sin(elapsed * 11.0) * 0.16 * clampf(collection_flash / 1.2, 0.0, 1.0)
	# 绕挂钉旋转：Translate(pivot)·Rotate·Translate(-pivot)。
	# draw_set_transform(pivot, swing) 只是平移不是旋转 —— 牌子会被平移出梁（踩过）。
	draw_set_transform_matrix(Transform2D(swing, pivot) * Transform2D(0.0, -pivot))
	var top_y := rect.position.y - 6.0
	var cx := rect.get_center().x
	draw_line(Vector2(pivot.x - 1.5, pivot.y), Vector2(cx - 20.0, top_y), Color("#6a5a44"), 2.0)
	draw_line(Vector2(pivot.x + 1.5, pivot.y), Vector2(cx + 20.0, top_y), Color("#6a5a44"), 2.0)
	draw_circle(pivot, 3.4, Color("#9a7a50"))
	draw_circle(pivot, 1.6, Color("#5a4126"))
	var body := Rect2(rect.position.x, top_y, rect.size.x, rect.size.y + 6.0)
	panel(body, Color("#3d2c1c") if rent_due else Color("#2c221a"), 9)
	draw_rect(body.grow(-3), Color("#8a6a42") if rent_due else Color("#4a3a2a"), false, 1.8)
	if imminent:
		draw_rect(body.grow(-3), Color(0.88, 0.30, 0.18, 0.55 + 0.45 * sin(elapsed * 6.0)), false, 2.4)
	text_center("房东催收" if rent_due else "租约已清", cx, body.position.y + 20, 15,
		Color("#efbc72") if rent_due else Color("#6a5a44"))
	# 状态胶囊
	var pill_w := 92.0
	var pill := Rect2(cx - pill_w * 0.5, body.position.y + 28, pill_w, 19)
	if rent_due and left > 0:
		panel(pill, Color("#57200f") if imminent else Color("#4a2c16"), 9)
		text_center("还差 ¥" + str(gap), cx, pill.end.y - 4.0, 12,
			Color("#ffb08a") if imminent else Color("#e7c98a"))
	elif rent_due:
		panel(pill, Color("#33251a"), 9)
		text_center("本局不再上门", cx, pill.end.y - 4.0, 12, Color("#b59a7c"))
	else:
		panel(pill, Color("#22301e"), 9)
		text_center("风平浪静", cx, pill.end.y - 4.0, 12, Color("#8fb89a"))
	text_center("本局还能来 " + str(left) + " 次" if rent_due and left > 0 else "房租还清就不来",
		cx, body.end.y - 6.0, 11, Color("#8a6a52"))
	draw_set_transform(Vector2.ZERO)


## 考核浮层的上半屏 HUD。两种玩法只差标题/说明，排版完全一致 ——
## 玩家第二次遇到账单时不用重新认一遍界面。lives = 0 时不画心（凑钱那关没有命）。
func draw_challenge_header(title: String, info: String, hint: String, lives: int) -> void:
	panel(CHALLENGE_PANEL, Color("#1b2838"), 22)
	var head := "账单到期 · " + title
	if challenge_label != "":
		head += "　" + challenge_label
	text_at(head, Vector2(78, 168), 30, Color("#efbc72"))
	text_at(info, Vector2(78, 210), 23, Color("#e2d3b4"))
	text_at(hint, Vector2(78, 242), 18, Color("#9fb2c4"))
	text_at("剩余 " + ("%.1f" % maxf(0.0, bill_timer)) + " 秒", Vector2(940, 210), 23, Color("#c9b08a"))
	for i in range(lives):
		draw_heart(Vector2(1180 - i * 26, 232))
	panel(Rect2(78, 266, 1124, 14), Color("#141a22"), 7)
	panel(Rect2(78, 266, 1124 * clampf(bill_timer / bill_time, 0.0, 1.0), 14), Color("#efbc72"), 7)


## 把 3D 舞台贴到 CHALLENGE_STAGE，再压一圈圆角内框：3D 视口是方的，
## 靠这圈和面板同色的粗边把直角藏进圆角里，看起来才像"一扇窗"而不是贴了张图。
## 返回 false = 这台机器上没有 3D 舞台（headless / challenge_3d:false），调用方走 2D 回退。
func draw_challenge_stage() -> bool:
	if challenge3d == null:
		panel(CHALLENGE_STAGE, Color("#131a24"), 16)
		return false
	draw_texture_rect(challenge3d.get_texture(), CHALLENGE_STAGE, false)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0, 0, 0, 0)
	frame.set_corner_radius_all(18)
	frame.set_border_width_all(10)
	frame.border_color = Color("#1b2838")
	draw_style_box(frame, CHALLENGE_STAGE)
	return true


## 摆钱凑整的版式：上面是账目（已凑/应付 + 轮次 + 本轮倒计时），
## 中间是柜台（3D 舞台当背景板，压一层暗），上面横排三张路子卡，下面是一沓越攒越厚的钱。
func draw_collect() -> void:
	draw_collect_header()
	if draw_challenge_stage():
		panel(CHALLENGE_STAGE, Color(0.03, 0.05, 0.06, 0.58), 16) # 柜台还在，但视线要落在卡上
	draw_collect_pile()
	var rects := collect_card_rects()
	for i in range(rects.size()):
		draw_collect_card(rects[i], collect_cards[i], i)
	draw_popups() # 钱和代价的飘字必须压在这层卡面之上（HUD 那一层的飘字已被跳过）


func draw_popups() -> void:
	for p in popups:
		text_at(String(p.text), Vector2(p.position), int(p.get("size", 28)), p.get("color", Color("#ffe092")))


func draw_collect_header() -> void:
	panel(CHALLENGE_PANEL, Color("#1b2838"), 22)
	var head := "账单到期 · 摆钱凑整"
	if challenge_label != "":
		head += "　" + challenge_label
	text_at(head, Vector2(78, 168), 30, Color("#efbc72"))
	text_at("已凑 ¥" + str(collected) + " / 应付 ¥" + str(bill_amount), Vector2(78, 216), 24, Color("#e2d3b4"))
	if collected >= bill_amount:
		text_at("凑够了 —— 这就去交", Vector2(78, 250), 18, Color("#8fd05a"))
	else:
		text_at("点一张路子：钱进袋，代价也一起记上", Vector2(78, 250), 18, Color("#9fb2c4"))
	text_at("第 " + str(collect_round) + " / " + str(collect_rounds) + " 轮", Vector2(870, 216), 22, Color("#c9b08a"))
	var secs := maxf(0.0, bill_timer)
	# 倒计时压在右上角空位：再往上会和转盘/构筑按钮挤在一起
	text_at("本轮 %.1f 秒" % secs, Vector2(1046, 252), 20,
		Color("#ff9a76") if secs <= 3.0 else Color("#c9b08a"))
	# 凑钱进度：满格就是过关
	panel(Rect2(78, 272, 1124, 14), Color("#141a22"), 7)
	var frac := clampf(float(collected) / maxf(1.0, float(bill_amount)), 0.0, 1.0)
	if frac > 0.0:
		panel(Rect2(78, 272, 1124 * frac, 14), Color("#8fd05a") if collected >= bill_amount else Color("#efbc72"), 7)
	# 本轮倒计时：细细一条红线，快没了自己会缩
	var tfrac := clampf(bill_timer / collect_round_seconds(), 0.0, 1.0)
	panel(Rect2(78, 290, 1124, 4), Color("#141a22"), 2)
	if tfrac > 0.0:
		panel(Rect2(78, 290, 1124 * tfrac, 4), Color(0.90, 0.32, 0.20, 0.9), 2)


## 一张路子：一张摊在柜台上的纸。钱写在最上面（大），代价紧跟其下（红胶囊），
## 底下那句说明是"这条路子长什么样"，让人替这个角色心疼一下。
func draw_collect_card(rect: Rect2, card: Dictionary, index: int) -> void:
	var mouse := get_global_mouse_position()
	var picked := index == collect_picked
	var can_pick := collect_picked < 0 and collect_pick_t <= 0.0
	var hover := can_pick and rect.has_point(mouse)
	var accent := Color("#8fd05a")
	if index == 1:
		accent = Color("#efbc72")
	elif index >= 2:
		accent = Color("#e8836b")
	var lift := -12.0 if picked else (-7.0 if hover else 0.0)
	var r := Rect2(rect.position + Vector2(0, lift), rect.size)
	panel(Rect2(r.position + Vector2(5, 9), r.size), Color(0.02, 0.04, 0.05, 0.5), 8) # 纸落在柜台上的影子
	panel(r, Color("#f4ecd8"), 8)
	panel(Rect2(r.position.x, r.position.y, r.size.x, 7), accent.darkened(0.12), 4) # 顶边颜色 = 危险度
	text_center(String(card.get("title", "路子")), r.get_center().x, r.position.y + 40, 24, Color("#3b2c1e"))
	text_center("+¥" + str(collect_gain(card)), r.get_center().x, r.position.y + 104, 46, Color("#a8421c"))
	var cost_text := collect_cost_text(card)
	if cost_text != "":
		var cw := font.get_string_size(cost_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		panel(Rect2(r.get_center().x - cw / 2.0 - 14, r.position.y + 124, cw + 28, 30), Color("#f6dbd4"), 15)
		text_center(cost_text, r.get_center().x, r.position.y + 145, 16, Color("#a8402c"))
	else:
		text_center("不欠人情", r.get_center().x, r.position.y + 145, 16, Color("#6f7f5f"))
	var desc := TextParagraph.new()
	desc.width = r.size.x - 44.0
	desc.alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	desc.add_string(String(card.get("desc", "")), font, 15)
	desc.draw(get_canvas_item(), Vector2(r.position.x + 22, r.position.y + 172), Color("#6b5a46"))
	if picked:
		draw_rect(r, Color("#ffd166"), false, 3.0)
	elif hover:
		draw_rect(r, accent.lightened(0.2), false, 3.0)
		text_center("选定", r.get_center().x, r.end.y - 10, 15, Color("#a8421c"))


## 卡面代价文案：同一套语义（力气 / 新账），卡面、飘字、结算小结都从这里出，不会说两套话。
func collect_cost_text(card: Dictionary) -> String:
	var kind := String(card.get("cost", "none"))
	if kind == "stamina":
		return "力气 -" + str(int(card.get("cost_value", 0.0)))
	if kind == "bill":
		var amount := maxi(5, int(round(float(bill_amount) * float(card.get("cost_ratio", 0.4)))))
		return "多一张 ¥" + str(amount) + " 的账"
	return ""


## 桌上那沓钱：张数跟着进度走 —— 不用看数字也知道还差多少。
func draw_collect_pile() -> void:
	var frac := clampf(float(collected) / maxf(1.0, float(bill_amount)), 0.0, 1.0)
	var base := Vector2(640, 660)
	var sheets := 2 + int(frac * 9.0)
	for i in range(sheets):
		draw_set_transform(base + Vector2(0, -5.0 * float(i)), sin(float(i) * 2.1) * 0.05, Vector2.ONE)
		var paper := Color("#e6ecd8").darkened(0.05 * float(i % 3))
		panel(Rect2(-50, -12, 100, 22), paper, 3)
		draw_line(Vector2(-42, -1), Vector2(42, -1), Color("#aab598"), 1.5)
		draw_set_transform(Vector2.ZERO)
	# 最上面压几枚硬币：钱堆得越高，硬币越多
	var coins_on_top := int(frac * 6.0)
	for i in range(coins_on_top):
		var p := base + Vector2(-58.0 + float(i) * 23.0, -6.0 - 5.0 * float(sheets) + sin(float(i)) * 3.0)
		draw_circle(p, 9.0, Color("#a8742a"))
		draw_circle(p, 7.0, Color("#efbc72"))
	text_center("凑到 ¥" + str(collected), 640, base.y + 22, 15, Color("#c9b08a"))

func draw_heart(pos: Vector2) -> void:
	draw_circle(pos + Vector2(-4, -2), 5, Color("#e7a6a4"))
	draw_circle(pos + Vector2(4, -2), 5, Color("#e7a6a4"))
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-8, 0), pos + Vector2(8, 0), pos + Vector2(0, 10)]), Color("#e7a6a4"))

func draw_run_settlement(victory: bool) -> void:
	var panel_rect := Rect2(275, 144, 730, 510)
	panel(panel_rect, Color("#24180f", 0.97), 24)
	draw_rect(panel_rect.grow(-2), Color("#c18d55"), false, 2.0)
	text_center("债务清零 · 获得自由" if victory else "手软了 · 本局结算", 640, 205, 34,
		Color("#ffe092") if victory else Color("#f0bd83"))
	text_center("本局收支与战绩", 640, 240, 16, Color("#c9b08a"))
	var stats_rect := Rect2(320, 270, 350, 260)
	var bank_rect := Rect2(690, 270, 280, 260)
	panel(stats_rect, Color("#160f0b", 0.82), 12)
	panel(bank_rect, Color("#160f0b", 0.82), 12)
	var rows: Array = [
		["小猪带来金币", "¥" + str(pig_income_total)],
		["敲碎存钱罐", str(broken) + " 只"],
		["累计总收入", "¥" + str(earned_total)],
		["付清账单", str(paid_count) + " 张"],
		["结算余额", "¥" + str(score)],
	]
	for i in range(rows.size()):
		var row_y := 310.0 + float(i) * 42.0
		text_at(String(rows[i][0]), Vector2(342, row_y), 16, Color("#bba385"))
		var value := String(rows[i][1])
		var value_width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		text_at(value, Vector2(stats_rect.end.x - 22 - value_width, row_y), 18, Color("#ffe092"))
		if i < rows.size() - 1:
			draw_line(Vector2(340, row_y + 12), Vector2(stats_rect.end.x - 20, row_y + 12), Color("#8a6c4b", 0.35), 1.0)
	text_center("金币入库", bank_rect.get_center().x, 307, 20, Color("#f0bd67"))
	var deposit_progress := clampf(settlement_elapsed / 2.0, 0.0, 1.0)
	var deposited := roundi(float(pig_income_total) * deposit_progress)
	var coin_layers := clampi(1 + int(float(deposited) / 65.0), 1, 8)
	var coin_base := Vector2(bank_rect.get_center().x, 470)
	for i in range(coin_layers):
		draw_coin_face(coin_base - Vector2(0, float(i) * 8.0), 17.0, 1.0, true)
	# 一批硬币分批飞向钱堆；显示的是本局累计收入，不会重复发放游戏货币。
	for i in range(10):
		var flight_t := (settlement_elapsed - float(i) * 0.12) / 0.82
		if flight_t < 0.0 or flight_t >= 1.0:
			continue
		var start := Vector2(bank_rect.position.x + 30.0 + float(i % 4) * 24.0,
			bank_rect.position.y + 82.0 + float(i % 3) * 18.0)
		var pos := start.lerp(coin_base, flight_t) + Vector2(0, -92.0 * sin(flight_t * PI))
		var coin_squash := maxf(0.22, absf(cos(flight_t * TAU * 1.2)))
		draw_coin_face(pos, 11.0, coin_squash, i % 3 != 1)
	text_center("¥" + str(deposited), bank_rect.get_center().x, 514, 25, Color("#ffe092"))
	text_center("本局入账" if deposit_progress >= 1.0 else "正在清点并入库…",
		bank_rect.get_center().x, 546, 13, Color("#bba385"))
	text_fit_center(highlight_line(), stats_rect.get_center().x, 516, 11, 320, Color("#ffe092"))
	button(LEGACY_SHOP_RECT, "技能树")
	button(CONTINUE_RECT, "再来一轮")
	text_fit_center("永久成长：" + meta_unlock_summary() + "　·　金币 ¥" + str(score), 640, 641, 13, 680, Color("#efbc72"))


func draw_finished() -> void:
	draw_run_settlement(true)


## 体力耗尽只结束这一天：保留桌面与账单，短暂收工后可购物并继续。
func draw_day_end() -> void:
	draw_rect(Rect2(0, 0, 1280, 800), Color(0.035, 0.025, 0.018, 0.30))
	var rect := Rect2(250, 100, 780, 600)
	panel(rect, Color("#24180f", 0.98), 24)
	draw_rect(rect.grow(-2), Color("#c18d55"), false, 2.0)
	text_center("今天收工了", 640, 151, 32, Color("#ffe092"))
	text_center("休息后继续还账。余额和账单会保留，小猪将在次日刷新。", 640, 184, 16, Color("#c9b08a"))
	var stats_rect := Rect2(290, 220, 360, 300)
	var bank_rect := Rect2(670, 220, 320, 300)
	panel(stats_rect, Color("#160f0b", 0.82), 12)
	panel(bank_rect, Color("#160f0b", 0.82), 12)
	var today_pig_income := maxi(0, pig_income_total - day_start_pig_income)
	var today_earned := maxi(0, earned_total - day_start_earned_total)
	var rows: Array = [
		["小猪带来金币", "¥" + str(today_pig_income)],
		["敲碎存钱罐", str(maxi(0, broken - day_start_broken)) + " 只"],
		["命中次数", str(maxi(0, hits - day_start_hits)) + " 次"],
		["今天还账", str(maxi(0, paid_count - day_start_paid_count)) + " 张"],
		["当前余额", "¥" + str(score)],
	]
	for i in range(rows.size()):
		var row_y := 263.0 + float(i) * 43.0
		text_at(String(rows[i][0]), Vector2(312, row_y), 19, Color("#e1c8a5"))
		var value := String(rows[i][1])
		var value_width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		text_at(value, Vector2(stats_rect.end.x - 22 - value_width, row_y), 21, Color("#ffe092"))
		if i < rows.size() - 1:
			draw_line(Vector2(310, row_y + 12), Vector2(stats_rect.end.x - 20, row_y + 12), Color("#8a6c4b", 0.35), 1.0)
	var bank_x := bank_rect.get_center().x
	if glow_tex != null:
		draw_texture_rect(glow_tex, Rect2(bank_x - 126, 260, 252, 176), false, Color(1.0, 0.66, 0.28, 0.16))
	text_center("金币入库", bank_x, 253, 20, Color("#f0bd67"))
	var tray := Rect2(bank_x - 108, 371, 216, 47)
	panel(tray.grow(3), Color("#100a06"), 12)
	panel(tray, Color("#896137"), 10)
	panel(tray.grow(-3), Color("#39271c"), 8)
	var coin_count := mini(today_pig_income, 18)
	var landed := 0
	for i in range(coin_count):
		var flight := (day_end_elapsed - float(i) * 0.04) / 0.52
		if flight >= 1.0:
			landed += 1
	for col in range(3):
		var stack_x := bank_x + float(col - 1) * 58.0
		var base := Vector2(stack_x, 393.0 + (5.0 if col == 1 else 0.0))
		var stack_count := clampi(landed - col * 6, 0, 6)
		if stack_count > 0:
			draw_coin_shadow(base, 21.0, 0.0)
		for layer in range(stack_count):
			draw_balance_coin(base - Vector2(0, float(layer) * 5.5), 21.0, layer == stack_count - 1)
	for i in range(landed, coin_count):
		var flight := (day_end_elapsed - float(i) * 0.04) / 0.52
		if flight < 0.0:
			continue
		var col := floori(float(i) / 6.0)
		var target := Vector2(bank_x + float(col - 1) * 58.0, 393.0 + (5.0 if col == 1 else 0.0) - float(i % 6) * 5.5)
		var start := Vector2(bank_x + (-110.0 if i % 2 == 0 else 110.0), 342)
		var pos := start.lerp(target, flight) - Vector2(0, sin(flight * PI) * 41.0)
		draw_coin_3d(pos, 21.0, lerpf(0.28, 1.0, flight), true)
	var deposited := roundi(float(today_pig_income) * float(landed) / float(maxi(1, coin_count)))
	draw_line(Vector2(bank_x - 108, 438), Vector2(bank_x + 108, 438), Color("#735333"), 1.0)
	text_center("+¥" + str(deposited), bank_x, 470, 36, Color("#ffe092"))
	text_center("本日入账" if landed == coin_count else "正在入库", bank_x, 502, 14, Color("#c9b08a"))
	var rec := _guide_day_end_recommend()
	if rec.is_empty():
		text_fit_center("收入 ¥" + str(today_earned) + "　·　休息后恢复体力", 640, 568, 15, 700, Color("#e5d0ad"))
	else:
		text_fit_center(String(rec.get("text", "")), 640, 568, 16, 700, Color("#ffe092"))
	var urgent := day_end_urgent_bill_count()
	if urgent > 0:
		var warn_pulse := 0.55 + 0.45 * (0.5 + 0.5 * sin(day_end_elapsed * 6.0))
		text_fit_center("注意：还有 " + str(urgent) + " 张账单已到期/即将逾期，先点「还账单」核对再休息", 640, 598, 15, 720,
			Color(0.95, 0.42, 0.32, 0.55 + 0.45 * warn_pulse))
	elif not bills.is_empty():
		text_fit_center("还有 " + str(bills.size()) + " 张账单待还，可先点「还账单」逐张核对", 640, 598, 14, 700, Color("#b59a7c"))
	var rec_target := String(rec.get("target", ""))
	_draw_day_end_guide_button(DAY_END_SHOP_RECT, "商店 [T]", rec_target == "shop")
	_draw_day_end_guide_button(DAY_END_SKILL_RECT, "技能树 [K]", rec_target == "skill")
	_draw_day_end_pay_button()
	button(DAY_END_NEXT_RECT, "休息，进入下一天")


## 结算页底部按钮：需要指引时金框呼吸发光并挂「推荐」小标，否则按普通按钮画
func _draw_day_end_guide_button(rect: Rect2, label: String, recommended: bool) -> void:
	if not recommended:
		button(rect, label)
		return
	var pulse := 0.5 + 0.5 * sin(day_end_elapsed * 5.0)
	var hovered := rect.has_point(get_local_mouse_position())
	var glow := Color(1.0, 0.82, 0.35, 0.45 + 0.55 * pulse)
	panel(rect.grow(6.0), Color(0.55, 0.34, 0.08, 0.16 + 0.18 * pulse), 14)
	panel(rect, Color("#4a3216") if hovered else Color("#3a2612"), 12, 2, glow)
	var center := rect.get_center()
	var font_size := 20
	var baseline := center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	text_center(label, center.x, baseline, font_size, UI_GOLD_HOVER if hovered else Color("#ffe7ab"))
	var badge := Rect2(rect.position.x + rect.size.x - 46, rect.position.y - 15, 46, 20)
	panel(badge, Color("#8a5a18"), 6, 1, glow)
	text_center("推荐", badge.get_center().x, badge.get_center().y + 5, 12, Color("#fff3d0"))


## 收工画面底部中间的「还账单」按钮：有到期/逾期账单时红色描边呼吸闪烁，警示玩家先还账再休息
func _draw_day_end_pay_button() -> void:
	var label := "还账单 · " + str(bills.size()) + " 张" if not bills.is_empty() else "还账单"
	if bills.is_empty() or day_end_urgent_bill_count() <= 0:
		button(DAY_END_PAY_RECT, label)
		return
	var pulse := 0.55 + 0.45 * (0.5 + 0.5 * sin(day_end_elapsed * 6.0))
	var hovered := DAY_END_PAY_RECT.has_point(get_local_mouse_position())
	var fill := Color("#4a1f17") if hovered else Color("#341712")
	var border := Color(0.94, 0.38, 0.30, 0.65 + 0.35 * pulse)
	panel(DAY_END_PAY_RECT, fill, 12, 2, border)
	var col: Color = UI_GOLD_HOVER if hovered else Color("#ff9d80")
	var font_size := 21
	var center := DAY_END_PAY_RECT.get_center()
	var baseline := center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	text_center(label, center.x, baseline, font_size, col)


## —— 结算高光：本局之最，让每一局都有值得记住的瞬间 ——
func highlight_line() -> String:
	return "本局高光：最高连击 ×" + str(combo_max) + " · 最大单笔 +¥" + str(best_gain) + " · 赌桌 " + str(gamble_wins) + "胜" + str(gamble_losses) + "负"


## —— 技能树：节点坐标同时用于绘制、连线和鼠标命中 ——
func _skill_node_rect(id: String) -> Rect2:
	var center := SkillTreeV2.node_position(id)
	return Rect2(center - Vector2(27, 27), Vector2(54, 54))

func _skill_art(id: String) -> Texture2D:
	var aliases := {"fortune":"ring", "rarity":"ring", "reach":"heavy",
		"combo_income":"abacus", "combo_window":"rhythm", "steady":"wrist", "aim":"precision"}
	return SKILL_CARD_ART.get(String(aliases.get(id, id)), SKILL_CARD_ART["grip"])


func _draw_skill_link(parent_id: String, child_id: String, required_level := 1) -> void:
	var parent_rect := _skill_node_rect(parent_id)
	var child_rect := _skill_node_rect(child_id)
	var active := legacy_level(parent_id) >= required_level
	var color := Color("#e7a34f", 0.9) if active else Color("#a76d37", 0.55)
	var start := parent_rect.get_center()
	var finish := child_rect.get_center()
	draw_line(start, finish, Color("#17100c"), 7.0, true)
	draw_line(start, finish, color, 2.5, true)


func _skill_shape(id: String, center: Vector2, scale_factor := 1.0) -> PackedVector2Array:
	var diamond := id in ["grip", "ring", "force", "watch", "combo_window", "reserve", "rarity", "reach", "combo_income", "aim"]
	var points := PackedVector2Array()
	var offsets: Array = [Vector2(0,-27), Vector2(27,0), Vector2(0,27), Vector2(-27,0)] if diamond else [
		Vector2(-22,-22), Vector2(22,-22), Vector2(22,22), Vector2(-22,22)]
	for offset in offsets:
		points.append(center + Vector2(offset) * scale_factor)
	return points

func _skill_name(id: String) -> String:
	for item in LEGACY_ITEMS:
		if String(item.id) == id:
			return String(item.name)
	return id


func _skill_center(id: String) -> Vector2:
	return _skill_node_rect(id).get_center()

func _skill_hit(id: String, point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(point, _skill_shape(id, _skill_center(id)))

func _skill_popup_rect(id: String) -> Rect2:
	var center := _skill_center(id)
	var x := center.x + 52.0
	if x + 280.0 > 942.0:
		x = center.x - 332.0
	return Rect2(clampf(x, 100.0, 662.0), clampf(center.y - 90.0, 233.0, 344.0), 280, 210)

func _skill_buy_rect(id: String) -> Rect2:
	var box := _skill_popup_rect(id)
	return Rect2(box.position + Vector2(14, 164), Vector2(252, 34))

func _draw_skill_shape(id: String, center: Vector2, fill: Color, edge: Color, glow: float) -> void:
	if glow > 0.0:
		for i in range(4, 0, -1):
			var halo := _skill_shape(id, center, 1.0 + float(i) * 0.045)
			halo.append(halo[0])
			draw_polyline(halo, Color(1.0, 0.70, 0.27, glow * (0.16 - float(i) * 0.025)), 3.0, true)
	var shape := _skill_shape(id, center)
	draw_colored_polygon(_skill_shape(id, center + Vector2(0, 4)), Color("#130e0b"))
	draw_colored_polygon(shape, fill)
	shape.append(shape[0])
	draw_polyline(shape, edge, 2.0, true)

func _draw_skill_icon(id: String, center: Vector2, locked: bool) -> void:
	var c := center + Vector2(0, -5)
	var opacity := 0.5 if locked else 1.0
	if id in ["ring", "fortune", "rarity"]:
		var green := Color(0.58, 0.76, 0.45, opacity)
		for offset in [Vector2(-8,-3), Vector2(8,-3), Vector2(0,-11)]:
			draw_circle(c + Vector2(offset), 7.0, Color("#3c5534"))
			draw_circle(c + Vector2(offset), 5.5, green)
		draw_line(c, c + Vector2(5, 14), green, 2.5, true)
	elif id in ["flask", "breath"]:
		var flame := PackedVector2Array([c + Vector2(0,-18), c + Vector2(4,-7),
			c + Vector2(11,-11), c + Vector2(14,2), c + Vector2(8,12),
			c + Vector2(-5,14), c + Vector2(-13,5), c + Vector2(-10,-6), c + Vector2(-4,0)])
		draw_colored_polygon(flame, Color(0.88, 0.52, 0.24, opacity))
		draw_circle(c + Vector2(0, 6), 5, Color(0.98, 0.78, 0.39, opacity))
	elif id in ["watch", "capital", "abacus", "rebate", "salvage", "combo_income"]:
		for i in range(3):
			var coin := c + Vector2(0, 9 - i * 7)
			draw_circle(coin, 10, Color("#76502b"))
			draw_circle(coin, 8, Color(0.91, 0.69, 0.34, opacity))
			draw_arc(coin, 5.5, 0, TAU, 20, Color("#9f7034"), 1.2, true)
	else:
		draw_circle(c, 20, Color(0.83, 0.70, 0.49, opacity))
		draw_texture_rect(_skill_art(id), Rect2(c - Vector2(16, 16), Vector2(32, 32)), false,
			Color(1, 1, 1, opacity))

func draw_legacy_shop() -> void:
	panel(LEGACY_PANEL, Color("#211710"), 22)
	draw_rect(LEGACY_PANEL.grow(-5), Color("#9e7446"), false, 2.0)
	text_at("技能树", Vector2(94, 125), 30, Color("#f5dfac"))
	text_at("金币购买永久属性", Vector2(96, 151), 14, Color("#c9b08a"))
	panel(Rect2(430, 96, 454, 76), Color("#18110d"), 10)
	draw_rect(Rect2(430, 96, 454, 76).grow(-2), Color("#795a38"), false, 1.0)
	draw_texture_rect(SKILL_BRANCH_ICON_SHEET, Rect2(444, 101, 250, 66), false)
	text_center("锤子　幸运　金币　火焰", 786, 141, 16, Color("#e3c18c"))
	text_at("金币  ¥" + str(score), Vector2(970, 125), 22, Color("#ffe092"))
	text_at("属性跨局保留", Vector2(970, 151), 15, Color("#c9b08a"))
	draw_line(Vector2(94, 169), Vector2(1184, 169), Color("#795a38"), 1.0)
	var colors := [Color("#79b98e"), Color("#e5bc63"), Color("#d78b68"), Color("#73afc9"), Color("#b49adb")]
	for x in range(100, 944, 20):
		for y in range(185, 560, 20):
			draw_circle(Vector2(x, y), 1.0, Color("#725338", 0.35))
	var origin := Vector2(510, 365)
	for branch in range(SkillTreeV2.BRANCH_NODES.size()):
		var root := String(SkillTreeV2.BRANCH_NODES[branch][0])
		var end := _skill_center(root)
		draw_line(origin, end, Color("#17100c"), 8.0, true)
		draw_line(origin, end, Color("#d69a4a", 0.85), 3.0, true)
	for item in LEGACY_ITEMS:
		var id := String(item.id)
		for req in SKILL_PREREQUISITES.get(id, []):
			_draw_skill_link(String(req.id), id, int(req.level))
	_draw_skill_shape("force", origin, Color("#775022"), Color("#ffcc72"), 1.0)
	text_center("核心", origin.x, origin.y + 5, 14, Color("#ffe0a1"))
	var mouse := get_local_mouse_position()
	for item in LEGACY_ITEMS:
		var id := String(item.id)
		var center := _skill_center(id)
		var lv := legacy_level(id)
		var cost := legacy_next_cost(id)
		var locked := lv == 0 and cost < 0
		var owned := lv > 0
		var hover := _skill_hit(id, mouse)
		var fill := Color("#251c16") if locked else Color("#53371f")
		var edge := Color("#574435") if locked else Color("#d89349")
		if owned:
			fill = Color("#79501f")
			edge = Color("#ffcf6b")
		if hover or selected_skill == id:
			edge = edge.lightened(0.18)
		_draw_skill_shape(id, center, fill, edge, 0.0 if locked else (1.0 if owned else 0.45))
		draw_set_transform(center, 0.0, Vector2.ONE * 0.68)
		_draw_skill_icon(id, Vector2.ZERO, locked)
		draw_set_transform(Vector2.ZERO)
		for i in range(int(item.max)):
			var dot := center + Vector2((float(i) - (float(item.max) - 1.0) * 0.5) * 7.0, 18)
			draw_circle(dot, 2.1, Color("#ffd076") if i < lv else Color("#6c5137"))
		text_fit_center(String(item.name), center.x, center.y + 36, 13, 100,
			Color("#6f6558") if locked else (UI_GOLD_HOVER if (hover or selected_skill == id) else UI_GOLD))
		var branch := SkillTreeV2.route(id)
		if id == String(SkillTreeV2.BRANCH_NODES[branch][0]):
			text_center(String(SkillTreeV2.BRANCH_NAMES[branch]), center.x, center.y - 33, 15, colors[branch])
	panel(Rect2(960, 184, 224, 376), Color("#18110d"), 9)
	text_center("技能详情", 1072, 236, 22, Color("#e5bc63"))
	text_wrap_center("中央向五系展开", 1072, 275, 16, 190, Color("#c9b08a"))
	for i in range(SkillTreeV2.BRANCH_NAMES.size()):
		var col := i % 2
		var row := int(i / 2)
		var p := Vector2(982 + col * 92, 301 + row * 20)
		draw_circle(p, 4, colors[i])
		text_at(String(SkillTreeV2.BRANCH_NAMES[i]), p + Vector2(10, 5), 14, colors[i])
	draw_circle(Vector2(986, 369), 5, Color("#574435"))
	text_at("未解锁", Vector2(1000, 375), 15, Color("#a28b73"))
	draw_circle(Vector2(986, 406), 5, Color("#d89349"))
	text_at("可购买", Vector2(1000, 412), 15, Color("#e5b579"))
	draw_circle(Vector2(986, 443), 5, Color("#ffcf6b"))
	text_at("已购买", Vector2(1000, 449), 15, Color("#ffcf6b"))
	if selected_skill != "":
		_draw_skill_popup(selected_skill)
	if Time.get_ticks_msec() < skill_feedback_until:
		text_center(skill_feedback, 640, 580, 17, Color("#ffe092"))
	elif guide_new_pig_hp >= int(guide_cfg.get("prevent", {}).get("min_hp", 10)) and legacy_level("force") <= 0:
		text_center("你刚解锁了 " + str(guide_new_pig_hp) + " 血的硬猪 —— 先点中央「握力强化」提伤害", 560, 614, 15, Color("#ffd17c"))
	else:
		text_center("点击节点查看详情", 640, 580, 15, Color("#c9a789"))
	button(LEGACY_CLOSE_RECT, "关闭")

func _draw_skill_popup(id: String) -> void:
	for item in LEGACY_ITEMS:
		if String(item.id) != id:
			continue
		var box := _skill_popup_rect(id)
		panel(Rect2(box.position + Vector2(0, 5), box.size), Color(0.03, 0.02, 0.01, 0.65), 12)
		panel(box, Color(0.12, 0.08, 0.05, 0.97), 12)
		draw_rect(box.grow(-2), Color("#ad7940"), false, 1.5)
		var p := box.position
		text_at(String(item.name), p + Vector2(15, 29), 20, Color("#f5d49b"))
		text_at("×", p + Vector2(252, 28), 20, Color("#c9a789"))
		text_wrap_center(String(item.desc), box.get_center().x, p.y + 58, 15, 250, Color("#e8d5b7"))
		var lv := legacy_level(id)
		var cost := legacy_next_cost(id)
		var full := lv >= int(item.max)
		text_at("属性加成  " + SkillTreeV2.bonus_preview(id, lv, full),
			p + Vector2(15, 112), 15, Color("#d9bd8c"))
		var price := "已满级" if full else ("前置未满足" if cost < 0 else "购买价格  ¥" + str(cost))
		if cost < 0 and not full:
			var missing: Array[String] = []
			for req in SKILL_PREREQUISITES.get(id, []):
				if legacy_level(String(req.id)) < int(req.level):
					missing.append(_skill_name(String(req.id)) + " Lv." + str(req.level))
			if not missing.is_empty():
				price = "需要：" + "、".join(missing)
		text_at(price, p + Vector2(15, 141), 16, Color("#ffd17c"))
		var buy := _skill_buy_rect(id)
		if cost >= 0 and score >= cost:
			button(buy, "购买属性")
		else:
			panel(buy, Color("#38291e"), 6)
			text_center("已满级" if full else ("未解锁" if cost < 0 else "金币不足"), buy.get_center().x, buy.position.y + 23, 15, Color("#a28b73"))
		return

func legacy_shop_click(p: Vector2) -> void:
	if selected_skill != "":
		var box := _skill_popup_rect(selected_skill)
		if box.has_point(p):
			if p.x >= box.end.x - 36 and p.y <= box.position.y + 38:
				selected_skill = ""
			elif _skill_buy_rect(selected_skill).has_point(p):
				var id := selected_skill
				var cost := legacy_next_cost(id)
				if legacy_buy(id):
					skill_flash_id = id
					skill_feedback = "属性已购买 · Lv." + str(legacy_level(id))
					skill_feedback_until = Time.get_ticks_msec() + 1800
				elif cost >= 0:
					skill_feedback = "金币不足，还差 ¥" + str(cost - score)
					skill_feedback_until = Time.get_ticks_msec() + 1800
			queue_redraw()
			return
	for item in LEGACY_ITEMS:
		var id := String(item.id)
		if _skill_hit(id, p):
			selected_skill = id
			queue_redraw()
			return
	selected_skill = ""
	if LEGACY_CLOSE_RECT.has_point(p):
		shop_open = false
		sync_cursor()
	queue_redraw()


func draw_bankrupt() -> void:
	draw_run_settlement(false)
