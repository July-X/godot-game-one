# Space Bullet Hell — 架构设计文档

## 07 救生舱掩护

标题与大厅按短试飞编号核对入口，普通合作、双线截击和掩护不能混房。房主确认后进入 `scenes/escort_trial.tscn`。控制器 `scripts/battle/trials/escort_trial.gd` 沿用开场试飞的重开与退出，专门安排一轮回声齐射。`scripts/battle/trials/escort_pod.gd` 沿用星港委托的感应区、锁扣、接触半径、绘制与同步，独立处理结算。

只有这场试飞在断线后保留回声弹的飞行进度。接应者、击毁者和已发弹数随委托快照恢复，终局只重现结果。`tests/escort_probe.gd` 与 `tests/run_escort_probe.py` 从真实大厅启动双进程，复跑两端输入、判定与重连。

超时复盘直接读委托快照的 `hp` 和接应者。左锁对应 `hp.x`，右锁对应 `hp.y`。两台设备各自生成提示，协议 14 保持不变。试飞重试与返回沿用 `battle_menu.gd` 的多点触摸处理。结算后断开连接时，战斗菜单接管系统返回。

## 本机诊断

`tests/run_export_entry_probe.py` 只向独立的 macOS 导出副本注册 `tests/export_entry_probe.gd`，用标题页原有按钮检查真实出击、联机大厅和哨所。测试脚本不进入交付包。

`tests/flight_diagnostics_probe.gd` 覆盖菜单、触摸、采样边界和离场。`tests/flight_soak_probe.gd` 在独立测试场景跨局汇总有效飞行时间。只在长测中保留观察节点，游戏包不含这套驱动。

