# Codex Agent 指南（godot-game-one）

本文件用于约束 Codex/AI Agent 在本仓库的工作方式，目标是把项目目标、设计决策、实现边界、测试门槛和文档更新要求固定下来，避免后续工作偏离当前项目方向。

## 0. Skill 自动调用规则

- 默认由 Agent 自行判断是否需要调用 skill，不要求用户手动指定。
- 遇到库、框架、SDK、API、CLI、云服务文档问题时，优先使用 `context7-mcp`，再回答实现细节。
- 遇到 bug、崩溃、异常行为、回归、性能退化时，优先使用 `diagnose` 或 `systematic-debugging`。
- 遇到 Godot 相关任务时，优先使用最贴合的 Godot skill：
  - 代码、场景、脚本、架构：`godot-development` / `godot-gdscript-patterns` / `godot-best-practices`
  - UI：`godot-ui`
  - 导出、构建、平台设置：`godot-export-builds`
- 遇到创建或改造 skill 的任务时，使用 `skill-creator` 或 `write-a-skill`。
- 如果多个 skill 都适用，选最小、最具体、最贴合当前任务的那一个或那一组。
- 只有在任务边界不清、且继续推进会有明显风险时，才向用户追问 skill 选择。
- 每次实际调用了 skill，要在回复里简短说明使用了哪个 skill，以及原因。

## 1. 项目基线

- **引擎与语言**：Godot 4.6，GDScript。
- **游戏类型**：`Space Bullet Hell` —— 2D 俯视角 Roguelike 弹幕射击。
- **视觉方向**：像素风 / 街机高对比，2.5D 透视、侧倾与厚度只作用于绘制，俯视平面判定不变。美术与音频**全部程序化生成**。
- **联机**：华为手机和平板在兼容环境中运行安卓安装包，系统蓝牙发现、配对后直连。桌面保留 ENet 联调。不能依赖 Wi-Fi、移动数据或服务器中转。
- **主场景**：`scenes/ui/title_screen.tscn`（入口分流），战斗场景 `scenes/main.tscn`。
- **代码结构权威**：`docs/architecture.md`。该文档与代码冲突时以代码为准，并回头修文档。
- **固定项目目录**：`/Users/zhongxingxing/2026/code/godot-game-one`。后续开发、测试和提交直接在这个工作树的 `master` 分支上进行。
- **历史包袱**：`backup_3d/` 是已废弃的旧 3D 版本存档，**不是**设计依据，不要参考。

## 2. 开发优先级

1. 先保证联机链路稳定（发现 → 连接 → 权威同步 → 死亡/断线分离）。
2. 再保证弹幕射击手感与精英 / Boss 战斗节奏。
3. 最后做外部美术资产替换与性能优化。

## 3. 代码改动规则

- 只做与当前任务直接相关的最小改动，避免无关重构。
- 优先保留当前的项目结构，不在未确认的情况下大幅重排目录。
- 玩法、镜头、UI、美术、音频的设计决策必须同步写入文档，不允许只留在对话里。
- 任何会影响玩家体验的变更，优先更新：
  - `README.md`
  - `docs/architecture.md`（代码结构变更时）
  - `docs/Development_Plan.md`
  - `docs/Design_Decisions.md`
  - `docs/art_audio_pipeline.md`
  - `CHANGELOG.md`
  - 本文件 `agents.md`
- 核心脚本要保持可读，复杂逻辑要写清楚用途和设计意图。
- 如需调整范围，优先保持"一个完整短流程"而不是扩大为开放式大工程。

## 4. 内容边界

