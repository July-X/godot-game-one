# 美术与音频管线

诊断入口放在暂停菜单右上角，战斗画面不增加按钮。读数分两列。查看时保留底部「继续记录」和「停止记录」，避免把停止采样误当成结束本局。回放要覆盖长时间、大数字和窄屏。

首次出击仍显示原来的启动图，点按即可操作。巡航、裂隙和星云长卷由战斗场景提供，允许与战机并行读图。首帧陨石与爆炸图像随战场载入，母舰、普通敌机和光束在首次用到前准备。激光单练和联网恢复如果立即需要光束，就在当前帧取回，保留蓄力声、预警和伤害的相对时序。

母舰光束在推进时延长矩形，抵达终点后只更新着色器里的流动和退火时间。熄火仍在收到结束事件时关闭亮芯。固定构图要核对推进、满长、退火、恢复和余焰。

试飞菜单在原有标题旁标出游戏版本，沿用菜单字体和颜色。航线编号放在按钮右侧。横屏、平板和窄屏都要检查标题边距。编号不拦截触控。

## 救生舱掩护

超时说明放在原来的接应行，截击行不动。加入端在重试按钮的位置显示一行提示，不给这段文字加可点外框。两端都要留出返回按钮和技能区。更换说明时不移动房主的重试按钮，不增加弹幕提示音。

在 960×720 的绕行回放中，接应者的文字可能正好叠在战机上。07 结算的两行文字加深蓝底色，左侧放一条青线。保留原来的像素字号、控制区与自动开火。对照时看加入端的「接到乘员」及房主的重试按钮。

07 隐去双人分数和普通哨兵的翻倍标记。击毁时只提示真正拦下的弹数，右上方保留航线编号。「队友救援」标识剩余共用次数，绿圈才是救生舱接应点。

救生舱沿用星港的锁扣、连线和接应圈。顶部显示锁扣、接应进度和剩余秒数。左翼先标记来向，随后用回声哨兵原有的两组炮口光和两次出膛声。接人沿用乘员登机音。队友倒地时收起委托提示，把视线让给原来的求救圈。后翼正在蓄力时，炮口亮度随之暂停。结算上行写接应者和用时，下行写截击结果。重连恢复已经发生的动作时不重播音效。

试飞编号随选项显示，进场后与本轮分数共用右上角第一行。编号不盖住警告、选卡或摇杆，避开战场中央。短试飞用默认机翼和尾焰。

母舰单练使用普通局的蓄力音、炮口预警、红焰和亮芯。倒计时显示在原有的波次位置，重试和返回沿用开场试飞按钮，光束判定期间不在飞行区加字。

三选一保留原按钮的点击范围。能立刻进化时，在卡名下用暖金色列出组合名和效果。窄屏压短用词，优先保证两项同时触发也能逐行读完。触控仍由整张卡接收。

## 队友尾迹

本机尾迹保持原亮度。队友尾迹透明度乘 0.5，包括闪避时身后的残影。机身、喷口、敌弹、预警、求救圈分别绘制。合体时双方都看原亮度，解体后重新区分。要在桌面看原版，可给游戏加启动参数 `-- --full-partner-wake`，只影响本机。

```bash
out=$(mktemp -d)
bash tests/run_probe.sh 22513 wake-host "$out"
bash tests/run_probe.sh 22514 wake-client "$out"
```

两种画幅轮流当房主。每端在同一构图下分别保存原亮度和半透明画面，核对密集交火、合体、解体与一方倒地。去掉目录可无窗口检查。两张图的亮度差只限于另一架战机的尾迹。透明度减半不保证屏幕实测亮度减半，背景颜色和重叠层数都会影响混色。

实跑窗口为 1600×720 和 960×720。双端走实际合体、解体和倒地，在暂停的战场摆出 63 发弹、预警和连续喷口位置，拍下 16 对图。四组合体和两组视野内队友倒地的画面整图一致，其余十组只在队友尾迹内有差异。此项能查出误改机身或救援圈的情况，无法判断玩家多久才能找到自己的飞机。

90 秒开场试飞的首组战果独立放在截断总数上方。沿用浅青像素字和暗色描边，不挤动原来的重试与返回键。原版对照关闭这一行。

普通敌机的阴影、舷板、高光和尾焰按原来的前后顺序绘制。优化绘制调用时保留转向后朝屏幕右下的厚度、三环自转与炮口亮芯，单独核对预警线的世界坐标和首帧。用[相同的弹幕场景](performance.md)比较绘制次数和超过一帧预算的次数。