`tests/check_flight_soak.py` 离线核对一份单人或两份双人长测日志。逐局检查重试时诊断读数是否清空，按各端的战斗时长统计慢帧和摇杆处理时间。两人完成采样的时刻可以不同，只比较都已结算的局次。长测卡在横向射击时，可启用[双人轮流转向](performance.md#双人轮流转向)。[命令与记录口径](performance.md#核对长测日志)

`scripts/ui/battle_menu.gd` 在第一次打开诊断页时载入 `scripts/battle/flight_diagnostics.gd`。每局只保留定长直方图、计数与峰值。记录时订阅本机移动控制器的摇杆处理耗时。重连换机后重新绑定，结束时断开。普通战斗和试飞都不写诊断文件。

安卓插件 `FlightRadioPlugin.java` 在后台读取本进程占用与系统提供的电池温度。`bluetooth_peer.gd` 用本次连接的编号查询 `FlightChannel.java` 现有的收发计数。只读本机数据，不增加蓝牙消息或系统权限。复跑见[本机诊断](performance.md#本机诊断)。

停止记录时保留面板已显示的汇总，清除安卓插件里的设备读数。结束本局也执行同样的清理。后台读取完成时对照记录批次，已经结束的批次不能更新缓存。重新记录后，等到本次读数返回才显示进程内存与温度。

## 固定试飞

`title_screen.gd` 在试飞列表读取 `application/config/version`。项目版本供玩家核对，联机握手仍用协议号和房间标识。`tests/dev_probe.py` 核对两种导出预设与项目版本，`tests/entry_ui_probe.gd` 检查三个画幅的标题和入口。

`scripts/battle/trials/trial_routes.gd` 收拢编号与入口。战场开局只为短练习建立独立随机序列，选卡、敌阵、排期仍由各航线脚本负责。显示编号使用原计分行。重试重建本局状态，返航释放，正式对局不沿用试飞取值。`tests/trial_routes_probe.gd` 在不同随机起点对照生成与飞行轨迹。

编号单练的物理时钟从本轮开局计起，精英进场和躲避也跟随物理更新。实际画面仍可按设备帧率渲染。暂停、重试和回标题都不得把定格或擦弹时限带入下一轮。

## 激光单练

`scenes/laser_trial.tscn` 与 `scripts/battle/trials/laser_trial.gd` 沿用开场试飞的重开、返回与清场。母舰照常生成，跳过入场后立即开始激光。练习跟随母舰的攻击阶段结束，屏蔽碎片与击毁奖励。`tests/laser_trial_probe.gd` 在练习和普通战场输入相同的摇杆动作。

## 选卡组合

`GameState` 用同一组 `EVOLUTIONS` 和持卡条件判断已激活与即将激活的组合。面板按本机持卡与批次号刷新。`scripts/ui/card_evolution.gd` 只负责把新组合写在原按钮内。客户端仍以房主确认的卡层为准，不预测发奖。

## 队友尾迹

`scripts/visuals/flight_wake.gd` 以本机的战斗槽位识别队友，透明度只作用于尾迹自身。`scripts/visuals/fusion_wings.gd` 在合体和分离时切换驾驶员尾迹的显示。双端回放 `tests/partner_wake_probe.gd` 沿用合体测试的配对、邀请和同步步骤。

## 试飞复盘

`scripts/battle/trials/opening_trial.gd` 在首组入场时创建 `opening_volley.gd`，在退场时封存结果。只有这三架发射机的实弹和蓄力中断参与复盘。对照场景 `scenes/opening_trial_classic.tscn` 继承同一场景，只关闭复盘行。

## 战斗返回与本机战绩

`scripts/ui/battle_menu.gd` 管理战斗菜单、系统返回和单人暂停。联机只在确认时调用原有的主动离场流程。房主在结算前发送最后一份计分快照。`scripts/persistence/leaderboard.gd` 负责本机前十的排序、载入和原子替换，`scripts/ui/score_table.gd` 为结算页和标题共用的排名表。只有正常结算写榜。回归入口是 `tests/flight_menu_probe.tscn`。[交互和复跑](entry_ui.md#战斗菜单与历史战绩)

协议 14 新增火力支援与战功兑换。普通升级由 `scripts/battle/upgrade_draft.gd` 在抽取有效成长卡之后补足三个不同的选项。只有房主结算，火力支援复用全队主炮加速与委托快照，战功兑换沿用玩家积分。固定试飞仍走 `offer_cards`。[抽卡和复跑](lan_upgrade_draft.md)

## 哨所与本机档案

`scripts/persistence/flight_paint.gd` 统一读写涂装与哨所。独立的 `scripts/persistence/outpost.gd` 保存机组岗位、库存和设施等级，预览和开工走同一套配方。`scripts/battle/star_jobs.gd` 只对房主确认的委托、救生舱和通关累计数结算差额。完整裂隙航道沿用首次通关判定。协议 13 的委托字典加可选的救援计数，旧字段保持原义。机组和库存留在本机。

`scenes/ui/outpost.tscn` 由 `scripts/ui/outpost.gd` 处理选择、调岗、加工与升级。`scripts/ui/outpost_button.gd` 用原生按钮处理点按，`scripts/visuals/outpost_art.gd` 负责空间站画面。`tests/live_outpost.tscn` 提供与正式玩家档案隔离的试建入口。[操作和存档边界](outpost.md)

`scripts/dev.py` 在试飞启动期间也检查文件变化。连续保存时，只允许与最新文件状态一致的窗口接手。快速检查可按触控、奖励或声音分组，配乐用实时音频时钟。标题的 `scripts/ui/flyby_paint.gdshader` 为斜侧视角的机翼和尾焰分区着色。

安卓调试导出完成后，脚本检查包内清单的插件名、连接权限、联网权限，以及安卓字节码中的蓝牙插件与分帧类。此检查用于发现模板覆盖或漏打包。双机回归另验原生连接。

协议 13 的小行星生成消息携带直径、旋转速度、当前角度与耐久。加入端只旋转显示，位置、受损和击碎以房主为准。受损值沿用低频血量包，重连用实体快照。普通离场与战斗击碎沿用销毁消息的击毁标志。

`scripts/persistence/flight_paint.gd` 按首个正式场景判断是否读取个人档案。只有图形模式直接从项目的标题入口启动才读档。测试可指定独立路径。`scripts/player/wing_paint.gdshader` 只给已选配色的本机机翼着色，尾焰与航迹共用同一色板。

协议 13 增加星港委托。普通战场的 `scripts/battle/star_jobs.gd` 负责计时、碰撞、判奖与恢复。`scripts/visuals/job_art.gd` 绘制补给舱、接力环与救生舱。`scripts/ui/job_strip.gd` 在中央空位显示倒计时和进度。房主用同一个状态描述向加入端发送变化和重连快照。选卡与积分仍由 `UpgradeDraft` 和 `GameState` 结算。

Android 的 `FlightRadioPlugin.java` 负责权限、系统配对和蓝牙连接。`NearbyDevices.java` 管理大厅的限时蓝牙发现和设备去重。`FlightChannel.java` 在工作线程读写有边界的数据帧。`scripts/network/bluetooth_peer.gd` 接入 Godot 的 MultiplayerPeerExtension。它与桌面的 ENet 共用 `NetworkManager`、大厅版本检查、战斗和恢复握手。两条路径在连接前分开，手机不广播局域网房间。[连接与复跑](bluetooth_direct.md)

`scripts/network/nearby_search.gd` 只在大厅的搜索或可见请求期间轮询，取消、连接和超时都会停止。`tests/bluetooth_probe.gd` 通过 `tests/radio_stream.gd` 在两个进程间复跑手机大厅、战斗和重连。`tests/FlightChannelProbe.java` 单独验证原生帧读写。`tests/star_jobs_probe.gd`、`tests/asteroid_probe.gd` 与 `tests/flight_paint_probe.gd` 分别覆盖任务与升级、小行星和涂装持久化。

`tests/elite_pace_probe.tscn` 在普通战场用真实主炮检查精英出场间隔、破盾和反击。运行方式见[交战强度](elite-shield-table.md)。

`tests/elite_shield_probe.gd` 和同名场景检查护盾旋转、着色和重画次数。`tests/battle_performance_probe.gd` 的 `elite` 参数让同一批射击只遇到一架精英。命令和指标见[精英护盾同场复测](performance.md#精英护盾同场复测)。

`tests/formation_visual_probe.gd` 和同名场景检查普通编队的预告、补射、弹尾清除和玩家护盾。固定姿态下可以单独取图或计时，实弹、超时和加入端回执仍由普通敌机出招专项验证。[复跑说明](performance.md#普通编队齐射)

协议 12 沿用已有弹批。普通机在 `enemy.gd` 发射时启用起步加速，加入端在 `main.gd` 按同批局号启用相同规则。`bullet.gd` 负责位移和尾焰，回收重用时重置。普通机蓄力由 `ordinary_enemy_visual.gd` 绘制，保留首帧回执。

> 星环哨站校准于 2026-12-27，使用 Godot 4.6.2 和 GDScript。
>
> **本文档是代码结构的唯一权威。** 如果本文与代码不一致，以代码为准并回头修本文。
> 设计意图见 `docs/Design_Decisions.md`，开发顺序见 `docs/Development_Plan.md`。

---

## 1. 项目概览

**Space Bullet Hell** 是一款 2D 俯视角 Roguelike 弹幕射击游戏。玩家操控星际战机，在深空星域中对抗敌机、精英与 Boss，通过升级和拾取道具不断提升火力。

| 属性 | 值 |
|------|-----|
| 引擎 | Godot 4.6.2 |
| 语言 | GDScript |
| 渲染 | 像素风 2.5D，俯视平面判定，Node2D 与 CanvasLayer 负责绘制 |
| 设计视口 | 1280×720，`canvas_items` 拉伸，`expand` 随画幅扩展 |
| 纹理过滤 | 默认 0（最近邻，像素风） |
| 平台 | 桌面方向键与鼠标、Android 触屏 |
| **项目主场景** | `scenes/ui/title_screen.tscn` |
| 战斗主场景 | `scenes/main.tscn` |

普通主战场的主炮校准保存在 GameState 的本局快照中，由房主计算主炮速度并使用现有弹体批次同步。首卡推荐保存在升级批次中。输出技能的待确认状态只存在于本机，拒绝由房主同步对应飞机的计数。断线冻结时丢弃待确认输入，恢复时读回权威冷却。[规则和复跑](player_growth.md)

普通首只首领由团队第 72 次击毁触发现有首领调度，继续使用第 5 级首领配置。等待中的首领在精英击败后进入预告。房主将首领预告当前是否有效并入已有对局快照，两端复用顶部提示。首只首领的预告计时随战斗暂停。

首只普通母舰的真实退场信号在权威战斗场景内启动收场计时。Main 只在接下来的两秒内、普通敌机或陨石将要生成时暂缓投放。导演的阶段、预算、冷却和待发条目与陨石计时一起保留，加入端沿用现有实体生成与恢复消息。[收场复跑](first_boss_aftermath.md)

普通运输机的单局机会也由首只母舰真实退场开启，收场结束后检查导演的自然空档。实体沿用 Enemy 的碰撞、死亡去重以及 Main 的登记与退场。运输机沿固定轴线飞行，单独占用实体编号，普通导演仍以普通敌机数量推进。初次生成与恢复复用协议 10 的敌机载荷，初次生成的入场音标记只发一次。[运输机复跑](transport_intercept.md)

普通双人剪翼只在房主导演的既有排期上改一支涨潮阵列的位置。导演随新局重置该机会。剪翼的选敌只在权威端执行，加入端从原攻击快照看到发射点与角度。换线沿用原普通敌机的清理与序号，无额外状态载荷。[剪翼复跑](duo_shear.md)

星环哨站共用一张三角网格，两侧各放前后两份。顶点的平面坐标描述甲板，纹理坐标的第一分量存高度。着色器根据航程、高度和本机的横向位置做透视投影。每帧只更新这些参数，母舰出现时降低哨站亮度。玩家机头沿原射线，侧倾只作用于精灵。背景和机身侧板不参与碰撞、战斗随机数和网络快照。

开发时 `scripts/dev.py` 监听游戏源文件与运行素材，直接启动 `tests/live_flight.tscn`。窗口通过标准输出报告当前输入方式、静音开关和前 20 帧运行结果。监听器等新窗口通过检查后再交接，加载出错或超时只关闭本次候选窗口。导出预设排除测试场景与编辑器插件，正式运行不依赖 Python。

---

## 2. 文件结构

普通双人战斗由 Main 挂载 `scripts/battle/duo_fusion.gd`。房主按局号和母舰实体编号确认邀请、开火和解体。炮手沿用原玩家节点，临时退出受击组。换线快照保存机会和位置代次。两端由 `scripts/visuals/fusion_wings.gd` 绘制炮架与光轨，`scripts/ui/fusion_button.gd` 显示角色和能量。`tests/fusion_probe.gd` 与同名场景复跑双进程。大厅协议升至 11，旧版在进房时拦截。

```
├── project.godot              # 引擎配置 + 13 个 Autoload 注册
├── scenes/
│   ├── main.tscn              # 战斗主场景 (Node2D)
│   ├── offense_window_trial.tscn # 45 秒单人试飞，继承战斗主场景
│   ├── offense_window_trial_v1.tscn # 同入口的旧版对照预设
│   ├── opening_trial.tscn # 90 秒独立开场试飞
│   ├── opening_trial_classic.tscn # 只看总数的 03A 对照
│   ├── laser_trial.tscn # 05 母舰激光
│   ├── escort_trial.tscn # 07 双人掩护试飞
│   ├── elite_close_trial.tscn # 18 秒近身对照，继承开场试飞
│   ├── elite_close_trial_a.tscn # A 版入口预设
│   ├── elite_close_trial_b.tscn # B 版入口预设
│   ├── effects/
│   │   ├── explosion.tscn     # 爆炸序列帧
│   │   ├── hit_effect.tscn    # 命中闪光
│   │   └── screen_shake.tscn  # 屏幕震动
│   ├── entities/
│   │   ├── player.tscn        # 玩家飞机
│   │   ├── enemy.tscn         # 普通敌人（3 种类型）
│   │   ├── elite.tscn         # 精英怪（四阶段）
│   │   ├── boss.tscn          # Boss（三阶段 + 终局激光）
│   │   ├── bullet.tscn        # 子弹（通用，取用走 pool.gd 入口）
│   │   ├── asteroid.tscn      # 小行星
│   │   ├── homing_missile.tscn # 追踪导弹
│   │   ├── laser_bolt.tscn    # 激光弹
│   │   └── powerup.tscn       # 掉落道具
│   └── ui/
│       ├── title_screen.tscn  # 项目主场景，入口分流
│       ├── opening_trial_choices.tscn # 复用标题页，从近身试飞返回二级选择
│       ├── lobby.tscn         # 联机大厅（Host/Join）
│       ├── entry_backdrop.tscn # 标题与大厅共用日蚀全景
│       ├── entry_theme.tres   # 标题与大厅按钮、焦点和字号
│       ├── hud.tscn           # 抬头显示 (CanvasLayer)
│       └── mobile_controls.tscn # 移动端摇杆，技能按钮由 HUD 管理
├── scripts/
│   ├── dev.py                 # 源码试飞、文件监听、快速回归和调试导出
│   ├── battle/                # 战斗主控、局内状态、波次、选卡、掉落、实体取用
│   │   ├── enemies/           # 普通敌人、小行星、精英及裂隙猎手
│   │   │   └── boss/          # 母舰行为、仇恨、终局激光绘制及着色器
│   │   ├── projectiles/       # 子弹、导弹、激光弹
│   │   └── trials/            # 首卡、进攻窗口、开场、近身试飞及裂隙航道
│   │       └── rift_route_rules.gd # 标题、大厅和战斗共用的航道提示
│   ├── player/                # 玩家入口、输入、移动、射击、受击表现
│   ├── network/               # 联机生命周期、断线恢复、发现及鸿蒙桥接
│   ├── ui/                    # 标题、大厅、HUD（抬头显示）、移动端控件
│   │   ├── launch_veil.gd     # 首次进入标题时衔接引擎启动图，输入可跳过
│   │   ├── launch_veil.gdshader # 按原比例显示启动图，用日蚀亮边揭开菜单
│   │   └── entry_backdrop.gd  # 标题近景、尾光、僚机编队与子页调暗
│   ├── audio/                 # 背景音乐和程序化音效
│   ├── visuals/               # 通用战斗特效、视效、配色和贴图
│   │   ├── battle_backdrop.gd # 战场星空、天体、星尘及哨站的滚动
│   │   ├── orbital_station.gd # 共享的哨站网格与航程
│   │   ├── station_depth.gdshader # 甲板和塔楼投影
│   │   ├── flight_wake.gd     # 玩家双喷口轨迹和闪避残影
│   │   ├── scatter_bloom.gd   # 散射起点与发射方向
│   │   ├── mothership_drive.gd # 母舰喷口和随攻击状态点亮的导槽
│   │   └── hull_meter.gd      # 普通敌机与精英的水平血条和盾条
│   ├── persistence/           # 排行榜本地存储
│   └── generate_assets/       # 离线美术和音频生成工具
│       ├── make_backdrops.py  # 标题、巡航和母舰全景
│       ├── make_launch_art.py # 标志、近景雨燕与尾光
│       ├── make_identity.py   # 雨燕徽记、Android 图层、启动插画
│       ├── hull_art.py        # 以机体中心为原点的像素画工具
│       ├── make_swift.py      # 两名机师与五档雨燕
│       ├── make_rift_mothership.py # 母舰、精英和试飞敌机
│       ├── make_rounds.py     # 敌弹灰阶底图、直射弹、闪光、飞梭与侧舱
│       ├── make_supplies.py   # 六种补给图标
│       └── make_rupture.py    # 大型爆燃图集
├── tests/
│   ├── live_flight.gd / .tscn # 加载正式战场，提供自动演示、键鼠和模拟触摸三种输入
│   ├── live_flight_probe.gd / .tscn # 预览模式切换、双指、重试、静音
│   ├── dev_probe.py           # 隔离检查预览所用的导入缓存和引擎错误识别
│   ├── steering_probe.gd / .tscn # 逐物理帧检查推杆曲线、方向键、急转和闪避
│   ├── lan_probe.gd           # 双进程 headless 联机回归探针
│   ├── lan_probe.tscn
│   ├── curve_probe.gd         # 难度曲线门禁（数值不越界）
│   ├── wave_probe.gd          # 波次编排门禁（节奏形状不塌陷）
│   ├── combat_visual_probe.gd / .tscn   # 战斗画面、拾取时序、炮口和可选录帧
│   ├── fleet_art_probe.gd / .tscn       # 五档机体、齐射、散射、追踪、连锁、闪避与击毁
│   ├── pickup_lan_probe.gd / .tscn      # 双端拾取时序、归属、重试和边缘实拍
│   ├── lan_resume_probe.gd / .tscn       # 同连接唤醒、实际重连、晚回前台和超时
│   ├── lobby_start_probe.gd / .tscn      # 大厅同版本开局及混版提示
│   ├── rift_hunter_probe.gd / .tscn      # 猎手的实弹、破盾、重连与图形预警
│   ├── rift_hunter_pressure_probe.gd / .tscn # 猎手首攻、站桩/闪避、固定瞄准压力对照
│   ├── combat_feedback_probe.gd / .tscn # 固定事件的有声回放和反馈门禁
│   ├── pixelfx_probe.gd / .tscn、compare_pixelfx.py # 普通命中与击毁的逐帧实拍及弹体像素比对
│   ├── impact_scope_probe.gd / .tscn # 真实扣血与各武器接触，对照历史图形帧
│   ├── feedback_lan_probe.gd / .tscn    # 双端两次破盾、销毁及消息重发
│   ├── boss_dodge_probe.gd / .tscn      # 单人侧移轨迹、入场接管与双端 P2 施压
│   ├── boss_coop_probe.gd / .tscn       # 双端定向脉冲、救援、重连和击毁
│   ├── rift_inducement_probe.gd / .tscn # 航道诱敌及外焰边界的独立验收
│   ├── boss_laser_visual_probe.gd / .tscn # 束段判定、前景像素与收束的图形回归
│   ├── mixed_viewport_probe.gd / .tscn  # 双进程混合画幅边界用例
│   ├── curve_probe.tscn / wave_probe.tscn
├── docs/
├── backup_3d/                 # 旧 3D 版本存档（已废弃）
└── CHANGELOG.md
```

---

加入端子弹保持纯渲染。房主在已有实体位置包中最多附带一个已结算的子弹落点，坐标与盾面标记共 3 个浮点数。精英破盾提示由可靠护盾同步与显式破盾消息共用的状态生成。只有战斗击毁的销毁通知会在远端播放爆炸，清场继续静默。

## 3. Autoload 全局系统（13 个）

| Autoload | 脚本 | 职责 |
|----------|------|------|
| `FlightPaint` | `scripts/persistence/flight_paint.gd` | 本机涂装、选择和哨所进度的共同存档 |
| `GameState` | `scripts/battle/game_state.gd` | 全局状态真理源，信号广播中心 |
| `SFX` | `scripts/audio/sfx_manager.gd` | 8 个开火声部，11 个共享声部。玩家受击、激光预警、破盾、精英击毁、母舰光束各用 1 个专用声部。主场景按激光阶段同步声音，双人定向脉冲与究极激光互斥，共用光束声部。 |
| `BGM` | `scripts/audio/bgm_manager.gd` | 首页与大厅续播、巡航与母舰切换、预警衰减。`scripts/generate_assets/music/compose.py` 编曲并调用同目录 `synth.py` 和 `effects.py`，输出到 `assets/audio/` 与 `assets/audio/fx/` |
| `SpriteFactory` | `scripts/visuals/sprite_factory.gd` | 程序化贴图生成与缓存 |
| `Leaderboard` | `scripts/persistence/leaderboard.gd` | `ConfigFile` 排行榜持久化 |
| `Pool` | `scripts/battle/pool.gd` | 子弹 / 命中特效的取用与回收入口，不做节点复用（见 §12） |
| `NetworkManager` | `scripts/network/network_manager.gd` | 安卓蓝牙与桌面 ENet 连接，房主与加入端共用战斗协议 |
| `HotspotManager` | `scripts/network/hotspot_manager.gd` | Wi-Fi 热点（调试回退路径） |
| `NetworkDiscovery` | `scripts/network/network_discovery.gd` | 调试发现后端 |
| `HarmonyBridge` | `scripts/network/harmony_bridge.gd` | 鸿蒙原生插件适配层，插件缺失时内部回退 |
| `UpgradeDraft` | `scripts/battle/upgrade_draft.gd` | 升级选卡、超时及同步 |
| `FlightLaunch` | `scripts/ui/launch_scenes.gd` | 最后注册，负责跨标题和大厅的后台读取，交接后停止轮询 |

主战场报告完成后，标题在下一帧取回资源。收到开战或退出通知时仍同步收取。无窗口渲染器只用一个后台任务读取战场，图形窗口与手机继续并行读图。[预载释放检查](performance.md#只加载再释放)

### 3.1 GameState（`game_state.gd`）

所有数值状态的唯一真理源，**按 peer_id 独立存储**（`_player_states`，key 为 peer_id 字符串），
单机模式下 `_local_peer_id()` 恒返回 1。

| 状态分类 | 字段 | 说明 |
|----------|------|------|
| 进程 | `score`, `level`, `kills`, `total_kills`, `game_running` | 积分 / 等级 / 击杀 |
| 生命 | `current_health`, `max_health`, `shield_layers` | 初始 50，上限 2000（`HEALTH_CAP`） |
| 成长 | `shoot_level`, `shoot_speed_level`, `bullet_power_level` | 道具路径上限各不相同，见下表 |
| 冷却 | `skill_cooldown`(15s), `laser_cooldown`(10s) | 环形散射 / 激光 |
| Boss 奖励 | `laser_cd_bonus`, `extra_bullet_count`, `extra_damage_bonus`, `move_speed_bonus`, `shield_max_bonus` | 击败 Boss 后永久生效 |
| 节奏 | `elite_encounter_count`, `last_elite_threshold`, `boss_encounter_count`, `last_boss_level` | 精英 / Boss 出场控制 |

**信号**：`score_changed`、`level_changed`、`health_changed`、`game_over`、
`powerup_collected`、`shield_changed`、`skill_used`、`laser_used`、
`player_scores_changed`、`elite_spawn_requested`、`boss_spawn_requested`

**核心公式（当前实现）**：

| 公式 | 代码位置 | 说明 |
|------|----------|------|
| `kills_for_next_level = 10 + level*5` | `level_up()` | 升级所需击杀 |
| `bullet_count = min(2 + shoot_level/3 + extra_bullet_count, 12)` | `get_bullet_count()` | 最多 12 发 |
| `shoot_cooldown = max(0.27 - shoot_speed_level*0.018, 0.08)` | `get_shoot_cooldown()` | 射击间隔 |
| `bullet_damage = 3 + bullet_power_level + extra_damage_bonus` | `get_bullet_damage()` | 单发伤害 |
| `bullet_spread_angle = max(30 - shoot_level*4, 10)` | `get_bullet_spread_angle()` | 扩散角 |
| `laser_damage` | `get_laser_damage()` | 初始 5，10 级后每十级增加 10，最高 60 |
| `shield_max = (10 + bullet_power*2 + max_health*0.2) * 0.5 + shield_max_bonus` | `get_shield_max_hp()` | 护盾满值 |
| `move_speed = 1.0 + move_speed_bonus` | `get_move_speed_multiplier()` | 移速倍率 |

**成长属性上限**（三者各不相同，不要笼统写成"上限 50"）：

| 属性 | 上限 | 来源 | 满值后行为 |
|------|------|------|------------|
| `shoot_level` | **10** | `spread` 掉落 | 继续吃掉落无收益 |
| `shoot_speed_level` | **11** | `speed` 掉落、过载扳机 | 同上 |
| `bullet_power_level` | **50** | 高爆弹头、`power` 掉落 | 15 级起 `power` 掉落转为 `heal(1)` |

（`shoot_level` 满 10 时扩散角已到下限 10°，发数在 6 发左右封顶；
`shoot_speed_level` 满 11 时基础射击间隔触底 0.08s。）

**触发节奏**：

- 精英由 `GameState.elite_kill_threshold()` 按累计击毁数排期。普通局前五级与试飞沿用 `20 + level*2`，普通局之后用 `min(40, 30 + floor((level - 5)/3))`。`main.gd` 在房主侧处理与母舰的入场互斥，`elite.gd` 计算开战耐久并选择反击。
- Boss：`level % 5 == 0` 且未等于 `last_boss_level`（`level_up()`）

---

## 4. 核心游戏循环

```
title_screen._ready()
├── 单机按钮 → change_scene_to_file("res://scenes/main.tscn")
└── 联机按钮 → change_scene_to_file("res://scenes/ui/lobby.tscn")
        ├── Host → NetworkManager.create_host() → main.tscn
        └── Join → NetworkManager.join_host() → main.tscn

main._ready()
├── 创建视差星空背景 / 移动端控件 / HUD / BGM
├── Pool.setup("bullet", 40) / Pool.setup("hit_effect", 20)
├── GameState.reset_game() + 连接 level/elite/boss/game_over 信号
├── 若 NetworkManager.is_online()
│   ├── Host：为自己与已连接 peer 生成玩家
│   └── Client：请求一次完整玩家同步，60 帧内找不到本地节点则请求补生成
└── 否则：单机 _spawn_player()

main._process(delta)
├── _scroll_background()            # 三层星空视差
├── _apply_entity_interpolation()   # 联机：客户端实体插值
├── _send_network_sync()            # 联机：Host 批量同步实体
├── Boss 存活时跳过刷怪             # Boss 战独立波次
├── _spawn_asteroid() / _spawn_enemy()
└── 达到阈值时触发精英 / Boss
```

---

## 5. 玩家系统（`scripts/player/`）

玩家逻辑已从单文件拆分：`player.gd` 只保留节点装配与信号连接，具体行为分四个模块。

| 模块 | 职责 |
|------|------|
| `motion_controller.gd` | 方向键、鼠标、摇杆推力、闪避和战场边界 |
| `combat_controller.gd` | 自动射击、追踪导弹、两个主动技能、子弹生成 |
| `feedback_controller.gd` | 外观更新、转弯侧倾、机身侧板、受击闪烁、爆炸 |
| `action_router.gd` | 输入分发 |

### 5.1 移动

| 平台 | 输入 | 映射 |
|------|------|------|
| 桌面 | 方向键 | 向量归一化，三帧达到全速。两个物理帧之间的短按只消耗一次，失焦清空 |
| 桌面 | 鼠标相对位移 `event.relative` | `mouse_vel += relative * mouse_sensitivity * move_speed`，每帧 `lerp(0, 1.5*dt)` 衰减 |
| 移动端 | 左侧浮动摇杆 | 5% 死区到 80% 满推，线性推力混合 38% 平滑曲线。原向量用于显示和闪避锁向 |

触摸起点先交给界面按钮。摇杆只认领左侧空白处起手的触点，越过半径后底座随手指移动。转角在 45° 到 90° 之间时逐渐消去旧方向的速度。松开后按 45 毫秒的满速刹车时间减速。方向键优先于鼠标，清掉先前的鼠标惯性。按 Shift 或触屏闪避时保留按下瞬间的方向。联机只将输入交给本地机体。

### 5.2 子弹成长

`shoot_level` 越高，扩散角越小（`max(30 - level*4, 10)` 度）、发数越多（上限 12）。
子弹首次命中屏幕边缘会反弹并加速（×1.3），反弹后变为橙色。

普通敌机的场景带有 `ordinary_enemies` 分组。命中表现由 `Pool.Impact` 区分。房主在原有位置包的第三个数区分无类型接触（0）、盾面（1）和确认的普通敌机（−1），位置与包长沿用原格式。加入端收到旧包的 0 时画原来的程序火花；旧接收端按正数判断盾面，也能读取新房主的包。

### 5.3 追踪导弹（5 级起被动）

按等级分 5 档，发射器数量、伤害倍率、发射间隔同步提升。优先锁定 Boss 与精英，
不存在高威胁单位时才回退普通敌人。

### 5.4 主动技能

| 技能 | 触发 | 冷却 | 效果 |
|------|------|------|------|
| 环形散射 | `W` / △ 按钮 | 15s | 全向环形发射 |
| 激光 | `Q` / ○ 按钮 | 10s | 激光弹，命中后闪电链溅射 |

### 5.5 护盾

**初始 0 层，8 秒自动充能一次**（`SHIELD_RECHARGE_INTERVAL = 8.0`），充满到 `get_shield_max_hp()`。
有护盾时任何正数伤害至少消耗 1 层。**旧版「每 10 击杀获得 1 层」已移除**，仅保留 Boss 奖励的 `shield_max_bonus`。

### 5.6 外观演进

外形按 `GameState.level` 每 5 级升一档，最多 5 档。联机 P2 沿用原有的落后一档规则，最低为第一档。
第一档由 `feedback_controller.gd` 按飞机的 `peer_id` 选贴图。房主和单机使用 P1 冰蓝单中线，加入者使用 P2 淡紫双标记。两端以同一规则绘制本机和队友。机体和短尾焰由 `scripts/generate_assets/make_swift.py` 生成。
关闭 `USE_SWIFT_HULL` 或缺少对应机体贴图时，第一档走 `variants/lv01.png`。五档机体共用喷口位置。反馈控制器在每架飞机上挂一个 `FlightWake`，保留最近 13 次物理更新的位置与朝向。闪避只在真实输入成功时点亮残影，位置校正超过 48 像素、倒地或退出时清空轨迹。

主炮复用原有闪光节点的时钟，每轮记录实际发射口。散射只有一层短暂的扇瓣。光刃与追踪飞梭分别保存 11 和 15 个路径采样。母舰的 `Sprite2D/Drive` 读取现有攻击窗口，实际束宽、前锋与收束仍由激光表现节点依据原来的时钟还原。上述绘制不发送新消息。[固定实弹回放](art_audio_pipeline.md#舰队火力与碎光)

---

## 6. 敌人系统（`enemy.gd`）

| 类型 | 移动 | 射击 | 弹幕特点 |
|------|------|------|---------|
| 0 针锋 | 追踪 | 红橙单针 | 锁定后不再修正 |
| 1 剪翼 | 蛇形 | 金色三向散射 | 可分两批扫射 |
| 2 环卫 | 环绕 | 玫红六发 | 让出 80° 扇区 |
| 1 双钳 | 斜切、侧滑 | 两发外张 | 左右各 18° |
| 2 回声 | 反向绕行 | 交替发射两组三发 | 留出 96° 扇区 |

普通局的 `WaveDirector` 在投放前标记哨兵，不重抽阵型。双钳和回声沿用同档速度、生命和掉落。房主把 `sentry` 写入普通敌机的生成和恢复快照。加入端按原来的角度、炮口和批次绘制，只有实时到达的新出膛序号才播放音效。截击由 `Enemy.die` 在死亡去重后传给 `GameState.add_kill`，仅将这次积分翻倍。双方沿用协议 12，推荐同版联机。旧版客户端看不到新机型与截击提示。[出招与复跑](ordinary_enemy_attacks.md)

死亡掉落：`drop_chance = 0.20 + type*0.12`，类型为 `spread` / `speed` / `power` / `heal` / `bomb`。

`bullet_speed_mult` 是**章节主题**叠加在弹速上的倍率（`wave_director.gd CHAPTER_THEMES`）。
它必须随 `_rpc_spawn_enemy` 一起同步到客户端：客户端敌人是幽灵（不跑 AI、不开火），
但弹速是纯渲染参数，不同步的话两端弹幕速度不同，擦弹判断直接失效。

---

## 7. 精英系统（`elite.gd`）

精英是 Boss 之前的中型关卡，固定四阶段：

| 阶段 | 行为 |
|------|------|
| A 护盾压制 | 依据玩家火力和遭遇次数计算耐久，护盾约占总耐久的七分之二 |
| B 破盾暴露 | 护盾归零后固定 4 秒易伤窗口，承伤 ×1.25，HUD 横幅提示集火 |
| C 裂隙召唤 | 召唤辅助单位 |
| D 濒死三连 | 低血量时发射三连预测弹。中后期若集火跨过七成和三成半两道血线，先用下一轮打缺口环射 |

- 死亡固定掉落 **12** 个道具，半弧喷射。
- 联机下按存活玩家轮转分配 `assigned_peer_id`，归属只影响优先吸附。
- 护盾视觉只允许 `shield_circle.gd` 的圆形光晕和顶部护盾条，**禁止**方形 `ShieldSprite` 渐变纹理。外环留在盾的根节点。内侧的 `Plates` 和 `Plates/Glints` 共用旋转，分开着色，随盾一起释放。显式命名可避免占用增援机回放所用的自动编号。
- 破盾必须有环形碎裂特效。

---

## 8. Boss 系统（`boss.gd`）

Boss 是独立波次：出场时清空场上常规敌人、小行星、掉落物与弹幕，并切换背景色与 BGM。

### 8.1 三阶段

| 阶段 | 血量区间 |
|------|----------|
| 压制校准（SUPPRESSION） | 100% – 70% |
| 裂隙展开（RIFT） | 70% – 35% |
| 核心过载（OVERLOAD） | 35% – 0% |

阶段由 Host 血量权威决定，Client 只根据同步血量显示阶段名。

### 8.2 血量估算

```gdscript
old_max = max(player_dps * 42.0 * 0.95 * mult * level_scale, 900.0)
_max_health = old_max * 0.70
_max_shield_hp = old_max * 0.10
```

42 秒是旧血量的标定参数（`BOSS_TARGET_TTK_SECONDS`）。实际击败时间还取决于破盾与有效输出时长。`mult = 1.0 + boss_encounter_count * 0.2`。

### 8.3 终局究极激光炮

时序与伤害常量定义在 `scripts/battle/enemies/boss/boss.gd`。

| 常量 | 值 | 含义 |
|------|-----|------|
| `BOSS_LASER_AIM_LOCK` | `0.55` s | 蓄力结束前锁向 |
| `BOSS_ULTIMATE_LASER_CHARGE` | `2.0` s | 蓄力 |
| `BOSS_ULTIMATE_LASER_TRAVEL` | `3.0` s | 尖端推进 |
| `BOSS_ULTIMATE_LASER_HOLD_SECONDS` | `10.0` s | 持续束 |
| `BOSS_ULTIMATE_LASER_WIDTH` | `110` px | 束宽 |
| `ULTIMATE_LASER_INNER_RATIO` | `0.3` | 亮芯比例，连续停留 0.35 秒致命 |
| `BOSS_ULTIMATE_LASER_DOT_HP_PER_SEC` | `10.0` | 外圈每秒伤害 |

**伤害规则**：

- 内圈（距轴线 ≤ 16.5 像素）：连续停留 0.35 秒后由房主调用 `force_kill()`，离开或冲刺清零
- 外圈：累积器模式，`10 HP/s` 稳定扣血
- **推进阶段只检测光束当前尖端到起点的范围**（`_distance_to_beam_center` 会按 `travel_progress`
  裁剪线段终点），玩家可以跑出推进路径躲避
- 母舰持盾时可蓄力，每盾轮一次。破盾取消未发射的蓄力。非致死破盾后，已经发出的光束继续沿固定轨迹。实弹打空本体时立即停止光束、结算和拆除界面。房主记录退场编号，加入端按可靠退场消息清理并播放一次原有爆炸。炸弹仍直接击杀。

顶部战斗界面各有一条本体生命和护盾读数。舰体用四段冷色细弧显示开盾，回盾前 0.8 秒换成更短的弧。破盾在权威世界坐标绘制一次冷色碎片，位于敌弹下方，0.32 秒后自行释放。顶部同一行显示 0.55 秒的「破盾」。

普通局首只母舰由 `scripts/visuals/first_boss_cues.gd` 绘制闭合盾环、露出的机芯、聚拢断弧和本机角标。主场景仍接收既有盾相和脉冲序号，只有推进到实时新相位才播短音。回盾断弧循环移动，盾条和闭合时机以房主相位为准。短音使用现有共享声部，入场、激光警告和断裂声各走原声部。

普通首战奖励反馈复用可靠通道上的战斗退场、受领者权威属性快照与到账通知。主场景只消费当前退场对应的本机实际增量。机体和尾焰由玩家表现控制器描画，炮口反馈跟随首轮实际强化主炮，加入端在现有弹批回送后确认。激光反馈跟随本机实际确认的下一次施放。恢复快照只刷新权威属性。 [复跑与证据](first_boss_reward.md)

### 8.4 死亡奖励

不再弹选择面板。由 Host 按 peer_id **随机**发放一条持久强化
（激光冷却 / 额外子弹 / 额外伤害 / 移速），写入 `GameState`，
并在 HUD 左侧属性条下方的「Boss 强化」分组中显示。

死亡信号同步发出，奖励当场结算。Boss 在死亡帧锁定世界坐标和存活玩家，战场的 `spawn_boss_fragment` 在物理碰撞回调结束后创建六件掉落。它们按核心、治疗、速射、威力、核心、治疗的顺序落在半径 92 像素的圆上。房主登记实体后广播坐标和归属，加入端只生成副本。原战场若已结束或切换，待创建的掉落随之作废。

---

## 9. 道具系统（`powerup.gd`）

| 类型 | 效果 |
|------|------|
| `spread` | `shoot_level` +1 |
| `speed` | `shoot_speed_level` +1 |
| `power` | `bullet_power_level` +1 |
| `heal` | 回复生命 |
| `bomb` | 全屏击杀 + 屏幕震动 |
| `core` | Boss 核心碎片 |

- 磁吸为加速度曲线：320 → 720，0.35 秒。
- 联机掉落携带 `assigned_peer_id`，随实体同步到加入端，只影响优先吸附。
- **注意**：网络同步链路在 `add_child()` **之前**调用 `setup()`，因此 `setup()` 内部
  不能直接访问 `@onready` 节点（`_sprite` / `_glow`），必须由 `_ready()` 补应用。

---

## 10. UI 系统（`hud.gd`）

HUD 继承 `CanvasLayer`，**不能直接调用 `get_viewport_rect()`**（导出包中会解析失败导致整个
HUD 不生成）；需要视口尺寸时使用设计视口常量或 `get_viewport().get_visible_rect()`。

边缘机体卡显示本机与队友的机体和护盾，擦弹和构筑属性紧随本机读数。Boss 血盾读数和激光状态固定在顶部第一行，本机升级与倒计时在下一行。分数、等级和本级击杀进度沿外侧排列。历史榜在结算时填充。核心拾取的金色断环和获益文字都在敌弹下方，文字排在环外并避让屏幕边缘。

### 10.1 联机命名契约

`hud.gd:_peer_label(peer_id)` 按**角色槽位**返回标签：

```gdscript
func _peer_label(peer_id: int) -> String:
    if peer_id == 1:
        return "P1"
    return "P2"
```

ENet 分配的 Client peer_id 是随机 32 位数，**UI 任何位置都不得直接显示真实 peer_id**。
战斗中的双人记分和结算榜共用此函数。

### 10.2 技能按钮

- 桌面捕获鼠标时，Q、W、Shift 由动作路由接收。
- 选卡和技能按钮从 `gui_input` 接收各自的触点。技能就绪和冷却用图标亮度、时间和细进度条共同区分。
- 技能条锚定本机安全区右下角。桌面每格 96×100，触屏激光与散射直径 106，闪避直径 128。矮屏将三键展开成较平的弧线。机体和护盾共用状态面板，双人分数按队友面板实际底边向下排。启动参数 `-- --fps` 可显示帧率。

---

## 11. 联机架构

### 11.1 分层

```
安卓：NearbyDevices → 系统蓝牙配对 → FlightRadioPlugin → BluetoothPeer
桌面：HarmonyBridge → NetworkDiscovery → ENetMultiplayerPeer
两端：NetworkManager → 大厅确认 → 房主裁决战斗与掉线恢复
```

`HarmonyNearbyGamePlugin.kt` 仍提供手势安全区。没有发布和扫描监听器时，清理旧房间状态不初始化局域网服务。安卓蓝牙失败不会切换到桌面传输。

`NetworkManager` 统一管理连接生命周期，上层场景只监听信号，不直接操作
`multiplayer.multiplayer_peer`。

### 11.2 角色

| 槽位 | 角色 | peer_id |
|------|------|---------|
| P1 | 房主 | 固定 `1` |
| P2 | 唯一加入方 | 蓝牙固定 `2`，桌面由 ENet 分配 |

`MAX_CLIENTS = 1`，只支持 2 人。

### 11.3 权威模型

- 敌人、Boss、精英、弹幕、伤害结算**全部在 Host 执行**，Client 只做插值和 HUD
- 实体视觉副本走 RPC 广播 + `entity_id` 映射，不依赖自动场景复制
- 玩家本地直接控制移动，位置通过同步包广播

母舰受压方向由房主依据有效伤害的弹体归属和已观察到的玩家位置选定。加入端只使用已有的母舰位置与旋转包绘制侧移。

### 11.4 同步包拆分

| 包 | 内容 | 频率 |
|----|------|------|
| 主同步包 | 批量实体位置 | 每帧批处理 |
| 血量包 | 实体生命值，附当前 Boss 激光阶段序号 | 10 Hz |
| 护盾包 | 精英护盾值 | 独立 |
| 朝向包 | Boss rotation | 独立 |
| 游戏状态 | 房主的等级、击杀、各玩家属性和选卡批次 | 可靠，变更后每 100 ms 合并发送，远端选卡结算和补发时即发 |
| Boss 激光 | 实体 ID、阶段序号、光束几何、阶段年龄和 Boss 生命值 | 可靠，蓄力、推进、持续、解除各一次 |
| Boss 定向脉冲 | 实体 ID、独立阶段序号、目标槽位、目标标记、锁定端点及航道侧翼弱点事件 | 可靠。阶段和弱点状态由同一消息与母舰快照传输。弱点事件携带盾轮、侧向与剩余时间 |

拆包原因：避免所有敌人与掉落物每帧附带无效字段。

**自愈机制**：Client 在主同步包中收到未知 `entity_id` 时，限频请求 Host 重发实体快照。

选卡只由房主的实际升级触发。加入端提交本机所见批次号和卡片索引，房主从发送者身份定位卡组，确认结果与属性一起下发。重新请求玩家快照可以补齐当前批次。同级快照和已确认批次均不会重新开卡。双端须使用同一版本。[联机选卡门禁](lan_upgrade_draft.md)

Boss 生成与补发共用快照。加入端复用同 ID（实体编号）的母舰，按当前进度恢复缺失的激光画面。盾与激光使用各自单调递增的阶段序号。盾相位可靠下发，10 Hz 血量包携带同相位内只减不增的剩余盾量。激光从蓄力、锁向、发射到收束另行同步。只有破盾相位的实时首次通知会播碎片和提示。旧相位及已退场实体不会覆盖当前状态。双端须使用同一版本。[验收口径](boss_shield_rhythm.md)

定向脉冲由房主锁定世界坐标并结算伤害，目标使用玩家原槽位。航道的跟踪阶段只下发目标槽位，机体标记的位置从本机玩家节点读取。锁定后加入端绘制同一条线路，最新阶段可随母舰快照恢复，发射提示音只在收到实时新阶段时播放。过期阶段与已退场实体的通知丢弃。重连继续使用进场确定的血盾预算。[双人规则与复跑](boss_coop.md) · [航道诱敌](rift_route.md#母舰诱敌)

协议 5 的侧翼弱点与脉冲阶段各自推进序号。房主用实弹碰撞位置结算护盾奖励，加入端按剩余时间显示。同一事件的重复快照无法延长或恢复已结束的弱点，旧盾轮的事件也会被丢弃。

协议 6 在大厅先检查版本，再同步变奏预览和确认。房主发出当前修订号，加入端只确认看到的这一版，过时确认无法放行开局。开局参数指定本局规则，存于 `GameState.rift_remix` 并由裂隙航道场景读取。恢复快照核对规则，重试保留，标题入口重置为原版。

协议 7 将裂隙航道终局消息扩展为局号、通关或被击落、截断数、关段和复盘数据。复盘记录实际击毁猎手、奖励消费和母舰弱点实弹扣盾次数。终局快照复用相同字段，旧局号及重复终局消息不能覆盖画面。大厅统一拒绝与 7 不同的版本。

### 11.5 死亡 ≠ 断线

这是联机逻辑最容易写错的地方，两条流程必须严格分开：

| 事件 | 行为 |
|------|------|
| **玩家生命归零** | 有队友和救援次数时原地倒地，敌人切到存活者。到期或次数用完则观战，两人均无法行动时结算，保留联机会话 |
| **暂离或传输失联** | `LanRecovery` 冻结战斗，20 秒内允许经认证的传输回到原玩家槽位。房主权威补齐完成后解冻 |
| **玩家明确退出或恢复超时** | 清理网络实体、同步缓存、救援、待选卡组和在途子弹（`Pool.reset_all()`），提示后重载为单人场景 |

恢复前后的玩家状态键保持为原槽位，传输 ID 只用于路由和引擎权限。新连接在接入战斗远程调用前先通过 `SceneMultiplayer` 认证。详细流程与测试见[双人局后台恢复](lan_resume.md)。

房主按物理帧推进倒地截止时间，先判到期，再以队友已确认的位置判入圈。救援状态加入现有可靠游戏快照，序号在客户端应用属性前去重。HUD 和战场圆圈读取相同状态，无客户端救援请求。[救援专项](lan_rescue.md)

### 11.6 Boss 生成兜底

Boss 触发时若精英仍在场，`_on_boss_spawn_requested` 只记录 `_pending_boss_level`；
精英死亡后通过 `_consume_pending_boss_spawn()` 消费。
`_is_elite_blocking_boss_spawn()` 与 `_has_active_boss()` 都会清理无效或
`is_queued_for_deletion()` 的引用，避免旧引用永久阻塞 Boss 生成。

### 11.7 玩家位置同步为什么不用 MultiplayerSynchronizer（2026-09-27 改造）

`player.tscn` 曾经挂 `MultiplayerSynchronizer` 同步 `position` / `rotation`，
现已移除，玩家位置改由 `main.gd` 显式同步：

```
Host  _batch_sync_players()   ── [pid, x, y, rot] × N ──▶  _rpc_sync_player_states()
Client _rpc_report_player_state() ── [pid, x, y, rot] ──▶  Host _apply_remote_player_state()
两端 _apply_player_interpolation()  目标点插值（alpha = delta * 18）
```

| 项 | 值 |
|----|----|
| 频率 | `ENTITY_SYNC_INTERVAL = 0.022`（约 45Hz，与敌人/子弹同一节拍） |
| 载荷 | `PLAYER_SYNC_STRIDE = 4`：`peer_id, x, y, rotation` |
| 可靠性 | `unreliable`（丢一包无所谓，22ms 后就有下一包） |
| 方向 | 每个玩家节点只有**持有端**发送，对端只应用；本机节点永不接受远端坐标 |

**移除原因**：引擎的场景复制（`SceneCacheInterface`）依赖"同步器节点路径能被解析到"，
而本项目是每端各自 `change_scene_to_file("main.tscn")`，客户端挂载战斗场景
必然晚于 Host 开始广播，于是引擎持续报

```
Node not found: "Main/1/MultiplayerSynchronizer" (relative to "/root")
Failed to get path from RPC: Main
Invalid packet received. Requested node was not found.
```

并**丢弃后续同步包**。实测后果：客户端约 2/3 概率完全拿不到 Host 的玩家节点
（画面少一个人、位置不同步），且 `set_multiplayer_authority(peer_id)` 非递归时
同步器权威停在默认的 1（Host），会把 P2 幽灵坐标灌到客户端本机玩家上。

> 回归网：`tests/lan_probe.gd` 的 `c4`（远端幽灵跟随 Host）、
> `c7`（本机玩家不被幽灵坐标覆盖）、`h7`（Host 幽灵被客户端驱动）、
> `c5`/`h5`（两端玩家节点数恒为 2）、`h8`/`c13`（不得再挂引擎同步器）。

### 11.8 RPC 寻址与入局期噪音

`@rpc` 以**节点所在场景路径**寻址，本项目即 `Main`。客户端还停在大厅（或探针
场景）时 `/root/Main` 不存在，Host 已经开始广播，引擎就会报找不到路径并丢包。
这是既有设计的固有现象，丢掉的包由 `_request_entity_snapshot_from_host()`
自愈机制补齐（`_rpc_sync_entity_positions` 见到未知实体 ID 时触发）。

`tests/run_probe.sh` 会打印这类错误的数量。标准回放直接建房，不经过标题和大厅。过去加入端每次连接都等满 200 毫秒才进场。房主在这段时间已能发包，因此直连回放现在收到连接成功信号就继续加载，只在未成功时保留轮询间隔。冷启动和真实进房另用 `tests/run_lobby_entry_probe.py` 检查，要求双方都没有寻址错误。

### 11.9 玩家节点生成时序

协议 8 的首次名单请求由常驻的 `NetworkManager` 收到。加入端每隔 100 毫秒带本局编号请求，直到两架飞机及本机输入绑定完成。房主只给当前连接的稳定槽位发送，先同步局号与属性，再补发同一份玩家名单。同局同槽位复用实例，旧局生成消息丢弃。房主确认后开始发送战斗位置同步，变奏模式此时才推进关段时钟。首次等待 3 秒后显示重试或返回提示，换线恢复仍走原局快照和既有时限。[入局证据和复跑](rift_duo_acceptance.md)

双人变奏预览时，两端预载战斗和表现控制器，让第一架飞机生成时复用缓存。脚本引用在飞机接手后释放。预载完成状态不参与开局和入局确认。[冷启动分段数据](rift_duo_acceptance.md#变奏入局--冷启动资源加载)

协议 9 在定向脉冲的实时消息和恢复快照中加入双人变奏盾沿状态。房主按稳定槽位记录标记者和命中者，状态序号防止旧窗口复开。成功回执沿用带局号的航道消息，恢复快照只同步窗口状态。[母舰双向牵制](rift_duo_acceptance.md#母舰双向牵制)

协议 11 增加双星合体。加入者的邀请与开火请求携带对局、母舰、邀请和发射序号，房主按连接对应的战斗槽位校验，伤害与消耗由房主计算。合体期间每 0.25 秒校正计时，闪避、开火与解体即时通知。加入端暂停上报独立坐标，分离时更新位置代次以拒绝在途旧坐标。换线先解体再同步。大厅在入局前拒绝协议 10。[双星合体](boss_coop.md#双星合体)

协议 10 在普通主战场增加带局号、实体编号和阶段序号的普通敌机出招消息。房主收到加入端绘制回执后才开始计算可读时长。普通敌机的生成补发带当前出招快照，重连清理旧预告和本轮普通弹。大厅在入局前拒绝协议 9。[普通敌机出招](ordinary_enemy_attacks.md)

普通双人冷启动期间，加入端临时提高 ENet 补偿低延迟样本时的限流回升步长。房主确认就绪后 1500 毫秒恢复原配置。弹体和位置沿用既有传输方式。[首次开火分段与复跑](lan_first_fire.md)

原版裂隙加入端复用同一回升与清理路径，保持原有出怪时序及协议 9。[原版裂隙分段与复跑](rift_original_entry.md)

双线截击从独立标题入口启动同一个变奏大厅，用发现服务已有的房间名区分，连接时在原大厅校验消息中核对两端入口。房主在 `rift_route_trial.gd` 中运行独立时序。干扰机、预警、实弹、脉冲端点和结算均复用航道消息及恢复快照。[玩法与验收](dual_intercept.md)

---

## 12. 帧率与渲染后端

### 12.1 三档频率的分工

| 项 | 值 | 理由 |
|----|----|------|
| 渲染帧率上限 | `application/run/max_fps = 120` | 保留 vsync，实际帧率 = min(120, 显示器刷新率) |
| 物理频率 | `physics/common/physics_ticks_per_second = 60` | 弹幕游戏的判定与手感基准不随渲染帧率变化；联机探针的时序断言按 60Hz 物理帧计数 |
| 物理插值 | `physics/common/physics_interpolation = true` | 渲染 120 / 物理 60 时补中间帧，消除整块跳动 |

**高速抛射物显式关闭插值**：`bullet.gd` / `laser_bolt.gd` / `homing_missile.gd`
在 `_ready()` 里设 `physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF`。
子弹一个物理帧位移可达 10px，插值会让渲染位置落在两个物理帧之间，
与命中判定错开半帧（视觉上像"打偏"）。

**本项目所有运动/计时都是秒或 delta 驱动的**（鼠标惯性 `1.5 * delta`、
受击闪烁 `_invincible_timer` 秒、爆炸 `FRAME_INTERVAL` 秒、屏幕震动
`_duration` 秒），所以提高渲染帧率不会改变任何手感数值。

### 12.2 渲染后端：GL Compatibility（2026-09-27 切换）

`rendering/renderer/rendering_method = "gl_compatibility"`（移动端同）。

同一战斗场景实测（AMD Radeon Pro 5300M，macOS）：

| 后端 | 帧率 | 平均帧耗时 |
|------|------|-----------|
| Forward+（Vulkan / MoltenVK） | 102 fps | 9.80 ms |
| **GL Compatibility** | **276 fps** | **3.62 ms** |

瓶颈在 macOS 的 Vulkan 路径而不是游戏逻辑——把渲染分辨率减半帧率几乎不变
（114.6 → 112.8 fps），已排除填充率瓶颈。本项目是纯 2D CanvasItem 绘制，
无着色器、无 GPU/CPU 粒子系统，Compatibility 后端功能上完全够用。

> 注意：换后端后需要重新验证视觉表现（移动端导出同样受益）。
> 若未来引入 3D 或需要某些 Compatibility 不支持的效果，再评估切回 Forward+。

### 12.3 太空背景

`scenes/main.tscn` 的 Backdrop 位于独立的显示画布。`battle_backdrop.gd` 按战斗时间推进星云、天体、星点和近景星尘。`scripts/visuals/orbit_scroll.gdshader` 等比取样纵向循环的星云与天体，两层星野各自平铺。窗口变化时重新计算覆盖范围，战斗裁剪和坐标由原相机单独处理。

`battle_backdrop.gd` 接到母舰状态切换时，把上一条航线叠到新图上方，用 0.92 秒淡出并隐藏。两条航线记录各自滚动位置，共用星云进度。相同状态不重播，中途反转时交换贴图并沿用画面比例。

星野初始化使用自己的固定种子，滚动只改变位置。原有的 Boss 战阶段通知控制全幅贴图。用 `tests/battle_backdrop_probe.tscn` 对照背景显示与隐藏时的刷怪、抽卡和实际受击轨迹。

Main 在房主和加入端的 `_rpc_set_boss_bg` 里应用同一个阶段值并切换配乐。加入端请求玩家快照时会补收当前阶段。战斗用一个 `AudioStreamSynchronized` 同步主曲和四小节打击乐。Main 每 0.2 秒读取一次本机交火状态，BGM 平滑调整第二轨的增益，换段和预警仍作用于整个播放器。结算、退回标题或断线退场会清理播放和待执行的淡入淡出。

## 13. 性能优化措施

性能对照从标题页实际出击，固定种子、物理步长和触屏布局，分别测巡航、密集弹幕、追踪贯穿和母舰激光。看每帧墙钟耗时的中位数、慢帧、同屏数量和返航后的存活节点。比较前后要核对出弹、命中与回收，不能用降低分辨率、少发子弹或跳过判定换取更短的帧时间。测法见[战斗性能复跑](performance.md)。

| 优化项 | 位置 | 说明 |
|--------|------|------|
| 首次出击 | `ui/title_screen.gd`、`ui/launch_scenes.gd`、`ui/entry_scenes.gd`、`scenes/ui/entry_scenes.tres` | 游戏包在标题出现前准备大厅和哨所。两条场景引用放在一份可释放的资源中。哨所场景持有背景和图集。战场通过 `main.tscn` 声明战机、操控、陨石与背景贴图，允许并行读取。大厅和哨所无需等待主战场 |
| 首波前的准备 | `battle/encounter_assets.gd`、`battle/enemies/enemy_state.gd`、`battle/enemies/boss/boss_laser_cycle.gd` | 主战场直接引用首帧陨石、敌机状态和激光时序。战机可用后继续加载敌机、掉落和光束。如果试飞立即需要这些资源，在当前帧取回同一份结果 |
| 普通机绘制 | `battle/enemies/ordinary_enemy_visual.gd`、`hull_batch.gd` | 巡航复用机型和尾焰模板。环卫机的圆盘随父节点移动，三根臂逐根投影后合并提交。炮口预警单独绘制与计时 |
| 追踪贯穿 | `battle/projectiles/bullet.gd` | 单次选敌只取一次弹体坐标，优先判断距离，再排除已穿过的目标 |
| 补给显示 | `ui/hud.gd` | 复用机体的扩散、射速和威力条，母舰强化变化时单独更新 |
| 性能回放 | `tests/battle_performance_probe.gd`、同名场景、`tests/run_battle_performance_probe.py` | 交替运行两个项目，先核对工作量，再统计慢帧和内存。光束独立点火和高火力交火分段测 |
| 追踪回路 | `battle/pool.gd`、`battle/projectiles/bullet.gd`、`tests/homing_probe.gd` 与同名场景 | 只在敌机名单和顺序都相同时复用筛过类型的候选。每颗弹仍用当下的位置和各自的贯穿记录转向 |
| 星空平铺贴图 | `main.gd` `_build_star_tile()` | 305 节点 → 3 节点 |
| 渲染后端 | `project.godot` | GL Compatibility，比 Forward+ 快 2.7 倍 |
| 物理插值 | `project.godot` | 120fps 渲染下补中间帧 |
| 子弹贴图缓存 | `sprite_factory.gd` `_bullet_cache` | 同类型复用 |
| 道具贴图缓存 | `sprite_factory.gd` `_powerup_cache` | 5 种道具只生成一次 |
| 子弹取用入口 | `pool.gd` | **不做节点复用**（见下），只统一 acquire/release/reset_all |
| 护盾防抖 | `player.gd` `_shield_dirty` | 同帧多次信号只重建一次 |
| 玩家护盾 | `shield_ring.gd` | 收拢后保留弧翼与端线，两个反光节点绕护盾中心转动 |
| 道具纹理延迟 | `powerup.gd` `call_deferred("_apply_sprite")` | 不阻塞死亡帧 |
| 客户端性能档 | `main.gd` `_apply_client_perf_profile()` | 非服务器端降级 |
| 实体同步包压缩 | `main.gd` | 5 字段 `PackedFloat32Array` + 护盾/朝向独立包 |
| 玩家位置同步 | `main.gd` `_batch_sync_players()` | 4 字段，45Hz，2 人仅 8 float |

> `pool.gd` 现状：`release()` 一律 `queue_free()`，池化已下线。
> 早期把节点挂在 Pool 下复用，五次返工（`3c8527b → c5e503c → be12daf →
> 1bb5882 → 241f634`）都栽在"already has a parent"和归还时序上。
> 恢复真池化前必须先补齐归还时的状态重置（速度 / 位置 / 计时 / 特效）。

---

## 14. 数据流图

```
              ┌────────────────────────────────┐
              │  GameState (Autoload 真理源)   │
              │  积分/等级/血量/护盾/冷却/奖励  │
              └───────────────┬────────────────┘
                signals       │        signals
      ┌─────────────────────┼─────────────────────┐
      ▼                     ▼                     ▼
┌───────────┐        ┌───────────┐         ┌───────────┐
│   HUD     │        │  Player   │         │   Main    │
│ 刷新显示  │        │ 移动/射击 │         │ 刷怪/节奏 │
└───────────┘        └─────┬─────┘         └─────┬─────┘
                            │ instantiate         │
              ┌─────────────┼─────────────┐      │
         ┌────▼────┐  ┌─────▼─────┐  ┌────▼───┐  │
         │ Bullet  │  │  Missile  │  │ Laser  │  │
         │ 碰撞    │  │  追踪AI   │  │ 闪电链 │  │
         └────┬────┘  └─────┬─────┘  └────┬───┘  │
              └─────────────┼─────────────┘      │
                            ▼                    ▼
                  ┌───────────────────┐   ┌──────────────┐
                  │ Enemy / Elite /   │   │ NetworkMgr   │
                  │ Boss              │   │ → ENet Peer  │
                  │ take_damage()→die │   │ → RPC 广播   │
                  └───────────────────┘   └──────────────┘
```

---

## 15. 键位映射

| 键位 | PC | 移动端 |
|------|-----|--------|
| 移动 | 鼠标移动 | 左侧摇杆 |
| 自动射击 | 始终开启 | 始终开启 |
| 技能 1（环形散射） | `W` / △ 按钮 | △ 按钮 |
| 技能 2（激光） | `Q` / ○ 按钮 | ○ 按钮 |
| 闪避 | `Shift` | 闪避按钮 |
| 释放鼠标 | `ESC` | — |
| 全屏切换 | `F11` | — |

---

## 16. 验证

`tests/combat_balance_probe.gd` 与同名场景验证耐久、武器成长和光束接触。`tests/flight_replay.gd` 与同名场景驱动实战录制。数值入口见[交战强度](elite-shield-table.md)。

`tests/battle_music_probe.gd` 用实时时钟检查切歌、循环、警报衰减和武器声部复用。固定帧率的启动、战斗反馈测试在退出前通过 `tests/audio_drain.gd` 给独立混音线程留出释放时间。

`tests/launch_probe.tscn` 和 `tests/launch_probe.gd` 继承真实标题场景，从冷启动首帧检查过渡、首次触摸和返回首页。运行方式见[入口复跑](entry_ui.md#复跑)。

`scenes/offense_window_trial.tscn` 由标题单独启动。它继承战斗主场景，在 `scripts/battle/trials/offense_window_trial.gd` 接管试飞的出生和发射时钟。扇弹复用普通敌机的弹体生成入口，由后排在场状态决定。新版在发射者的死亡信号上核对当前蓄力的截止帧，用试飞自带的绘制节点和短音反馈中断。选卡前可切到 `offense_window_trial_v1.tscn` 的旧版预设。重试沿用预设，离场清除临时选卡。[搭配与复跑](offense_window_trial.md)

`scenes/opening_trial.tscn` 也是独立单人入口。`scripts/battle/trials/opening_trial.gd` 给普通敌机安排站位、蓄力和齐射，在第 20 秒用 `UpgradeDraft.offer_cards` 调用正式三选一，在镜像编队入场后调用主场景的精英生成。试飞结束走主场景的实体、控件清理，使用自己的结果面板。[输入、实弹与验收](opening_trial.md)

`scenes/elite_close_trial.tscn` 从开场试飞的镜像队开始。B 只在这个场景监听主炮完成的直接碰撞，依照精英原有破盾时钟和本机距离补伤害。标题页的二级选择分别加载 A/B 场景预设，重试通过原场景重载保留版本。近身试飞返回时重用标题页，在 `opening_trial_choices.tscn` 中打开同一选择。[对照入口和实测](elite_close_trial.md)

首卡试飞复用 `scenes/main.tscn`。子场景 `scenes/first_card_trial.tscn` 和 `scripts/battle/trials/first_card_trial.gd` 只接管首次二级选择与随后 550 个物理帧。固定出生表、撤离、预告和扇弹都在该脚本内。常规抽卡和试飞通过 `UpgradeDraft.offer_cards` 共用确认、加卡及超时路径。

标题页在自己的按钮区显示两种中性选择。短场景 `first_card_trial_a.tscn` 和 `first_card_trial_b.tscn` 继承同一试玩场景，选版附在场景上，重载直接保留。场景切换等按键与触摸处理结束后再执行。行动提示仍画在背景层，直接运行时沿用 `--trial-hint`。选卡来源保存在当前升级记录，继续复用原确认信号。标题入口及 `--trial-log` 启用本地结果记录。

`tests/first_card_wave_probe.gd` 核对实际出生、弹体及逐帧走位。`tests/first_card_timing.gd` 供普通局和完整试飞记录精英、Boss 时序。`tests/first_card_controls_probe.tscn` 覆盖双指操作，`tests/first_card_entry_probe.tscn` 走实际标题、选卡、重试与返回。`python3 tests/run_first_card_probe.py` 统一运行对照与回归。给脚本传入输出目录和 `--column` 可单跑贯穿与威力的首队对照，保存首次双中的两个碰撞时刻、清队与退出时刻、实际失血和航线。[实测记录](first_card_trial.md)

`tests/boss_pace_probe.tscn` 直接实例化普通单人战斗。其脚本继承上述时间记录器，监听生产子弹碰撞、精英及 Boss 的死亡信号，区分选卡等待、入场等待和可交火时长。`tests/run_boss_pace_probe.py` 保留逐局日志、出生和事件明细。引擎报错与采样结果分别记账，出现报错时命令最终退出 1。[首只 Boss 基线与真人试玩](boss_pace_baseline.md)

`tests/boss_lifecycle_probe.gd` 和同名场景覆盖主炮击败、清屏炸弹、结算与换场，图形模式可逐像素核对盾片上方的敌弹。`bash tests/run_probe.sh 18870 boss` 运行双进程的护盾、掉落、归属和奖励检查。

```bash
# 1. 项目可加载
godot --headless --path . --quit

# 2. 主场景可运行（覆盖 _ready / _process 链路，--quit 不够）
godot --headless --path . --scene res://scenes/main.tscn --quit-after 20

# 3. 联机回归门禁（推荐：自动起双进程、收口退出码、扫描引擎报错）
tests/run_probe.sh 7788          # 全绿才 exit 0，耗时约 40~60 秒

# 3'. 手工跑探针（需要看实时日志时）
godot --headless --path . res://tests/lan_probe.tscn -- host 7788   &
godot --headless --path . res://tests/lan_probe.tscn -- client 7788

# 4. 难度曲线门禁（改任何难度数值后必跑，headless 单进程，几秒出结果）
godot --headless --path . res://tests/curve_probe.tscn

# 5. 波次编排门禁（改 wave_director.gd / 阵型 / 章节主题后必跑）
godot --headless --path . res://tests/wave_probe.tscn

# 6. 移动端交互门禁（改 HUD 按钮 / 触摸 / 视口自适应后必跑）
godot --headless --path . res://tests/mobile_check.tscn

# 7. 战斗画面、拾取反馈和首档机体的炮口与碰撞
godot --headless --fixed-fps 60 --path . res://tests/combat_visual_probe.tscn
```

`run_probe.sh` 判定失败的条件（任一命中即 `exit 1`）：

| 条件 | 说明 |
|------|------|
| `host_rc` / `client_rc` 非 0 | 探针内部有断言失败（`_summarize()` 统计后 `quit(1)`） |
| `failed_assert > 0` | 日志里出现 `pass=false` |
| `script_errors > 0` | 出现 `SCRIPT ERROR` |
| `engine_errors > 0` | 出现运行期 `ERROR:`（已排除 at-exit 泄漏噪音与 §11.8 的入局期寻址噪音） |

已知噪音放行清单见 `tests/run_probe.sh` 的 `NOISE` / `KNOWN` 变量，
两类噪音的计数都会打印，便于观察是否劣化。

### 16.1 难度曲线门禁

`tests/curve_probe.gd`（headless 单进程，不需要 ENet）直接 `load("res://scripts/battle/main.gd")`
调用 `compute_enemy_speed()` / `compute_post_elite_multiplier()`，断言：

| 断言 | 含义 |
|------|------|
| `cap_is_80_percent` | 玩家极速 260 → 敌速上限恰好 208 |
| `enemy_speed_never_exceeds_cap` | 1~60 级 × 3 种敌人的速度都不超过 208 |
| `speed_monotonic` | 封顶后允许持平，但不能越往后越慢 |
| `post_elite_multiplier_capped` | 精英乘区不超过 2.2 |
| `curve_grows` | L60 速度 > L1 的 2 倍，防止曲线被改成死水 |

> 这道门禁存在的理由：难度墙在 2026-09-27 之前已经悄悄长了一年，
> 12 级就超过玩家速度，而当时没有任何测试能发现——所有测试都在测联机与手感，
> 没人测过数值曲线本身。

常规双进程探针共 **40 项**（房主 24 项、加入端 16 项），覆盖：

- 死亡 ≠ 断线：P1 被 Boss 终局激光内圈持续命中击毁后，P2 会话存活、不回退单机
- P1/P2 槽位命名：记分牌不暴露真实 ENet peer_id
- 房主和加入端都能辨认两艘雨燕，拾取确认只给拾取者播放一次断环
- 终局激光时序：蓄力 120 物理帧（2.0s）、推进阶段只检测尖端
- 束外玩家零伤害：推进 3s + 持续 10s 全程逐帧采样 P2 血量
- 精英在场时 Boss 触发进入 pending，杀精英后补发
- 玩家同步归属：远端跟随 Host / 本机不被幽灵覆盖 / 幽灵被客户端驱动
- 玩家节点数恒为 2，且不再挂引擎 MultiplayerSynchronizer

探针注意事项：

- 探针自身是启动时的 `current_scene`，**不能用 `change_scene_to_file()`** 进主场景
  （那会把探针当旧场景释放掉），必须手动 `root.add_child()` 并接管 `current_scene`。
- Godot 4 的 `multiplayer.multiplayer_peer` 默认是 `OfflineMultiplayerPeer`，**永不为 null**，
  不能用它判断「是否已在连接」，必须走 `NetworkManager` 的 `connection_succeeded` /
  `connection_failed` 信号。
- headless 默认无上限跑帧，时序断言必须用 `Engine.get_physics_frames()` 计数，
  并在 `_ready()` 里设 `Engine.max_fps = 60` 让墙钟与游戏时间 1:1。
- **先 `is_instance_valid()` 再 `as` 强转**：节点随时可能被 `queue_free()`，
  顺序反了会每帧刷 `Trying to cast a freed object`（数千条/秒，会污染整轮结果）。
- **两端收尾时间要算好**：Host 要等激光推进 3s + 持续 10s 跑完才做最后断言，
  客户端必须在这段时间保持在线（客户端收尾 12 秒、Host 收尾 5 秒）。
  否则 Host 会把 P2 判为掉线，连带 `session_alive` 与 `no_fallback` 一起失败。

### 16.3 波次编排门禁

`tests/wave_probe.gd`（headless 单进程，不需要 ENet）直接 `load("res://scripts/battle/wave_director.gd")`，
共 32 项，覆盖 25 项节奏不变量、3 项双人剪翼检查和 4 项哨兵与 V 字队形检查。与 §16.1 的曲线门禁互不替代。

| 断言 | 含义 |
|------|------|
| `rhythm_baseline_matches_main` | 编排器里的旧版刷怪常量与 `main.gd` 一致（防校准基准漂移） |
| `phase_shape_normalized` | `PHASE_SHAPE` 四数和恰好 = 拍数 |
| `chapter_mean_matches_legacy` | 1~60 级章节平均速率 ≡ 旧版速率（误差 <0.5%） |
| `crest_over_lull_is_strong` | 峰谷比 ≥ 3.0（张弛没塌） |
| `lull_is_a_real_breather` / `crest_is_a_real_peak` / `surge_is_elevated` / `setup_is_around_baseline` | 四拍各自的绝对高度 |
| `phases_are_distinct` | 四拍形状互不相同 |
| `mean_rate_monotonic` | 平均速率随等级单调不减 |
| `formation_size_in_range` / `formation_interval_in_range` | 阵型规模 2~8、退潮恒 1；间隔 1~5 秒 |
| `throughput_supports_rate` | 闸门撑得住设计速率（否则预算被饿死） |
| `spawn_points_offscreen` | 6 阵型 × 8 规模 × 12 种子，逐点校验出生点在屏外 |
| `screen_cap_respected` / `director_actually_spawns` | 10 分钟模拟不破同屏上限、确实在出怪 |
| `formations_do_not_repeat_back_to_back` | 阵型不背靠背重复（按**排期**统计，不按出场） |
| `chapter_theme_in_range` / `chapter_matches_boss_cadence` | 主题倍率安全、章节号与 Boss 每 5 级对齐 |
| `lull_is_a_trickle_not_a_void` / `lull_trickle_rate_matches_design` | 退潮是涓流而非空屏 |

两类门禁为什么必须分开：有人为了让浪峰更刺激而调大 `PHASE_SHAPE` 时，
`curve_probe` 会全绿（速度没越界），但整局难度已经悄悄涨了——
只有 `chapter_mean_matches_legacy` 能抓住。

---

## 17. 关卡编排（`wave_director.gd`）

改造前 `main.gd` 用两个定时器随机刷怪（`max(1.2 - 0.06L, 0.45)` 秒 1 只 + 每 8 秒补 1 只），
敌人类型 `randi()%3`、出生点四边随机。问题不是慢，而是**没有形状**：
同屏压力是一条恒定直线，且四条压力通道在 L13~L56 全部触顶（见 `docs/level_design_proposal.md`）。

现由 `scripts/battle/wave_director.gd` 接管全部杂兵投放：

| 概念 | 取值 |
|------|------|
| 乐句 | 4 拍 × 16 秒 = 64 秒一章：`起拍 / 涨潮 / 浪峰 / 退潮` |
| 形状倍率 | `[0.910, 1.254, 1.486, 0.350]`，和恰好为 4（章节平均 ≡ 旧版速率） |
| 威胁速率 | `threat_rate(level, phase) = legacy_rate(level) × PHASE_SHAPE[phase]` |
| 阵型 | `line` / `column` / `vee` / `pincer` / `ring` / `swarm`，按拍限定词表 |
| 阵型规模 | `clamp(3 + level/3, 3, 8)`，退潮恒 1 |
| 章节主题 | 压制 / 超载 / 蜂群 / 离子风暴，每 5 级换一个 |

**运行模型**：编排器按 `threat_rate` 累积"威胁预算"，攒够一次阵型的规模就排期投放；
`FORMATION_INTERVAL` 只是闸门，防止预算积压后一次性倒出一大坨。
阵型内部按 `FORMATION_STAGGER = 0.12s` 错峰，出生点全部在屏幕外 `SPAWN_MARGIN = 44px`。

**接入点**：`main.gd` 的 `_tick_wave_director()`（在 `_process` 中，精英/Boss 在场时提前 return）
→ 取出 orders → `_spawn_enemy_at(type, pos)` → 叠加章节主题 → 生成 / `_rpc_spawn_enemy`。

**联机**：编排器**只在 Host 权威运行**（客户端 `_tick_wave_director` 直接 return），
出怪点照旧走既有 `_rpc_spawn_enemy` 广播，因此两端看到的波次天然一致，
**不新增同步包**（只有 `bullet_speed_mult` 一个新字段挂在已有生成包里）。

---

## 18. 移动端适配（2026-09-28）

### 18.1 视口与全屏

| 设置 | 值 | 位置 |
|---|---|---|
| 拉伸模式 | `canvas_items` + `aspect=expand` | `project.godot` |
| 手持方向 | `0`（Landscape） | `project.godot` |
| 沉浸模式 | `immersive_mode=true` | `export_presets.cfg` |
| 边到边 | `edge_to_edge=true` | `export_presets.cfg` |

`edge_to_edge` 必须为 true：Android 15（API 35）起对 targetSdk=35 的应用
强制边到边显示，此时再声明 false 会触发兼容模式把窗口塞进安全区，
表现就是"画面没有全屏"。

### 18.2 视口自适应的访问口（`main.gd`）

| 访问口 | 替代原来写死的 |
|---|---|
| `NetworkManager.battle_size(world)`、`_screen_center_x()` | 世界边界与入场中心。单机取当前逻辑视口，联机取开局协议尺寸 |
| `_center_camera_on_viewport()` | 联机等比取景，单机沿用 1 倍缩放，监听 `size_changed` |
| `world_to_screen()`、`screen_to_world()` | 世界与显示器坐标的正逆变换，含相机缩放、偏移、震屏与窗口位置 |

`Backdrop` 的底色和两层视差星空覆盖整块本地画布。Boss 进退和两端染色共用 `_rpc_set_boss_bg`。界面在独立的 CanvasLayer 上布局，摇杆和按钮继续按本机安全区处理。

双人局以世界左上角 (0, 0) 为原点。房主通过可靠的开局消息发送协议尺寸 1280×720，加入端确认后进入战斗。玩家中心可到 (24, 24) 至 (1256, 696)，主炮首次反弹距边 10，普通敌弹飞出边界 60 后回收。导演、陨石、精英、Boss 和双方的弹道副本使用同一矩形。房主接收玩家位置时也执行边界检查。

相机看向世界中心 (640, 360)，缩放取画布宽高分别与战场相比所得的较小值。1600×720 画布左右各余 160，1280×960 画布上下各余 120，1280×720 画布恰好铺满。战斗绘制仍裁到世界矩形，额外区域延展背景并可承载本机界面。震屏位移夹在各轴余量内，贴边轴没有平移震动。屏幕坐标先逆变换到画布，再映射到当前世界。鼠标惯性和摇杆传方向，技能与选卡接收画布触点，世界锚定效果和飞机走同一相机。联机只同步世界坐标。

普通拾取文字从世界变换到本机界面画布。核心文字用同一变换算位置，再放回世界层，使用安全区和战斗裁剪区的交集，保持在敌弹下面。[拾取结算与验收](lan_pickup.md)

客户端载入后立即请求玩家快照，补发按经过的时间计时。两端同时生成素材时，渲染帧数无法代表网络已等待的时间。短时失联保留联机世界与取景，恢复超时或确认退出后恢复本地战场和相机，再按原流程重载。

#### 跨画幅联机验收

在 `a54f20d` 用 960×720（4:3）房主与 1600×720（20:9）加入端复现。画面空间来自 Godot 的等比扩展，内侧限位来自共享战场，连续亮线来自 `Main._draw()`。用同一入场构图沿接缝取 64 个样点，旧版平板有 64 个显著亮点，手机有 61 个。移除边线后分别为 1 和 0，和零散星点一致；战斗物体裁剪仍通过图形验收。16:9 仍铺满战场，平移震屏在这一画幅没有取景余量。

以下命令用 Godot 4.6.2 运行。传入已有截图目录时，两端均开启图形窗口。画面包含贴边，手机和平板组合还会拍摄掉落、救援和激光同屏。省略目录可复跑无窗口版。

```bash
mkdir -p /tmp/sbh-mixed-displays
export PROBE_KEEP_LOGS=1
bash tests/run_probe.sh 7790 wide-tablet-host /tmp/sbh-mixed-displays
bash tests/run_probe.sh 7791 wide-tablet-client /tmp/sbh-mixed-displays
bash tests/run_probe.sh 7792 wide-host /tmp/sbh-mixed-displays
bash tests/run_probe.sh 7793 wide-client
bash tests/run_probe.sh 7794 rescue
bash tests/run_probe.sh 7795 boss
bash tests/run_probe.sh 7796
godot --headless --path . res://tests/mobile_check.tscn
godot --headless --fixed-fps 60 --path . res://tests/battle_presentation_probe.tscn -- verify "" touch inset
```

专项走真实大厅和 ENet。4:3 与 20:9 的两端通过模拟触摸飞到四边四角，记录队友的归一坐标、子弹折点、离场回收和 Boss 入场。随后向安全区内投递 Godot 触摸事件，同时测试移动、闪避与选卡，并检查世界锚点和实际救援圈像素。调整窗口及断开联机另验证等比取景和回到单机关卡。桌面窗口使用合成的安全区，手机和平板真机的取景和触摸仍待确认。

macOS 双进程图形版中，手机和平板互换房主后各通过 69 项断言。16:9 与 20:9 同局图形版通过 42 项，另一房主方向的无窗口版通过 34 项。常规联机 40 项、救援 79 项和 Boss 124 项通过，移动探针 13 项、战斗画面与触控探针 43 项通过。并行首轮的救援到期与 Boss 拾取断言有失败，串行复跑通过，原日志一并保留。

### 18.3 触摸入口

| 交互 | 控件 | 说明 |
|---|---|---|
| 升级选卡 | `Button`（`_draft_card_buttons`） | 内容层 `MOUSE_FILTER_IGNORE`，`FOCUS_NONE` 不抢焦点 |
| 激光 / 散射 / 闪避 | `SkillBar` 三个 `Button` | 共用就绪、冷却和按下反馈 |
| 移动 | `mobile_controls.gd` 浮动摇杆 | 空白左手区在 `_unhandled_input` 起手，随后在 `_input` 跟踪同一指 |

Android 和 iOS 入场时先创建摇杆，再创建 HUD 并绑定本机玩家。`battle_safe_area.gd` 把系统报告的矩形变换到画布，Android 原生桥补充手势和圆角边距。标题、大厅和试飞按钮保留边距。界面和战斗各自使用自己的坐标系。

`skill_button.gd` 共用桌面按钮和触屏技能节点。触屏模式用同一个半径绘制轮廓和判定热区，HUD 将真实按下送到本机动作路由。触屏闪避与按下时的方向一起进入现有动作队列。

标题和大厅共用 `entry_card.gd` 的按钮标题、说明和焦点样式。大厅读取已有发现及连接信号，切换角色面板时通过原清理入口释放当前操作。[入口与大厅验收](entry_ui.md)

窗口为 960×600 时，1280×800 画布按 0.75 倍显示。手指从物理坐标 (120, 472.5) 拖到 (183, 472.5)，在界面坐标中位移 84，得到 0.75 的水平输入。摇杆环可在安全区边缘向内画。普通奖励打开后仍保留左指。它的拖动、抬起或取消先由摇杆处理，跨过卡片也继续归摇杆。卡片按钮和技能按钮认领各自区域的新触摸，奖励面板的空白可以起手。系统取消、切后台、场景树暂停和结算会释放输入。

摇杆绑定复用飞机的本机控制判断。标题进入普通单人或首卡试飞会主动清掉联机对端，单机飞机因此直接接收本机摇杆。在线时，只有本机控制的飞机接收信号。标题入口探针走实际场景切换与触摸事件，分别检查摇杆帽、飞机位移和机头朝向。