- 当前项目是 **2 人**联机合作 + 单机，不引入互联网服务器、云后端、matchmaking、账号系统。
- 不追求开放世界，不做大型系统堆叠。
- 核心是**弹幕射击手感**与**联机同步稳定性**，新增系统必须先证明不破坏这两者。
- 当前阶段已完成：
  - 玩家移动 / 自动射击 / 受击 / 死亡 / 护盾充能
  - 三种基础机、双钳与回声哨兵、小行星
  - 精英四阶段、Boss 三阶段 + 终局究极激光炮
  - 局内属性成长、星港委托、掉落物、母舰强化，跨局只解锁机翼和尾焰配色
  - HUD、标题画面、联机大厅
  - 双机直连与桌面局域网联调（房主权威）
  - 双进程 headless 联机回归探针
  - 关卡乐句节奏（起拍 / 涨潮 / 浪峰 / 退潮）+ 6 种阵型 + 章节主题
  - 波次编排门禁 `tests/wave_probe.gd`（32 项断言）

## 5. 文档与设计固定要求

- 每次新增或改变关键设计，必须同步更新设计文档，不能只在代码里隐含。
- 设计决策优先落在以下文件：
  - `docs/Design_Decisions.md`
  - `docs/art_audio_pipeline.md`
  - `README.md`
- 如果玩法、镜头、关卡结构、目标时长、艺术方向发生变化，必须先改文档，再改实现。
- 任何未来的"继续做"都应先读取这些文档，确认当前版本约束，再开始编码。

## 6. 测试与验证门槛

