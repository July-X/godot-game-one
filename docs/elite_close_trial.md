# 精英近身抢攻 A/B

从标题点「试飞任务 → 开场试飞」，再选「近身试飞 A」或「近身试飞 B」。首项「开始 90 秒试飞」进入完整试飞。近身试飞中点「重试」保留版本，点「返回试飞选择」可换版。桌面也可按 R 重试。

直接运行 `res://scenes/elite_close_trial.tscn` 进入 A，启动参数加 `--close-b` 进入 B。直接运行时底部返回标题。

## 规则和画面

18 秒包括镜像护航的完整前情。两版都在第 1 秒生成原来的镜像编队，第 215 个物理帧入场一架裂隙猎手，生命 125、护盾 50。入场使用种子 90220。双方都使用正式溅射弹头，护航机还活着就实际发射。精英被击毁后，已发出的弹沿用原规则，倒计时仍到 18 秒。

A 沿用现有伤害。B 在原破盾阶段的第 0.22 到 1.30 秒内检查本机和精英的中心距离，208 个画布单位内实际命中的主炮弹额外造成 5 点伤害。近身圈淡线表示将开启，亮线表示已开启，收益出现时抬头显示短暂写出实际数值。关窗后继续按现有破盾阶段结算。两版的暖色弧出现在血条外侧，在现有开火前约 0.28 秒提示回击。暖色弹、冷色近身圈和数值反馈分别落在弹道、范围和抬头显示。

最初每颗弹加 10 点时，贪留对照在回击前已能击毁精英。调为 5 点后，无伤抢攻仍能缩短击杀，贪留则会在收窗后吃到回击。

## 固定输入结果

A 生成摇杆指令，B 逐帧重播。贴近的三条路线先瞄准护航聚团，等猎手发出第一轮弹再横移，回切时沿当前敌机方向推杆。提前进入的路线在破盾时撤退，贴近后撤在第 7 秒拉开，0.6 秒后转向猎手继续射击。贪攻路线留在近处。所有转向都通过正式摇杆执行。

两版同一画幅和航线的 1,080 帧玩家位置必须一致，第一笔加成前还要逐帧核对精英状态、护航出生与实际弹道。下表时间均从 18 秒试飞入场算起。

| 操作 | 16:9 | 20:9 |
| --- | --- | --- |
| 贴近后撤 | A 10.43 秒击毁，B 8.82 秒击毁 | A 11.50 秒击毁，B 8.82 秒击毁 |
| 全程绕开 | 两版零敌弹接触和损失，精英保有 125 生命与 50 护盾 | 同左 |
| 提前进入 | 开窗前近身命中后无伤拉开，精英在两版均剩 103 点生命 | 两版均剩 115 点生命，无伤拉开 |
| 关窗后进入 | 正常伤害，实弹命中后拉开时精英仍可回击，A/B 均无伤 | 同左 |
| 贪攻不撤 | A 9.20 秒、B 8.17 秒击毁，两版均损失 3 点机体生命 | A 9.20 秒、B 8.18 秒击毁，同样损失 3 点机体生命 |

贴近后撤的 B 在两种画幅都触发了八颗主炮弹的额外伤害。窗口关闭时精英在 A 剩 75 点生命，在 B 剩 35 点。两版都截断了护航齐射，飞机没碰到敌弹。贪攻不撤时，猎手在第 429 帧回击，第 443 帧命中玩家。B 虽然更早击毁猎手，依然会吃到这轮回击。

## 本地复跑

```bash
godot --headless --path . --editor --import
godot --path . res://scenes/elite_close_trial.tscn
godot --path . res://scenes/elite_close_trial.tscn -- --close-b

godot --headless --fixed-fps 60 --path . res://tests/opening_trial_probe.tscn -- --entry
godot --headless --fixed-fps 60 --path . res://tests/opening_trial_probe.tscn -- --entry --wide

out=$(mktemp -d)
python3 tests/run_elite_close_trial_probe.py "$out"
python3 tests/run_opening_trial_probe.py /tmp/opening-90-regression
godot --headless --path . res://tests/mobile_check.tscn
bash tests/run_probe.sh 19572
```

两条 `--entry` 命令用模拟触摸从标题进入两版，核对同版重试、返回换版、完整 90 秒入口与普通单人。选择页另用不对称安全区检查按钮的完整点击范围。

同一目录保存 `summary.csv`、逐帧 `replays.json` 和各条航线的摇杆文件。以下命令在临时项目副本中录制完整的 20:9 贴近后撤 B。Godot 4.6.2 的影片尺寸由录制用窗口设置决定，`--resolution` 负责运行窗口尺寸。[Godot 录制器源码](https://github.com/godotengine/godot/blob/4.6.2-stable/main/main.cpp#L4374-L4389)

```bash
capture=$(mktemp -d)
git archive HEAD | tar -xf - -C "$capture"
printf '%s\n' '[application]' 'config/name="Space Bullet Hell - Elite Close Recording"' \
  '[display]' 'window/size/window_width_override.movie=1600' \
  'window/size/window_height_override.movie=720' > "$capture/override.cfg"
godot --headless --path "$capture" --editor --import
godot --path "$capture" --windowed --resolution 1600x720 --fixed-fps 60 --disable-vsync \
  --audio-driver Dummy --write-movie "$out/close-b.avi" --quit-after 1210 \
  res://tests/elite_close_trial_probe.tscn \
  -- press "--flight=$out/1600-press-flight.json" --close-b --hold-result
```

删除 `--close-b` 并换输出名可录 A。录 16:9 时，把配置和命令中的宽度改为 1280，使用对应的 1280 路线文件。录贪攻使用 `hold` 和对应的贪攻路线文件。

记录来自 Mac 实际渲染和模拟摇杆。脚本清除了由墙钟恢复的命中定格，保留真实伤害、投射物、惯性与碰撞。绕行指令由脚本读取可见弹体生成，再在 B 重播。手机真机以及玩家能否读懂窗口、愿不愿意冒险或重试，仍待试玩验证。