战斗菜单靠近左侧机师栏，避开技能区和居中的母舰预警。金色按钮用于继续，离开前可看到本局是否计分。历史战绩用像素奖杯标识，表内数字按列对齐，结算时高亮本局。退回主界面沿用标题配乐。[战斗菜单与历史战绩](entry_ui.md#战斗菜单与历史战绩)

后期选卡的「火力支援」用双箭头，「战功兑换」用星章，均由 `scripts/ui/card_icon.gd` 绘制。两者沿用普通卡片尺寸，单独标明时长或分值。主炮加速沿用现有的战斗鼓点变化。

## 星环哨所

哨所场景持有背景和图集，创建舱体与机组按钮时传入同一张图集。不要在绘图脚本常量里常驻图集，否则单人出击后仍会占用贴图内存。换场和验收见[大厅和哨所](performance.md#大厅和哨所)。

空间站用斜俯视像素结构分出背面的桁架、中间的舱体和近处的泊位。舱段按等级增加外伸平台和设备，工作灯跟随值班状态。船队规模改变港口的货艇和灯环。头像、资源图标与空间站同用程序化像素画。站内延续标题曲，调岗、加工、扩建按操作播放短音效。战斗中只在原来的委托提示和结算区显示入库信息。[验收方法](outpost.md)

在装有 NumPy 和 Pillow 的 Python 环境下，执行 `python3 scripts/generate_assets/make_outpost.py` 生成 `assets/background/outpost.png` 和 `assets/sprites/ui/outpost.png`。再用 `godot --headless --path . --import` 导入。舱体、人物和物资共用一张图集，裁切坐标见 `scripts/visuals/outpost_art.gd` 和 `scripts/ui/outpost_button.gd`。

## 星港委托

小行星的纹理按直径缓存，受损后按三个阶段叠加断续的青色像素矿脉。击碎时两端各播一次爆炸，离场与母舰清场时保持安静。用 `tests/asteroid_probe.tscn` 检查不同尺寸、同帧命中和撞击。联机复跑见[双机蓝牙](bluetooth_direct.md)。

补给舱用阶梯形切角和侧舷厚度表现体积。蓝舱刻十字，橙舱刻闪电。命中时亮边，破裂时碎片向四周散开。接力环只点亮当前目标，救生舱在两边锁扣都脱落后亮起接应圈。所有标记在危险弹下面绘制，倒计时不占摇杆或技能热区。母舰入场前让出顶部状态条。

蓝舱是柔和的两声回充，橙舱用上滑的电机声。穿过三个环，提示音逐步升高。锁扣断裂响两声金属碰撞，接回乘员再响短促的无线电应答。五种音色共用原来的效果声部，重连仅恢复任务状态，不重播已领过的奖励。

## 星环哨站

星云与行星保留原画，哨站在战场下方用带透视的像素几何绘制。近处的支架掠过两侧，中央留给弹道。舰体侧面用暗蓝，炮口按弹速沿用原色。双钳的左右炮位同时张开，回声的两列发射器按出膛顺序点亮。金色 ×2 在可截击时亮起，压在危险弹下方，贴近上边缘时改到机身下方。

普通机出膛按弹型区分音色。双钳左右短响，回声分两次应答，成功截击再给一次清亮的确认声。音色由原有的 `effects.py` 离线合成。密集齐射按音色限频，在共享声部播放，受击、破盾和母舰警报继续使用独立声部。

桌面左下角保留一行方向键与鼠标提示。释放光标后可以点技能，再按 Esc 才恢复跟随。用图形模式运行 `tests/live_flight_probe.tscn` 检查点击后光标仍可用，模拟触屏时提示隐藏。

复验音效需在有 NumPy 的 Python 环境中生成。导入后的检查按真实时间运行。最后一条命令录制一轮模拟双指操控，开场包含一次截击机会，正式普通局由波次导演排期。

```bash
out=$(mktemp -d)
python3 scripts/generate_assets/music/compose.py "$out" --only fx
diff -qr -x '*.import' assets/audio/fx "$out/fx"
godot --headless --path . res://tests/battle_music_probe.tscn
godot --path . --windowed --resolution 1280x720 --fixed-fps 60 --quit-after 1290 \
  --write-movie "$out/flight.avi" res://tests/live_flight.tscn -- sound
```

Godot 4.6.2 本机复跑通过 29 项音频检查。用 `tests/flight_replay.tscn` 录制八机蓄力和母舰红焰两段同场回放，原始立体声真峰值分别为 −7.2 和 −2.4 分贝（相对数字满刻度）。普通段记录到敌我双方共 119 次子弹入场，红焰段在进入核心约 183 毫秒时闪避脱离。

## 闪避掠过声

声音全长 0.32 秒，前 0.16 秒随飞机冲刺，后半段只留轻风和五度和声。用 `godot --headless --path . res://tests/battle_music_probe.tscn` 检查导入后的声道、长度、循环和实际播放音高。此项按真实时间运行，固定帧率会让游戏计时器快于音频播放。

`effects.py` 将推进和掠过机身的风放在中央，左右翼各用独立的气流，手机混成单声道也能听到起步。用 `python3 scripts/generate_assets/music/compose.py "$out" --only fx` 合成，再将 `$out/fx/dash.wav` 与游戏资源比对。运行 `tests/flight_replay.tscn` 检查第 73 帧附近的闪避，再追加 `-- beam` 检查红焰中脱离时的声音。

金色精英的环弹留出左右缺口，残血时的三发预判射击沿用敌方齐射音色。每次开火只播一次，保留破盾音效的专用声部。用[精英实弹回放](elite-shield-table.md)检查破盾、环射与反击。

## 红焰激光

在 `effects.py` 合成蓄能、喷发与燃烧、熄火三段音色。喷发只播放一次，循环区从喷发之后开始。低频冲击居中，火焰的中频气流保留单声道轮廓。开火瞬间短暂压低音乐，持续照射时恢复正常混音。用 `tests/battle_presentation_probe.tscn` 录制整束，用 `tests/flight_replay.tscn -- beam` 检查主炮和闪避同时响起时的听感。联机通过 `bash tests/run_probe.sh 19118 boss` 检查双端的中断、恢复与停声。

## 编队齐射和玩家护盾

炮口按原有顺序画外晕、内晕、亮心、白芯和火星，分批射击时后排只留微光。所有炮口共用一份单位圆，位置、半径与颜色跟当前帧走。弹尾仍有两层，长度按当前速度计算。委托栏的菱形仍有实心、空心两种，显示货单时一起上移。只换绘制命令，音效和预警时钟不变。

玩家起盾时，两段弧翼从半径 43 收到 39，收拢后保留弧线和端点，只移动左右两束反光。复跑时要看蓝盾与紫盾、低耐久、急转、隐藏再显示和破盾。详见[固定画面对照](performance.md#普通编队齐射)。

## 精英护盾

外环的半径为 80，内侧六片金甲的半径为 75。每片末端仍有一小段高光和一道斜线。金甲与高光一起转，每秒 0.28 弧度。护盾整体在机身和弹幕下方，外环不跟随金甲额外转动。

保留原来的金橙色呼吸、受击闪白和透明度。亮边单独着色，避免把底色再乘一次。复跑时检查转向、隐去、重新显示和半径变化，破盾后不应看见旧光晕。[精英护盾同场复测](performance.md#精英护盾同场复测)

## 环卫机的圆盘与旋臂

圆盘的三圈底色画在机身后面，亮芯和高光留在前面。巡航的旋臂半径为 11，蓄力时扩到 17 并停转。每根臂先按机身与旋臂的合成角度计算装甲厚度，再绕各自的支点变换。共用模板保存原始形状、颜色和三角形顺序，不能把上次转向的偏移写回去。

固定构图先看四个攻击阶段，再让环卫机转动并回到原角度，核对圆盘、亮芯和投影。[绘制耗时与复跑](performance.md#环卫机同场复测)

## 普通敌弹

蓄力时火星向真实炮口收拢。红橙单针、金色扇射、玫红环射沿用弹体颜色，分批出招的后半组稍晚才亮。尾焰只向弹芯后方延伸，速度越快越长。猎手扇射也使用炮口聚光，持续伤害光束保留全长。

机体和背景由项目脚本离线绘制，战斗中的光束和轨迹按实际位置生成。运行游戏不需要联网取图。

## 双星合体

僚机沿短弧汇入长机，冰蓝机翼与紫晶炮架从两侧合拢，中央保留驾驶员原机身。炮架的金色节点随充能点亮，闪避补能时蓝光向内收束。星轨炮向母舰打出蓝紫双轨，满能时白芯加宽，命中端在盾沿或装甲上绽开一圈短芒。光轨绘在敌弹下层，发炮声随蓄力加深，合体时两侧声部向中央汇合，充满时给炮手一声短提示。右下角显示各自的职责，接受邀请后，开火键占据原技能区。

## 舰队、火力与碎光

放大图用来看铆钉和装甲切面，实战原倍率用来辨认机头、炮口、危险弹和护盾开口。按下面的顺序看一轮战斗。

1. **识别机体**。雨燕每五级换一次翼形。首档双机共用轮廓，分别亮冰蓝和紫色尾焰。闪避残影取自最近 13 次物理更新中的真实位置和朝向，倒地或跳变时清空轨迹。精英露出机芯时，六片盾甲退场。母舰引擎跟随战斗阶段亮起。
2. **读出招式**。主炮每次齐射从对应炮口闪光。W 的十六瓣光迹随散射弹张开，Q 的三道激光带有明亮尖端，电弧连接实际命中点。追踪弹拖出薄荷色曲线。激光反弹时清空长尾，降低亮度。母舰激光的金色光丝与火星都受现有危险边界约束。
3. **核对遮挡**。普通命中保留接触点，短促火花后才有金属碎片。大型爆炸按 6 列、4 行共 24 帧播放。检查精英破盾、击毁和核心拾取时，经过亮部的敌弹仍有清晰实心。特效节点复用前要清空上一次的轨迹和计时。

在仓库根目录复跑。第一条 Godot 命令检查 21 项状态，第二条在此基础上保存 6 帧和一段录像。测试把玩家置于第 21 级，固定敌机位置，调用实际齐射、散射、激光、闪避和精英受伤流程。录像适合对齐特效，实际通关节奏另用普通局验证。

```bash
out=$(mktemp -d)
godot --headless --path . --fixed-fps 60 res://tests/fleet_art_probe.tscn
godot --windowed --path . --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy \
  --write-movie "$out/combat.avi" res://tests/fleet_art_probe.tscn -- capture "$out"
godot --windowed --path . --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy \
  res://tests/impact_scope_probe.tscn -- verify "$out"
```

最后一条命令逐像素比较 14 个接触点样本。带盾母舰在改图前已有独立的 16×6 青色划痕，旧测试误拿 11×11 通用火花作参照。现在主炮、激光和溅射都与改图前的 [母舰盾面样本](../deliverables/pixelfx/reference/boss-shield-4062ec0.png) 比对，并检查采样后护盾仍在。含保存检查共 44 项。

## 日蚀航线

首页插画由日蚀、行星夜面和独立的雨燕近景组成。标志逐字绘制在透明底上。战场的星云、日冕、星环和城市灯群均由 `make_backdrops.py` 离线绘制。最远处的星云首尾相接，天体独立下移，近处星点与短尾星尘分别平铺。前景敌弹使用中性灰阶贴图，避免红色底图把速度色重复染红。

桌面和启动页共用正视雨燕。项目图标保留圆角，Android 的传统图标单独缩放，自适应图标分为深空背景、透明机体和主题单色剪影。启动图边缘退到深蓝黑，与引擎底色相同，宽屏两侧和窄屏上下都能接上。

重新出图需要 Python 3、NumPy 和 Pillow。下面的生成流程全程离线，运行游戏只需导入成品贴图。以下命令在仓库根目录执行，会覆盖对应的贴图。

```bash
python3 scripts/generate_assets/make_backdrops.py
python3 scripts/generate_assets/make_launch_art.py
python3 scripts/generate_assets/make_identity.py
python3 scripts/generate_assets/make_swift.py
python3 scripts/generate_assets/make_rift_mothership.py
python3 scripts/generate_assets/make_rounds.py
python3 scripts/generate_assets/make_rupture.py
python3 scripts/generate_assets/make_supplies.py
python3 scripts/generate_assets/make_skill_icon.py eclipse
godot --headless --path . --import
godot --headless --fixed-fps 60 --path . res://tests/combat_visual_probe.tscn
```

首页保留 800×640 的上下余幅。雨燕和两道尾光各自绘制，僚机只在首页有足够宽度时入画。战场按 800 像素宽取景，`drift.png` 提供远景星云，`cruise.png` 与 `rift.png` 是两条带透明通道的天体长卷。换景持续 0.92 秒，重复收到同一状态时继续当前进度。三枚技能图标在 32×32 网格上作画，再按最近邻放大四倍。

先按[入口走查](entry_ui.md#复跑)检查焦点、僚机与窄屏。再按[战斗回放](#战斗界面远行与裂隙)检查光束穿过三选一时的轮廓，逐行比较背景开启与隐藏的同种子轨迹。Godot 4.6.2 本机复跑中，背景两组各通过 17 项，15 条轨迹相同。

### 连续飞行与循环接缝

在 1280×720 画面上，星云每秒下移约 19 像素，巡航天体约 62 像素，母舰战日冕约 37 像素。两层星尘每秒分别移动 117 和 316 像素。星云与行星各自循环，行星离开屏幕后，下一颗从另一侧出现。

下列第一条回放保留实际出怪和自动开火，20 秒内不推摇杆。接缝检查临时隐藏两层快速星尘，分别比较巡航、星云、左右哨站和日冕跨过循环点的一帧与随后一秒的亮度变化。

```bash
out=$(mktemp -d)
godot --path . --windowed --resolution 1280x720 --fixed-fps 30 --audio-driver Dummy \
  --write-movie "$out/passage.avi" res://tests/battle_backdrop_probe.tscn -- passage
for size in 1280x720 1600x720 960x720; do
  godot --path . --windowed --resolution "$size" --fixed-fps 60 --audio-driver Dummy \
    res://tests/battle_backdrop_probe.tscn -- seams || exit 1
done
```

## 普通首只母舰的音画提示

参考 PixelFX `lightning/charge-up` 的内聚顺序。母舰当前护盾用低亮闭合细环表示。破盾时原环裂成短弧向外散开，留下一枚持续可见的暖色机芯。回盾预告时四小段断弧和碎光向内移动，回盾后才恢复闭环。角标沿本机位置对称收束，两个机师看到同一条准确的脉冲危险边界。

破盾沿用原 0.18 秒断裂声。回盾预告用约 0.29 秒的弱起音上扬扫频，锁定用约 0.085 秒的短鸣，只送给被标记本机。两种新提示用现有共享声部。暂停换线清掉旧短音，恢复时只绘制当前状态。实拍和静音画面口径见[首只母舰的音画提示](first_boss_pace.md#首只母舰的音画提示)。

## 航道母舰的侧翼盾沿

橙色虚线仍表示脉冲危险区。实际发射后，舰体另一侧用薄荷绿盾弧和空心菱形标出可击中的边缘。提示贴着碰撞轮廓，随母舰平移；脉冲锁定和 HUD（抬头显示）安全区保持原样。

## 终局激光的像素表现

参考固定版本的 PixelFX `arcane/arcane-beam` 明暗分层及 `lightning/charge-up` 向内收束。制作以 Godot 中的一倍画面为准，确认蓄力收向母舰、推进尖端轮廓、持续束的低亮边带，以及从炮口推进至束尖的淡出。[PixelFX 固定版本](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826)

游戏使用单个 CanvasItem 着色器；没有新增粒子节点、贴图或联机数据。按到束段最近点的距离区分核心持续命中（半径 16.5）与边缘灼伤（最大半径 55）。连续金橙亮芯融入流动暗红焰边；定向像素噪声形成沿束流动的火舌，外侧逐渐变暗，不用固定描边，也不越出真实判定。房主及单人逐帧读取伤害时钟，加入端用现有消息和快照时间恢复。同一对束段坐标锁定舰首，忽略迟到的常规朝向。最后 2 秒从炮口向尖端淡出；淡出的区域保留一层暗红热痕（中心略亮），直至原定伤害结束，随后只在束尖留 0.22 秒无伤害余光。

Godot 4.6.2 以 `b451652` 作基线。同一脚本、种子和视口按第 492、586、805、1345 物理帧对照蓄力、推进尖端、持续和收束。16:9 为 1280×720，20:9 为 1600×720。两版样本的激光时序、机体位置和生命值匹配。收束后的部分蓝色主炮数量受擦弹增益的墙钟衰减影响。三轮制作先对齐形状，再降低外带亮度并加分段流光，最后校准蓄力、出光与短余烬的明暗。

图形探针 22/22。斜向束在推进和接近持续结束时逐点检查内外圈、两端帽及安全区，敌弹和雨燕的不透明像素保持原色。实际伤害函数在尖端验证了 16.0 单位在当时版本为秒杀、17.0 和 54.5 单位各每秒扣 10 点、55.5 单位无伤。单人生命周期 32/32。双进程本机 ENet 回环的 Boss 门禁为房主 52/52、加入端 52/52，包含蓄力、推进与持续的实体快照恢复，以及开火后玩家移开、旧朝向更新不能转动舰首。炸弹击败、结算与换场时，激光节点随原生命周期清理。

本轮 Godot 4.6.2 图形探针 44/44；同一探针在几何描边版为 30/44。在外焰 36 个采样点中，24 个像素随时间变化，核心始终比外焰更亮。淡出起算 0.60 秒，炮口附近不透明度约为初始 20%，中段和束尖仍接近满值；1.30 秒时中段约 19%，束尖仍约 100%；1.96 秒时束尖约 21%。同时验证范围外无危险像素、原伤害未变、快照按同龄恢复逐像素匹配。用图形探针命令追加 `-- capture /已有目录` 可存六张 PNG。

真实图形双进程中，房主 1280×720 和加入端 1600×720 各 53/53。双方都录到推进光束、对齐的舰首和选卡叠层。常规联机 40/40，反馈联机 27/27。

基线可以用 `git archive b451652` 解到临时目录，使用 `git show 4c1d0d6:tests/battle_presentation_probe.gd` 取目录迁移前的探针后导入。当前项目使用工作树里的探针。截图和录像写入各自的已有输出目录。

```bash
godot --windowed --resolution 1280x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- capture /已有目录/16x9 verify
godot --windowed --resolution 1600x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- capture /已有目录/20x9 touch verify
godot --windowed --resolution 800x480 --fixed-fps 60 --audio-driver Dummy res://tests/boss_laser_visual_probe.tscn
godot --headless --path . res://tests/boss_lifecycle_probe.tscn -- solo
bash tests/run_probe.sh 18826 boss
bash tests/run_probe.sh 18827
bash tests/run_probe.sh 18823 feedback
```

单人中断用同一生命周期场景的 `bomb`、`game-over` 和 `scene-exit` 参数复跑。实拍由脚本驱动，20:9 的触摸是桌面模拟。手机与真实网络抖动下的显示待验。

## 裂隙母舰可读性

以 `SBH-Rift-Mothership-Design.png` 为造型参考。`python3 scripts/generate_assets/make_rift_mothership.py` 用 Pillow 重画肩甲、钢灰色层次和中央炮口。输出仍为 128×96 像素，33 单位碰撞圆沿用原尺寸。首版使用 2/3 倍精灵缩放，后续提高到 0.90 倍，细节见下节。

### 手机战斗界面与母舰尺度

普通奖励卡组在安全区居中，触屏上移到技能键上方。常规单卡最大为 300×136，标题 26 号，说明 20 号，窄屏换行。选卡期间，和卡组重叠的强化列表或分数行暂时让位。半透明卡面让重叠的激光和敌弹仍可辨认。窄可用区缩窄卡片并让说明换行。首卡试飞在机体面板下方选卡。Android 全屏的引擎安全区提供挖孔边距，原生桥从 `WindowInsets` 补充手势和圆角。桌面模拟采用同一画布换算。Android 10 起读取手势边距，Android 12 起读取圆角。 [Godot 4.6.2 Android 实现](https://github.com/godotengine/godot/blob/4.6.2-stable/platform/android/java/lib/src/main/java/org/godotengine/godot/GodotIO.java#L203-L237) · [Android WindowInsets](https://developer.android.com/reference/android/view/WindowInsets)

第 492 物理帧取同一艘母舰与第一档雨燕。母舰精灵的不透明像素外框由约 83×59 扩至 112×79，雨燕为约 67×62。淡出亮度的翼片延伸到碰撞圆之外，亮装甲和中央炮口标示交火目标。盾弧包住舰身，光束从同一世界坐标发出。单人和双端使用同一套精灵及受击缩放。

```bash
out=$(mktemp -d)
mkdir -p "$out"/{desktop,16x9,20x9}
godot --headless --path . --import
godot --path . --windowed --resolution 1280x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- verify "$out/desktop"
godot --path . --windowed --resolution 1280x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- verify "$out/16x9" touch inset
godot --path . --windowed --resolution 1600x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- verify "$out/20x9" touch inset
godot --path . --windowed --fixed-fps 60 --audio-driver Dummy res://tests/boss_laser_visual_probe.tscn
godot --headless --path . res://tests/mobile_check.tscn
python3 tests/run_first_card_probe.py "$out/first-card"
bash tests/run_probe.sh 19301
bash tests/run_probe.sh 19302 boss
bash tests/run_probe.sh 19303 feedback
```

同帧旧图由 `3280d59` 的原探针用相同窗口和时钟参数取得。图形探针模拟两指、旧触摸跨奖励、暂停、后台通知和重试。两台实体手机的系统边距、物理手柄和触屏手感待验。

#### 技能栏的拇指留白

手机端由技能栏自己的留白控制右下位置。三个按钮和完整热区同时向左、向上移。验收用相同战斗帧比对两种画幅、左右镜像缺口和无缺口的圆角模型，并通过两指确认移位后的技能仍能点中。普通选卡、移动和技能各走自己的输入。

常规画幅下，激光和散射的圆形热区直径为 106 个画布单位，闪避为 128。触屏按钮同时显示图标与动作名称，冷却数字有深色描边。三键按同一比例适应窄屏，实际触区与外圈重合。桌面技能块为 96×100，保留快捷键。用左右镜像缺口和圆角模型检查卡片、技能和战场中央互不遮挡。实体手机的拇指触达待验。

```bash
out=$(mktemp -d)
godot --path . --windowed --resolution 1600x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- verify "$out" touch inset inset-left
```

也可换成 1280×720。分别使用 `inset-left`、`inset-right`、`inset-rounded`，日志 `[SKILL_RECT]` 会输出实际热区与边距。

#### 积分区的圆角留白

面板或文字大小改变时，先用 `godot --headless --path . res://tests/draft_touch_probe.tscn -- solo 0 compact` 检查矮屏选卡和技能键之间的空隙。再用下面的命令检查长分数和双人分数。双人积分起点跟随队友面板的实际底边，预留 6 个画布单位。

移动端积分区距画布横边至少 40 单位、距上边至少 32 单位。系统安全区给出更严格的边界时沿用系统位置和原边距。P1 积分在右侧，P2 积分在左侧。总分、等级、波次和双人分数按文字实际高度排版，长分数从屏幕外侧向内扩展。

在 `5b991de` 上叠半径 92 单位的圆角遮罩，19 位总分最外侧只剩 5 单位边距，比分末位被裁。修复后边距为 40，首行距顶 32。用 16:9 和 20:9 核对无切口、左右横屏切口和上切口。两个画幅的实拍各通过 19 项，两个画幅交换房主的双进程各通过 40 项，桌面通过 5 项。双人比分分别用 19 位数字，比分保持完整且与母舰血盾条无交叠。遮罩由探针绘制，手机实测待复核。

```bash
godot --headless --path . res://tests/score_safe_area_probe.tscn -- solo 0 desktop
PROBE_KEEP_LOGS=1 bash tests/run_probe.sh 19931 score-safe-wide-client
PROBE_KEEP_LOGS=1 bash tests/run_probe.sh 19932 score-safe-wide-host
godot --audio-driver Dummy --windowed --resolution 1280x720 --path . \
  res://tests/score_safe_area_probe.tscn -- solo 0 capture /已有目录
```

20:9 图形复跑使用 `--resolution 1600x720`，在 `capture` 前加 `wide`。

### 首版复跑

用 Godot 4.6.2 在同机截取两版。这组历史命令使用当时版本的探针。复现基线时，将母舰首版的 `tests/battle_presentation_probe.gd` 复制到 `c26defe` 临时副本。候选版用 `verify` 校验顶部血条、选卡、输入和真实扣血。两版分别把输出写入已存在的目录。

```bash
godot --windowed --resolution 1280x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- capture /已有目录/16x9 verify
godot --windowed --resolution 1600x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- capture /已有目录/20x9 touch verify
tests/run_probe.sh 18599 boss
tests/run_probe.sh 18600
tests/run_probe.sh 18601 feedback
godot --headless res://tests/mobile_check.tscn
godot --headless --fixed-fps 60 res://tests/combat_visual_probe.tscn
```

基线命令省去 `verify`。实拍的蓄力、推进、解除和可攻击分别取第 492、622、1345 和 1430 物理帧。测试脚本提交键盘或触屏事件，保留引擎的走位、碰撞和激光绘制。擦弹加速按墙钟衰减，后段计入的蓝色主炮弹数可不同。

联机专项用真实 ENet 双进程，跑完一次完整激光。加入端先通过现有实体快照保留正在画的光束，再模拟光束绘制节点缺失并恢复当前进度。解除后重发一次解除、上一阶段、旧快照和其他实体编号，验证碎片和顶部提示只出现一次。受保护与可攻击阶段各用一次真实主炮碰撞，随后再击毁并拾取六件掉落。图形模式可分别用 `-- host <端口> capture <已有目录>` 与 `-- client <同端口> capture <已有目录>` 抓取两端画面。并排验收时，让两个窗口各有一部分可见。

### 本机验收

- `c26defe` 的双进程复现里，实体快照替换了同一艘母舰。顶部仍显示蓄力和护盾，舰体护盾却已消失。
- 16:9 实拍通过 24/24，20:9 实拍通过 28/28。第 622 帧，两种画幅各抽样 3,734 个暖色弹幕像素和 25,871 个光束区域暖色像素。对应像素的坐标和颜色均与基线一致。母舰肩甲在光束外仍可辨认，顶部生命条和选卡互不重叠。
- Boss 专项无窗口房主 47/47、加入端 43/43。双窗渲染房主 48/48、加入端 44/44。主炮碰撞时，有盾保持 936.67 生命值，解除后降为 928.67，加入端收到相同的扣血。每端只显示一次碎裂和解除，六件掉落的坐标、顺序、归属及奖励次数通过核对。
- 常规联机 40/40，反馈联机 25/25，宽窄端轮换房主各 29/29。单人渲染专项 32/32，覆盖盾片与前景敌弹的同帧像素、碎片释放与击毁。桌面模拟触屏 13/13，战斗画面 21/21，导入及主场景启动通过。常规联机仍有已知的入场寻址消息，立即退出时仍可见引擎对象清理提示。
- 桌面模拟触屏与键鼠输入、同机双进程联机均已覆盖。真人辨识与手机双机未验。

## 固定的生产假设

- 游戏类型：2D 俯视角 Roguelike 弹幕射击
- 视觉：像素风 / 街机高对比，2D 精灵
- 范围规则：先保证联机与战斗节奏稳定，再谈资产替换
- 主原则：**零外部依赖**——引擎刚装好、仓库刚 clone 下来就能跑出完整画面与音效

## 战斗反馈试听

同一场景可运行 `godot --headless --fixed-fps 60 res://tests/combat_feedback_probe.tscn` 验证，图形模式用 `--write-movie /已有目录/frame.png` 导出逐帧画面和立体声 WAV。录制包含主炮、两次破盾、精英击毁，以及夹在密集命中间的玩家受击和 Boss 激光蓄力。对照时用同一背景音乐、事件帧和播放电平，静音时检查火花、击毁轮廓及敌弹遮挡。

按每秒 60 帧录制时，比较第 0 至 320 帧，共 5.35 秒。1.5.3 的录制探针会在原片段后多写 3 帧，给混音器留出释放声音的时间。末尾这 0.05 秒不计入画面和电平对照。

双进程运行 `bash tests/run_probe.sh 7855 feedback` 可核对房主及加入端的命中、两次破盾、击毁和 P2 受击。两边都要看到金环出现、消失、恢复、再次消失。精英当前的回盾计时器只重置计时，用例通过既有护盾快照注入正值，以覆盖第二次破盾。无窗口实时时钟检查可运行 `godot --headless res://tests/combat_feedback_probe.tscn -- realtime audio-tail`，等待受击声在连续开火中自然播完。

## 战斗界面、远行与裂隙

设计来自本项目的三张 HUD 稿与《远行与裂隙》合成对照。战斗层用正式机体、弹体、激光与命中效果实拍。用 `70f2ad1` 和新版本分别录制 1280×720、1600×720。检查蓄力、推进和开盾结束时的状态读数，三选一与激光同画时的遮挡，以及移动、选卡和自动开火是否可同时操作。

### 日蚀航线的声音

| 场景 | 乐曲 | 每分钟拍数 | 小节 | 循环长度 |
|---|---|---:|---:|---:|
| 标题和大厅 | 泊光 | 96 | 16 | 40 秒 |
| 巡航 | 逐光 | 120 | 32 | 64 秒 |
| 母舰 | 暗面 | 144 | 24 | 40 秒 |

《泊光》的长音铺在左右声道，短小的钟声隔空应答。《逐光》每 16 秒换一次织体，从稀疏拨弦到切分低音、重奏和退潮时的长音。《暗面》保留半速军鼓，用失真低弦、铜管和定音鼓压出重拍。

巡航和母舰各有一条四小节的打击乐循环，和对应主曲从同一采样起跑。敌弹增多、精英入场或主炮加速时逐渐推入，清场后慢慢退出。选卡时减弱打击乐，返回战斗继续原来的拍子。标题及大厅不加这一层。主旋律和鼓点一起为警报让出音量。

三段立体声配乐采用 44.1 千赫采样。混响、延迟和跨小节长音在离线合成时绕回开头，循环边界不留静音。武器以短促的音头保留发射时机，护盾碎片、闪避气流和双星合体用左右声道表现空间。激光预警和受击位于中央，单声道外放也能听到。

### 星港委托版本的离线检查

使用 `scripts/generate_assets/music/compose.py` 重新生成整套音频，与仓库中的波形逐字节一致。《逐光》和《暗面》包含满音量的打击乐层。下表测量进入游戏混音器之前的采样，不含音效。接缝差取每声道末尾和开头的差值绝对值，再取两声道中的较大值。三个接缝均小于各曲相邻采样差的第 99 百分位。

| 曲目 | 采样峰值（相对满刻度分贝） | 合为单声道后的电平变化（分贝） | 接缝差占满刻度 |
| --- | ---: | ---: | ---: |
| 泊光 | −14.92 | −0.17 | 0.357% |
| 逐光 | −9.89 | −0.07 | 0.345% |
| 暗面 | −11.76 | −0.12 | 0.137% |

用 `python3 scripts/dev.py check --focus audio` 检查实际播放中的进房续播、鼓点随战况变化、淡入淡出、警报和受击衰减。扬声器听感另用真机验收。

这一版的 69.5 秒自动试飞中，约第 5 秒打破加速舱，第 17 秒穿过第二环，第 46 秒拆锁扣，约第 50 秒加选。录制文件转成立体声视频后的综合响度为 −20.4 LUFS，真峰值为 −2.2 dBTP。另录的 25.5 秒母舰战为 −18.4 LUFS 和 −4.2 dBTP。两个画幅都通过了激光与选卡同屏、左手按住摇杆时右手选卡等 60 项图形检查。录宽屏时以保存的原尺寸截图为准，默认录像宽度可能仍按 1280 像素裁切。

巡航时行星弧面斜切右缘，母舰入场时日冕围住暗盘。星野随本机画布铺开。底图生成与当前验收见[日蚀航线](#日蚀航线)。下方实拍和混音数据来自最初的远行与裂隙版本。

同一播放器先淡出 160 毫秒、切流、再淡入 340 毫秒。进房续播，重试从巡航开始。预警和受击让音乐短暂降低 6 分贝，连续触发延长衰减窗口。战斗结束清空战斗声轨，返回标题重新奏响《泊光》。

### 新配乐的混音对照

同一战斗脚本录制 25.2 秒，两次各通过 30 项。旧版综合响度为 −22.2 LUFS（相对满刻度响度单位），新版为 −21.9。真峰值从 −4.4 降至 −5.9 dBTP（相对满刻度真峰值分贝）。这是整场对照，部分采样点的射击计数相差两发，不能拿来做逐采样相减。背景开关的两次独立测试各通过 9 项，15 条轨迹一致。

三段配乐、两条打击乐循环和音效可离线复原。音乐测试使用实时时钟，固定帧率会让场景计时器跑在混音线程前面。单独运行两段音频测试和实际进房往返时，使用下面的命令。

```bash
python3 scripts/generate_assets/music/compose.py "$out/score"
godot --headless --path . res://tests/battle_music_probe.tscn
godot --headless --fixed-fps 60 --path . res://tests/combat_feedback_probe.tscn
python3 tests/run_entry_ui_probe.py "$out/entry" --case walk --format wide
```

### 早期版本的实拍与混音

MacBook 用 Godot 4.6.2 录制了两版的 1280×720 与 1600×720。第 622 物理帧一边是旧版重叠的血条与卡面，一边是新版独立两行。两版同帧的机体位置一致，两种画幅都能看见光束起点和穿过中场的暖色弹幕。宽屏触摸用脚本把两根独立的屏幕触点交给视口，左指持续移动，右指确认第二张卡，期间自动射击继续。斜向光束来自 Boss 的原推进入口。录制脚本固定出场和选卡帧，收口墙钟驱动的命中定格并安排走位，保留真实弹体碰撞、扣血、激光、命中和击毁。

原始混音由引擎以 48 kHz 输出。每版 1512 帧、25.2 秒，连续拼接且保持同一主输出电平。Boss 在约 5.2 秒切入，7.3 秒鸣响激光预警，10.4 秒出现激光与选卡同帧，23.8 秒击败并切回巡航。基线峰值 −5.73 dBFS，候选峰值 −5.38 dBFS，均无满幅削波。候选的两段报警音、实际扣血和早段命中均能在原始混音中定位。音轨边界的相邻样本差不超过满幅的 0.055%，引擎循环没有更换播放实例。手机扬声器和真人听辨尚未验收。

背景显示与隐藏各通过 5 项，种子 1121 的出场轨迹、抽卡与扣血日志逐行一致。图形回放在 16:9 通过 16 项，在 20:9 通过 20 项。移动端交互门禁 13/13，首卡固定轨迹 194/194，按键与超时的四条完整流程全部通过。房主和加入端从巡航打到 Boss 击败，再结算、重试和退回标题。无窗口 Boss 专项 70/70，分别用 1280×720 和 1600×720 实拍再通过 72/72。常规联机 40/40、反馈联机 25/25，宽窄端分别当房主的真实渲染各 36/36。音乐单场景 13/13，覆盖循环、切换中断、叠加预警和停播。普通局域网单次复跑仍可见既有入场寻址消息，立即退出时还可能出现 Godot 音频对象清理警告。

### 复跑

在仓库根目录运行。先确保 Git LFS 素材已下载。图形命令使用 [Godot Movie Maker](https://docs.godotengine.org/en/4.6/tutorials/animation/creating_movies.html) 导出引擎画面和原始混音。16:9 两版各写一段有声录屏，20:9 两版各留五张原尺寸帧。对照的图片文件名为 `cruise.png`、`charge.png`、`laser-and-draft.png`、`laser-hold.png`、`cruise-return.png`。

```bash
out=$(mktemp -d)
mkdir -p "$out"/{baseline,A16,A20,B16,B20,wide-host,wide-client}
git archive 70f2ad1 | tar -x -C "$out/baseline"
for ext in gd tscn; do
    git show "4c1d0d6:tests/battle_presentation_probe.$ext" > "$out/baseline/tests/battle_presentation_probe.$ext"
done
godot --headless --path "$out/baseline" --import
godot --headless --path . --import
godot --path "$out/baseline" --windowed --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy \
  --write-movie "$out/A16/engine.avi" res://tests/battle_presentation_probe.tscn -- capture "$out/A16"
godot --path . --windowed --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy \
  --write-movie "$out/B16/engine.avi" res://tests/battle_presentation_probe.tscn -- verify "$out/B16"
godot --path "$out/baseline" --windowed --resolution 1600x720 --fixed-fps 60 --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- capture "$out/A20" touch
godot --path . --windowed --resolution 1600x720 --fixed-fps 60 --audio-driver Dummy \
  res://tests/battle_presentation_probe.tscn -- verify "$out/B20" touch

godot --headless --path . --quit
godot --headless --path . --scene res://scenes/main.tscn --quit-after 20
godot --headless --path . res://tests/mobile_check.tscn
godot --headless --path . res://tests/battle_music_probe.tscn
python3 tests/run_first_card_probe.py "$out/first-card"
for state in visible hidden; do
  godot --headless --path . --fixed-fps 60 res://tests/battle_backdrop_probe.tscn -- "$state" > "$out/$state.log" || exit 1
done
diff -u <(rg '^\[TRACE\]' "$out/visible.log") <(rg '^\[TRACE\]' "$out/hidden.log")
bash tests/run_probe.sh 19119
bash tests/run_probe.sh 19113 feedback
bash tests/run_probe.sh 19118 boss
bash tests/run_probe.sh 19116 wide-host "$out/wide-host"
bash tests/run_probe.sh 19117 wide-client "$out/wide-client"
```

在仓库根目录用装有 NumPy 的 Python 运行 `python3 scripts/generate_assets/music/compose.py "$out/loop-rebuild"`，再用 `diff -r -x '*.import' assets/audio "$out/loop-rebuild"` 核对。将输出目录换成 `assets/audio` 可直接重建。合成无需外部采样或音色库。

## 普通命中与普通敌机击毁的 PixelFX 对照

图集只用于玩家弹体击中普通敌机，以及普通敌机击毁。玩家受伤、陨石、精英和 Boss 的接触沿用原画，主炮击盾和核心拾取各走原有的专用画法。武器在扣血前确定目标类别，加入端按房主确认的类别绘制。验收以 `0939598` 的真实玩家扣血画面为参照，在同视口、同落点、同为 35 毫秒时比对像素；普通命中和击毁继续对照已通过的 B。

两版的玩家都从 50 血降到 49。受击火花在 `0939598` 占 11×11 像素，`3681e25` 扩成 15×16，修复后的整张透明帧与 `0939598` 相同。主炮、激光、导弹和溅射命中普通敌机时仍与 B 相同。回归使用从两个历史提交实际渲染出的参考帧。运行 `godot --windowed --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy res://tests/impact_scope_probe.tscn` 可检查像素与落点；追加 `-- verify /已有目录` 可留图，本轮含保存检查共 43/43。普通特效六组实拍的逐帧测量与原报告一致。修复后的反馈联机为房主 12/12、加入端 13/13，新增检查覆盖普通、带盾和破盾后的三种接触。[玩家受击的三版同帧图](../deliverables/pixelfx/player-hurt-35ms.png)

采用 B。左侧 A 是 `09395981e6d8ea47e28e3824f9b376170ca9b2d6`。在同一轮三机交火中，B 的冰蓝火花标在弹体接触处，敌机消失时，暖色亮闪从机体中心散成几块碎片。横穿两处的橙红敌弹都能沿原轨迹追踪。视频前 2.33 秒按原速和原倍率播放，后半段把单次反馈放慢到四分之一速，并另取隐藏敌弹图像的两次渲染展示火花和碎片本身。[同屏视频](../deliverables/pixelfx/ordinary-feedback-ab.mp4) · [前景敌弹与关闭特效的同帧对照](../deliverables/pixelfx/projectile-overlap.png)

| 原倍率检查 | Godot 4.6.2 桌面实拍，每秒 60 帧 |
| --- | --- |
| 接触与退场 | F032 命中 `(640,320)`，B 当帧在接触处亮起，F037 为末帧。F064 普通敌机在 `(640,300)` 击毁，B 的碎片在 F072 后消失。对应 100、150 毫秒。A 的两次起帧都曾画在屏幕左上角。B 为这两种静止特效关闭出生位置插值。 |
| 连续交火 | 固定 8 次开火及接触，击毁 4 架。A、B、关闭特效及各自隐藏敌弹图像的 6 组录像，每组 140 帧。逐帧的敌弹和特效坐标相同。100 个没有特效节点的时刻，A、B 和关闭特效的全屏像素相同。 |
| 前景遮挡 | F034 敌弹中心与接触点重合，F066 与击毁中心重合。用隐藏敌弹的同帧找出弹体下方确有特效的位置。A 的 4,096 个、B 的 2,611 个重叠像素样本，各自都与关闭特效时的前景颜色完全相同。 |
| 释放与重启 | 8 次命中、4 次击毁均退场。当前 `Pool.release` 会注销并释放节点。另将同一节点依次切换为普通、护盾、核心、普通，与新节点同帧逐像素比对。护盾和核心也分别与 A 比对。 |

**素材与运行时**　命中取自 `bullet-impact` 的开头。以实际火花 `(116,60)` 为中心裁切、旋转四分之一圈，落在 31×31 小格的 `(15,15)`。上游的默认锚点 `(116,84)` 在接触点下方 24 像素。击毁取自 `big-explosion` 的初闪和受光碎块，按俯视角向四周散开。游戏只读取六帧和九帧的透明图集，缺少图集时沿用原先的程序绘制。图集可用 Node.js、Python 和 Pillow 在仓库根目录离线重建，命令为 `node scripts/generate_assets/make_pixelfx.mjs /path/to/pixelfx`。Android 资源包随图集附带授权与署名。[上游固定版本](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826) · [MIT 授权与原始 NOTICE](../assets/sprites/explosion/PixelFX-LICENSE.txt)

**复跑**　下列命令在本仓库根目录运行，需要 Git LFS（大文件存储）中的素材已下载。A 导出到临时目录，两版使用同一份夹具。夹具在指定帧调用正式子弹接触回调，危险弹按正常物理步进飞行。六组图像只切换绘制，碰撞回调和时间线相同。

```bash
out=$(mktemp -d)
mkdir -p "$out"/{baseline,A,B,OFF,A-clear,B-clear,OFF-clear}
git archive 0939598 | tar -x -C "$out/baseline"
for ext in gd tscn; do
    git show "4c1d0d6:tests/pixelfx_probe.$ext" > "$out/baseline/tests/pixelfx_probe.$ext"
done
godot --headless --path "$out/baseline" --import
godot --headless --path . --import
take() {
    local project=$1 name=$2
    shift 2
    godot --path "$project" --windowed --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy \
        res://tests/pixelfx_probe.tscn -- capture "$out/$name" "$@"
}
take "$out/baseline" A
take . B
take . OFF off
take "$out/baseline" A-clear hide-bullets
take . B-clear hide-bullets
take . OFF-clear off hide-bullets
python3 tests/compare_pixelfx.py "$out"
```

回归在配有 Radeon Pro 5300M 的 MacBook 上完成。无窗口检查通过战斗画面 21/21、战斗反馈 14/14、PixelFX 事件与释放 14/14。每组实拍另做 3 项同节点重启的像素断言，共 17/17。移去两张图集的独立副本里，程序绘制的普通火花和击毁也与 A 的对应像素吻合。[逐帧测量结果](../deliverables/pixelfx/measurements.json)

双进程局域网回归中，常规房主 24/24、加入端 16/16，反馈房主 9/9、加入端 10/10，四个进程均退出 0。一次建房遇到本机 7897 端口占用，换到空闲端口后完成复跑。

```bash
godot --headless --fixed-fps 60 --path . res://tests/combat_visual_probe.tscn
godot --headless --fixed-fps 60 --path . res://tests/combat_feedback_probe.tscn
godot --headless --fixed-fps 60 --path . res://tests/pixelfx_probe.tscn
bash tests/run_probe.sh 17943 feedback
bash tests/run_probe.sh 17944
```

### 静止命中特效的出生坐标

静止命中效果以调用方提供的世界坐标为准。主炮接触点、溅射目标当时的位置和房主确认的历史接触点，在效果入树前换算成场景局部坐标。该节点关闭物理插值。火花留在原位，随镜头取景。冰白、护盾、普通敌机图集和核心金环沿用各自的图样、时长与层级。

Godot 4.6.2 在同一平移和缩放的父节点下，以每秒 120 帧渲染两次远隔接触、盾面火花和普通敌机图集。目标与取景均逐帧移动。基线 `0acdea8` 的两处冰白火花和盾面火花都在首帧出现在父节点原点，第二次冰白火花的首帧中心约为 `(62,42)`，该帧接触点为 `(413,200)`。修复后的首帧中心约为 `(413,201)`，四组全程落点与释放为 8/8。同龄像素与武器接触检查为 29/29，包含玩家扣血、直击、激光、导弹和溅射。真实双进程反馈门禁，房主 13/13、加入端 14/14。加入端的场景有偏移，房主将精英的历史接触包延后 100 毫秒发送，期间目标移位。两端在同一世界落点创建火花。

```bash
out=$(mktemp -d)
godot --windowed --resolution 1280x720 --fixed-fps 120 --audio-driver Dummy \
    res://tests/impact_scope_probe.tscn -- anchors "$out"
godot --windowed --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy res://tests/impact_scope_probe.tscn
bash tests/run_probe.sh 18753 feedback
```

这组桌面样本复现了偏位机制。玩家反馈中的当时画面与手机上的表现待验。

手机双机、手机屏幕上的辨识度及真人盲测尚未验收。回退时执行 `git revert <本批提交 SHA>`。

## 视觉方向

- **基础参考**：Contra / Metal Slug 时代的街机可读性
- **实现**：2D `Sprite2D` + 低分辨率程序化贴图 + 最近邻过滤（`default_texture_filter=0`）
- **光照**：不用实时光照，用颜色与辉光营造高对比
- **可读性优先**：玩家、弹幕、精英、Boss 必须一眼分得开；任何特效不得遮挡弹幕
- **动画**：靠贴图缩放 / 旋转 / 颜色渐变实现，不引入骨骼动画

## 资产来源

### 程序化生成（`scripts/visuals/sprite_factory.gd`）

| 资源 | 函数 |
|------|------|
| 玩家飞机（随等级增大） | `create_player_sprite(level)` |
| 敌人（3 种类型） | `create_enemy_sprite(type)` |
| 精英 | `create_elite_sprite()` |
| 子弹（带缓存） | `create_bullet_sprite(is_player, level)` |
| 道具（6 种图案，带缓存） | `create_powerup_sprite(type)` |
| 小行星纹理 | `apply_asteroid_texture(sprite, size)` |
| 爆炸序列帧 | `create_explosion_frames()` |
| 战斗背景 | `make_backdrops.py` 生成星云和天体，`battle_backdrop.gd` 生成两层星野并推进视差 |

### 离线生成的主要贴图

| 资源 | 路径 | 说明 |
|------|------|------|
| Boss 贴图 | `assets/sprites/enemies/boss/boss_01.png`~`boss_05.png` | 项目脚本生成，沿用出场轮换与阶段换型 |
| 玩家等级外形 | `assets/sprites/player/variants/lv01.png`~`lv05.png` | 每 5 级一档 |
| 火力 | `assets/sprites/bullets/` | 四档主炮、炮口、追踪弹、挂舱和敌弹 |
| 补给 | `assets/sprites/powerups/` | 回复、强化、加速、散射、炸弹和核心 |
| 大型爆炸 | `assets/sprites/explosion/rupture.png` | 每帧 160×160 |
| 技能图标 | `assets/sprites/ui/skill_{laser,skill,dash}.png` | HUD 技能槽，**规格见下节** |
| 图标 | `assets/sprites/ui/icon.png` | 项目图标 |

以上路径固定，新增外形必须沿用命名规则，缺失时才回退程序化占位图。

### 第一档雨燕

第一档雨燕用 `python3 scripts/generate_assets/make_swift.py` 离线生成。两架 48×48 机体采用同一透明轮廓，色阶与机腹标记分别绘制，短尾焰共用一张贴图。双炮口对应机身局部坐标 (±12, −24)，尾焰节点在 (0, 32)。关闭 `feedback_controller.gd` 的 `USE_SWIFT_HULL` 时，首档也走等级贴图。缺图时沿用程序化机体。

两架雨燕沿用相同的透明轮廓，P2 靠机腹的两个亮点与 P1 区分。旧红色贴图曾把品红慢弹染成近红。现在 `combat_visual_probe.gd` 从实弹中心取样，乘上精灵与父节点的调色值，核对弹芯仍为慢弹色（当前为 `#FF57CC`）。改图后还要把两架雨燕放回弹幕里复看。

P1 精修以 `3d960c3` 为对照，只在既有剪影内调整像素。用连续亮边勾出机头与掠翼，座舱受光面和机腹暗面分开，两个喷口各有暗槽。机腹保留一条中线，最亮的一段落在真实碰撞圆的圆心。验收用同一段密集弹幕，以 1280×720 原倍率看 P1 机头、圆心和旁边的 P2 双标记。

本机固定走位回放共 180 帧，同屏有 136 至 153 枚敌弹。173 帧能看到中线最亮的一段，位置距圆心最多 1.4 像素。另 7 帧是前景敌弹经过圆心。短尾焰距碰撞圆外缘至少 4.3 像素。首次看到机体的玩家能多快认出朝向和受击位置，留给试玩判断。

### 抬头显示（HUD）技能图标的像素画规格

`assets/sprites/ui/skill_*.png` 三张必须规格一致，规格是**实测反推**出来的：

| 项 | 值 | 怎么测出来的 |
|---|---|---|
| 画布 | 128×128 RGBA | 直接读 |
| 网格 | 在 32×32 上作画，最近邻放大 **4 倍** | 统计同色连续像素块长度，恒为 4 |
| 色彩 | 深色描边 + 3~5 级明度阶梯，色数 ≤11 | 统计不同 RGB 值个数 |
| 导入 | `compress/mode=0`（无损）、`mipmaps/generate=false` | 读 `.png.import` |

**为什么不用图像模型直接出图标**（2026-09-28 实测，出过 3 轮共 12 张候选）：
模型输出是大面积近乎同色的平滑渐变，512 → 32 的面积平均会把细描边冲掉、
把镂空填满，落到 32×32 上只剩两三个亮色档，形状糊成一坨圆饼。
**像素画能用是因为形状由少量、刻意的大色块构成，平滑渲染缩小只会变饼。**

所以定下这条规矩：**造型可以来自模型，工艺必须由代码保证**。
新增 HUD 图标走 `scripts/generate_assets/make_skill_icon.py`——
直接在 32×32 网格上按块画，明暗分层由到描边的距离决定，天然就是像素画。
该脚本也保留了 `ai` 子命令（抠底 + 裁剪 + 量化 + 补描边）供其他题材复用。

**方向语义要在出图前就定死**：闪避试过朝左的构图（更好看），
但闪避是"向前突进"语义，朝左会被玩家读成"向左移动"，否掉了。
最终造型是朝右的双人字箭头（`»`，快进/冲刺的通用符号）+ 左侧速度残影。

### 动态绘制（不占贴图）

| 效果 | 实现 |
|------|------|
| 玩家护盾环 | `shield_ring.gd` 根据护盾余量绘制两段弧线 |
| 普通命中 / 核心确认 | `hit_effect.gd` 在世界层级 −1 绘制 0.10 秒冰色火花或 0.30 秒金色断环。沿用 `Pool` 取用与释放，每次效果共用一个绘制节点。 |
| 精英护盾光晕 | `shield_circle.gd` |
| 母舰护盾细弧 | `boss.gd` 按房主盾相位绘制。冷青为打盾触点，暖白为打本体，破盾用原位短碎片。[验证](boss_shield_rhythm.md) |
| 破盾碎裂 | `shield_shatter_burst.gd` |
| 激光光束 | `laser_bolt.gd` 绘制尖端和分段光迹 |
| 闪电链 | `lightning_line.gd` 在相邻命中点之间绘制电弧、分叉和触点 |
| 终局激光 | `boss_ultimate_laser_visual.gd` 绘制蓄力和余烬，`boss_laser_beam.gdshader` 绘制圆端帽与两圈危险边界 |

## 音频

配乐与常用音效由仓库内的脚本离线合成。运行时只选择声部、调音高和音量。

| 模块 | 说明 |
|------|------|
| `sfx_manager.gd` | 武器、命中、闪避、护盾、合体和界面提示共用 24 个声部，开火与关键警报保留独立位置 |
| `bgm_manager.gd` | 首页、巡航与母舰共用四音动机，分别整段循环 |
| Boss 阶段 | 房主的阶段通知同时切换底图与配乐，两端各自淡入淡出 |

## 生产顺序

1. 保持程序化管线的完整性（任何新实体优先程序化出图）
2. 联机链路与战斗节奏打磨
3. 只在程序化表现确实不足时，才为关键形象补外部资产
4. 外部资产一旦引入，必须同时提供程序化回退

## 文档交叉引用

- `docs/architecture.md`：代码结构唯一权威
- `docs/Design_Decisions.md`：冻结的范围与设计意图
- `agents.md`：Agent 轮次工作规则