试飞菜单从 `project.godot` 读取版本号。导出前核对安卓、macOS 与菜单版本，复跑 `python3 tests/dev_probe.py` 和[入口检查](docs/entry_ui.md#复跑)。双线截击混版对照分同协议和旧协议两组，见[复跑命令](docs/dual_intercept.md#结算反馈复跑)。

改短试飞 07 的接应、回声齐射或断线恢复后，运行 `python3 tests/run_escort_probe.py "$(mktemp -d)"`。核对两端 6、3、0 发截断，已出膛弹的恢复、倒地停表和重试清零。另跑双线截击、普通敌机、救援与蓝牙专项。[掩护试飞复跑](docs/escort_trial.md)

改 07 的战果或重试时，加跑同一命令的 `--radio --tablet-first` 版本。超时复盘要分别检查双锁、左锁、右锁和进圈。用手势验证取消、双指重试和搭档先走后的系统返回。

固定试飞用[航线编号](docs/flight_trials.md#固定航线)核对开局条件。改编队或随机取值后跑两种画幅的同输入对照，再回普通局检查随机抽卡。

战场新增绘制子节点时显式命名。用开场试飞的宽屏终局检查增援机编号，保留原始 `births` 比较。匿名节点会占用后续敌机的自动编号。

改激光练习时按[母舰激光](docs/flight_trials.md#母舰激光)跑标准和宽屏对照。检查真光束与伤害、重试时清理、离开不记分。

改组合预告时，先跑 `godot --headless --fixed-fps 60 --path . res://tests/evolution_preview_probe.tscn` 与 `bash tests/run_probe.sh 19618 evolution`，检查同卡连升、触屏、两端持卡不同和换线恢复。补测原选卡、满级和两种宽屏触控。[复跑方法](docs/lan_upgrade_draft.md#选卡时预告组合)

改队友尾迹时，用 `tests/run_probe.sh 22513 wake-host` 和 `tests/run_probe.sh 22514 wake-client` 比较本机与远端，再带截图目录核对密集交火、合体、解体、救援。不要把亮度写入战斗协议。[队友尾迹](docs/art_audio_pipeline.md#队友尾迹)

改开场复盘时，先跑 `python3 tests/run_opening_trial_probe.py "$(mktemp -d)"`。首组按发射者实例计弹，至少核对纵列、聚团、侧翼和绕行两种画幅下的战果。保留仅报总数的对照版与原重试位置。[复跑](docs/opening_trial.md#复跑)

改动出击加载、密集弹幕或机身绘制时，按[战斗性能复跑](docs/performance.md)交替运行改前和改后版本。先核对出弹、命中、敌机耐久和返航清理，再看帧耗时。单独注明有无图形窗口和真机。

改环卫机圆盘或旋臂时，按[同场复测](docs/performance.md#环卫机同场复测)保留四个攻击阶段的原图，核对旋转复位、蓄力预警与同弹量帧耗时。

改精英金环时，用 `tests/elite_shield_probe.tscn` 检查转向、受击、换色和破盾。按[精英护盾同场复测](docs/performance.md#精英护盾同场复测)对比同一段射击，再跑双端破盾和精英节奏回放。

改普通炮口、弹尾、委托印章或玩家护盾时，跑 `tests/formation_visual_probe.tscn` 并按[同场复测](docs/performance.md#普通编队齐射)核对画面。固定姿态不发射实弹，改炮口和弹体还应复跑[普通敌机出招](docs/ordinary_enemy_attacks.md#复跑)。

日常性能自查用 `python3 scripts/dev.py check --focus performance`。它会串行收尾后再测一轮战斗。比较版本时仍需独立跑窗口、无窗口和导出副本。

改 `FlightLaunch` 后加跑[预载释放检查](docs/performance.md#只加载再释放)，核对不进战斗时战场、大厅、哨所和两张哨所贴图都能释放。再用冷启动导出副本和双端大厅验收。

调整敌机或子弹碰撞时也跑开场试飞。纵列的前机和后机必须由同一发主炮弹击中，核对弹序号和命中帧。两枚穿透弹同帧碰到后机时，只看伤害和击毁时刻可能漏掉判定顺序变化。

调整标题预读、战场首帧资源或自动加载顺序后，在可导出 macOS 包的机器上用 `tests/run_export_entry_probe.py` 复查三个真实入口。另跑 `first-wave` 和 `detour`，核对首弹、陨石、提前去哨所和连按。首次看到标题、点击后等待、启动到能开火分开记，避免把卡顿挪到首屏。

改首次加载后，用 `first-wave` 保留首颗陨石和实际推杆。另跑 `detour` 和大厅 `--cold-title`，核对抢进哨所、两端名单和客机首发。母舰实时时长按每个物理帧的缩放时间核对，保留受击定格。

改哨所、涂装档案或通关掉落时，按[星环哨所](docs/outpost.md)检查旧档迁移、委托与母舰重复结算、调岗和生产。测试与预览不得写入真实玩家档案。哨所只能改变经营内容和外观，下一局的战斗属性保持相同。

星港委托、小行星、升级或涂装改动先跑 `python3 scripts/dev.py check --focus rewards`。连升应保留当前选项，满级后按剩余次数折算。再跑 `bash tests/run_probe.sh 26724 bluetooth` 检查两端判奖、重连和主动退出。正式通关解锁仅限普通局和完整裂隙航道。图形回放与试飞不得读写玩家的涂装档案。

改精英排期、耐久或反击后，按[精英回放](docs/elite-shield-table.md)跑五组实弹，另跑难度、波次和联机回归。

修改炮口预警或交战强度后，按[交战强度与回放](docs/elite-shield-table.md)检查密集阵型、母舰亮芯、炸弹与后期成长。

修改普通敌弹加速时运行 `tests/combat_balance_probe.tscn` 和[普通敌机出招专项](docs/ordinary_enemy_attacks.md#复跑)，确认两端轨迹和对象池重用。

改配乐或音效后按[日蚀航线的声音](docs/art_audio_pipeline.md#日蚀航线的声音)复验离线生成、整段循环、进房续播与同场混音。保留危险提示的独立声部。

改母舰激光声时按[红焰激光](docs/art_audio_pipeline.md#红焰激光)核对实录，并跑 `boss`、`boss-kill` 和 `boss-coop`，检查两端点火、断线恢复和熄火。

改启动图或应用图标时，用 `scripts/generate_assets/make_identity.py` 离线生成，核对 Android 导出包中的传统、分层和单色图标。冷启动与返回菜单分别验收，见[入口复跑](docs/entry_ui.md#复跑)。

- 至少执行受影响模块的可用性检查。
- Godot 相关改动优先做编辑器或命令行载入验证。
- 若未能验证，必须在结果说明中明确标注原因与风险。
- 任何引擎版本、资源格式或场景结构变化，必须重新检查项目是否可加载。

**联机改动必须跑回归门禁**（不允许只做静态检查）：

```bash
# 推荐：一条命令，自动起双进程 + 收口退出码 + 扫描引擎报错，全绿才 exit 0
tests/run_probe.sh 7788
```

手工跑（需要实时看日志时）：

```bash
godot --headless --path . res://tests/lan_probe.tscn -- host 7788   &
godot --headless --path . res://tests/lan_probe.tscn -- client 7788
```

判定标准：**`[PROBE] ... VERDICT SUMMARY pass=N failed=0` 且两个进程退出码都是 0**，
`run_probe.sh` 还会额外把 `SCRIPT ERROR` 和运行期 `ERROR:` 计入失败。
常规门禁共 40 项断言（房主 24 项、加入端 16 项），含两端的雨燕槽位和核心拾取去重。改联机战场还须运行 `tests/run_probe.sh 7790 wide-host` 与 `tests/run_probe.sh 7791 wide-client`，检查双方贴边移动、弹道和入场坐标。末尾追加已有截图目录可用两个图形进程捕获同一场景。

改双星合体时运行 `bash tests/run_probe.sh 22511 fusion`，核对邀请、分工、开火、解体与重连。[配合与复跑](docs/boss_coop.md#双星合体)

改联机三选一时加跑 `PROBE_KEEP_LOGS=1 bash tests/run_probe.sh 19616 draft`，核对同批确认、超时、连升补发和断线清理。用 `tests/late_draft_probe.tscn` 复跑仅剩一两种成长卡、全部满级与触摸选卡。[复现口径](docs/lan_upgrade_draft.md)

改倒地或救援时加跑 `PROBE_KEEP_LOGS=1 bash tests/run_probe.sh 19711 rescue`。专项覆盖双向救援、共用次数、到期帧和跨局快照。[复现口径](docs/lan_rescue.md)

**改任何难度数值后必须跑难度曲线门禁**（防止难度墙悄悄长回来）：

```bash
godot --headless --path . res://tests/curve_probe.tscn
```

断言 1~60 级敌速恒不超过玩家极速的 80%、速度随等级单调不减、
精英乘区不超过封顶值、曲线确实在增长，连同刷怪密度、卡池、抽卡随机性、
组合进化等防回归守卫，**当前共 14 项断言**，失败时非零退出。

**改任何关卡节奏/阵型/章节主题后必须跑波次编排门禁**：

```bash
godot --headless --path . res://tests/wave_probe.tscn
```

断言章节平均投放速率 ≡ 改造前速率（不许偷偷加难度）、峰谷比 ≥3.0、
平均速率随等级单调不减、阵型闸门撑得住设计速率、所有出生点在屏外、
同屏上限不被突破、阵型不背靠背重复、章节主题倍率安全、
退潮是涓流而不是空屏。另查双人剪翼的预算、次数、重置，以及哨兵与 V 字队形。**当前共 32 项断言**，失败时非零退出。

两类门禁守的是不同东西，不能互相替代：
`curve_probe` 守**数值曲线不越界**，`wave_probe` 守**节奏形状不塌陷**。
有人为了让浪峰更刺激而调大形状倍率时 `curve_probe` 会全绿，
但整局难度已经悄悄涨了。

改战斗菜单或历史战绩后，运行 `godot --headless --path . --fixed-fps 60 res://tests/flight_menu_probe.tscn`，确认中途返回不记分、结算不重记、重启后保留前十。另测双端主动离场和系统返回，见[战斗菜单与历史战绩](docs/entry_ui.md#战斗菜单与历史战绩)。

修改本机诊断时加跑 `godot --headless --path . --fixed-fps 60 res://tests/flight_diagnostics_probe.tscn`。用[独立长测](docs/performance.md#连续飞行)检查跨局重试和设备读数。移动端的队列与进程内存要从安装包取证。双指选卡 `draft_touch_probe.tscn` 会检查真实倒计时，运行时不要传 `--fixed-fps`。

长测后用 `python3 tests/check_flight_soak.py phone.log tablet.log` 核对两端的起飞、计时和已结算分数。单人只传一份日志。没有共同结算时要注明，不能把两端最后一次采样当作同一帧。

**改任何移动端交互（HUD 按钮 / 触摸 / 视口自适应）后必须跑移动端门禁**：

```bash
godot --headless --path . res://tests/mobile_check.tscn
```

断言升级卡是可点控件（触摸端曾经完全选不了）、闪避有按钮入口、
三个技能槽都真的加载到图标贴图（而不是静默退回字形占位）、
相机随物理帧更新，相机与出怪中心跟随视口。桌面另检查摇杆不在场，并用模拟触摸验证移动和松手。**桌面运行共 14 项断言**，失败时非零退出。
这条独立于联机门禁：触摸交互的问题在桌面 headless 下默认测不出来。

改摇杆推力、方向键或定向闪避时运行 `godot --headless --fixed-fps 60 --path . res://tests/steering_probe.tscn`，检查微移、正交与反向急转、越界回拉和闪避后松手。改哨兵出招时按[普通敌机出招](docs/ordinary_enemy_attacks.md)复跑，包含断线清理、丢弃旧序号、加延迟、客机计分和预告超时。

`python3 scripts/dev.py live` 打开循环演示，F6 用鼠标模拟一根手指。调试导出和常用回归见[边改边试](README.md#边改边试)。快速检查不覆盖完整图形和联机门禁。

修改预览监听或输入交接时，运行 `python3 tests/dev_probe.py` 和图形模式的 `godot --path . --windowed --resolution 960x540 --fixed-fps 60 res://tests/live_flight_probe.tscn`。图形窗口会额外检查 Esc 释放鼠标、点击技能并重新接管。

涉及 `hud.gd` / 场景结构的改动，还必须额外跑主场景运行验证
（`--quit` 不覆盖 `_ready` / `_process` 链路）：

```bash
godot --headless --path . --scene res://scenes/main.tscn --quit-after 20
```

改战斗背景、雨燕或拾取与命中特效时运行 `godot --headless --fixed-fps 60 --path . res://tests/combat_visual_probe.tscn`。用图形模式并追加 `-- capture /已有目录/前缀` 可保存四帧，在同一构图中检查敌弹遮挡。

改日蚀航线贴图时同步修改[离线生成脚本](docs/art_audio_pipeline.md#日蚀航线)。改标题编队时按[入口复跑](docs/entry_ui.md#复跑)检查宽屏、堆叠布局、双人预览和真实进房。

修改舰队、攻击或尾迹表现时运行 `godot --headless --fixed-fps 60 --path . res://tests/fleet_art_probe.tscn`。图形模式再检查闪电、护盾、冲刺和击毁的[同场回放](docs/art_audio_pipeline.md#舰队火力与碎光)。

普通命中或普通敌机击毁改图时，`tests/pixelfx_probe.tscn` 可以回放 8 次接触和 4 次击毁。用图形模式核对火花首帧、危险弹像素与同节点重启。[录制和比对命令](docs/art_audio_pipeline.md#普通命中与普通敌机击毁的-pixelfx-对照)

改战斗音画反馈时，运行 `godot --headless --fixed-fps 60 --path . res://tests/combat_feedback_probe.tscn` 和 `bash tests/run_probe.sh 7855 feedback`。前者复播固定事件，后者用两个进程检查两次破盾、命中与击毁。图形录制和电平对照见 `docs/art_audio_pipeline.md`。

改战斗 HUD、太空背景或主题音乐时，用固定构图回放核对激光与选卡同屏，并跑背景开关的同种子轨迹。改字号或面板时，另测矮屏双指选卡和两端长分数，见[触屏布局复跑](docs/art_audio_pipeline.md#积分区的圆角留白)。改滚动背景时，另看[连续飞行与循环接缝](docs/art_audio_pipeline.md#连续飞行与循环接缝)。音乐切换还需在 Boss 专项中检查两端巡航、进场、击败、重试和离场。[验收与复跑命令](docs/art_audio_pipeline.md#战斗界面远行与裂隙)

改 Boss 护盾、掉落或奖励同步时，运行 `tests/run_probe.sh 7788 boss`。单人实弹用 `godot --headless --path . res://tests/boss_lifecycle_probe.tscn -- solo`，省略模式会按房主等待第二人。将 `solo` 换成 `bomb`、`game-over` 或 `scene-exit` 可分别检查炸弹、同帧结算与换场。改母舰画面或顶部生命条时，再运行 `tests/battle_presentation_probe.tscn`。[画面和联机复跑方法](docs/art_audio_pipeline.md#裂隙母舰可读性)

改航道母舰的侧翼弱点时，运行 `tests/run_probe.sh 22503 rift-flank-host` 和 `tests/run_probe.sh 22502 rift-flank-client`，核对实弹扣盾、破盾收窗和窗口内外重连。用 `boss-coop` 检查普通局脉冲；改联机协议时验证混版拒绝开局。[航道复跑](docs/rift_route.md#侧翼反击窗)

改首卡或试飞敌阵时，运行 `python3 tests/run_first_card_probe.py /tmp/first-card-results`。同画幅同路线的 A/B 须逐架、逐弹、逐帧走位一致。普通导演和试飞均须覆盖按键、超时，并跑到首只 Boss 实际受伤。入口和提示改动还要覆盖 16:9、20:9 的双指选卡、同版重试与返回换版。[验证口径](docs/first_card_trial.md)

## 7. 工作约束

- 默认优先使用 `rg` 搜索代码和文档。
- 除非 `rg` 不可用，否则不要用 `grep` / `find` 作为首选检索方式。
- 修改文件时默认使用 `apply_patch`，不要用 `cat` / `echo` 之类的方式直接写文件。
- 修改前先读相关文件，再动手改，避免盲改。
- 修改前先阅读相关文件，不要直接大改。
- 新增内容时，优先补文档，再补实现。
- 保持仓库内文档入口清晰，README 必须能引导到核心设计文档。
- 如果后续扩展到模型、动画、音效，必须遵守已有美术方向，不要引入风格冲突。

## 8. 提交规范

- 提交信息使用中文，建议格式：
  - `feat: ...`
  - `fix: ...`
  - `docs: ...`
- 一个提交只表达一个清晰目标，尽量实现 + 文档 + 验证同批闭环。
- 禁止提交无关的大规模格式化噪声。

## 9. 常用命令

```bash
godot --headless --path . --quit
```

## 10. 注释与设计意图要求

- 核心脚本、导出字段、关卡控制函数要写清楚用途和设计意图。
- 复杂分支要补充"为什么"而不是只写"做了什么"。
- 设计文档优先覆盖：
  1. 游戏定位与范围
  2. 关卡与玩法闭环
  3. 美术、动画、音频管线
  4. 验证与发布路径

## 11. AI Agent 接力开发方向（2026-09-27 校准）

### 11.1 当前阶段定位

项目已从「3D 微剧情动作游戏」转型为 **2D 俯视角 Roguelike 弹幕射击**，
单机与 2 人合作共用战斗规则。安卓手机通过蓝牙直连，桌面用局域网。优先打磨与防回归。

### 11.2 工作顺序

1. 联机稳定性：双机帧率、掉线自愈、同步包体积
2. 弹幕手感与精英 / Boss 战斗节奏
3. 关卡节奏与敌人构成扩充
4. 外部美术资产替换（最后做，且必须保留程序化回退）

### 11.3 文档同步规则

- 每次功能改动的实现与文档更新必须同批完成。
- `CHANGELOG.md` 记录每次改动摘要。
- `docs/architecture.md` 是代码结构权威，新增/重命名文件必须同步。
- `docs/Development_Plan.md` 反映当前阶段进展。
- 所有新功能必须先过设计文档，再过代码。

### 11.4 验证流程

- 每完成一项任务，用 `godot --headless --path . --quit` 验证项目可加载。
- **联机相关改动必须跑 `tests/lan_probe.gd` 双进程回归探针**（见 §6）。
- 出现加载错误立即修复，不累积。
- 无法验证时在结果中明确标注原因。

## 12. 项目现状（2026-09-28 校准）

- **单机闭环 ✅**：标题 → 战斗 → 精英 / Boss 波次 → 结算
- **联机闭环 ✅**：手机走已配对的经典蓝牙，桌面使用 ENet。两端均由房主裁决。
- **程序化管线 ✅**：贴图、音效、BGM 全部程序化，零外部资源依赖
- **联机回归门禁 ✅**：`tests/run_probe.sh` + `tests/lan_probe.gd`，**40 项断言**（房主 24 项、加入端 16 项），一条命令收口退出码
- **关卡节奏 ✅**：`scripts/battle/wave_director.gd` 接管全部杂兵投放。4 拍乐句（各 16 秒）
  + 6 种阵型 + 每 5 级一个章节主题。**章节平均速率 ≡ 改造前速率**（误差 0.000%），
  峰谷比 4.25×。设计全文见 `docs/level_design_proposal.md`
- **双门禁 ✅**：`tests/curve_probe.gd`（14 项，守数值曲线不越界）
  + `tests/wave_probe.gd`（32 项，守节奏形状不塌陷）。两者互不替代

**下一步可选扩展**（按性价比排序，详见 `docs/level_design_proposal.md` §3）：
1. **阵型 × 构筑耦合**：按卡池权重偏置阵型（~60 行，最高性价比）
2. **封顶精英 / Boss 难度乘区**：难度曲线上仅剩的两个无上限指数项，
   且精英移速绕过了 208 速度红线（~20 行）
3. 双机联机性能压测（加入端 ≥ 60 FPS 的量化结论）
4. 鸿蒙真机双端联调与稳定性压测
5. 精英 / Boss 预告倒计时条
6. 小行星纳入编排 + 同屏上限
7. 关卡内契约 / 场地事件 / Boss 弹幕主题随机组合 / 局间 Meta
8. 清理 `backup_3d/` 历史存档
9. 子弹/命中特效的真对象池（需先补齐归还时的节点状态重置）

**禁止事项**：
- ✅ ~~不引入联网、多人、后端服务~~ → **已解除**：2026-05-09 引入 2 人 Wi-Fi LAN 合作模式（无互联网、无云后端）
- ❌ 不引入云服务器、matchmaking、后端账号系统
- ❌ 不引入互联网联机
- ❌ 不改为开放世界
- ❌ 不大幅重排目录结构
- ❌ 不提交无关格式化噪声

## 13. 多人模式工作约束（2026-05-09）

- Android 包从大厅到战斗走蓝牙，不依赖 Wi-Fi 或外部服务器。桌面 ENet 回归继续保留。两者共用战斗协议，改动后按[蓝牙复跑](docs/bluetooth_direct.md)检查连接、开战、断线与回退。
- 多人模式新增文件：
  - `scripts/network/network_manager.gd`（Autoload）
  - `scenes/ui/lobby.tscn` + `scripts/ui/lobby.gd`
- 多人模式改动文件：
  - `scripts/player/player.gd`（authority 守卫；权威必须 `set_multiplayer_authority(peer_id, true)` 递归设置）
  - `scripts/battle/main.gd`（多玩家生成 + 玩家位置显式同步，**不使用 MultiplayerSynchronizer**）
  - `project.godot`（注册 NetworkManager autoload）
- 敌人逻辑服务器权威，不在客户端重复执行；客户端只做渲染和输入。
- 任何 `@rpc("any_peer")` 函数体内必须有 `if not multiplayer.is_server(): return` 守卫。
- **玩家位置同步走 `main.gd` 的手工管线**（`_batch_sync_players` / `_rpc_sync_player_states` /
  `_rpc_report_player_state`），不要在 `player.tscn` 挂 `MultiplayerSynchronizer`：
  引擎场景复制会因客户端晚挂载 `main.tscn` 而持续丢包，原因见
  `docs/architecture.md` §11.7。
