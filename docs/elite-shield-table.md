# 交战强度与回放

精英回放用小幅推杆持续瞄准，自动主炮和导弹照常开火。分别检查前期双炮、12 级平行齐射、30 级平行齐射、30 级追踪扇射和不带追踪与溅射的扇射。中后期这四种配置要求在 5 至 16 秒之间击毁精英，至少开火三轮并打出缺口环射。这个范围只用于固定回放，实战没有锁血或强制定时。

中后期精英本体首次低于或等于七成时，下一次开火留给缺口环射。即使集火直接跨过三成半，也不会跳过这一招。它替换原来的射击机会，残血预判不会同帧叠加。

普通局第 12、30、60 级分别需要 32、38、40 次击毁。第 6 至 15 级逐步把耐久下限从稳定主炮的 4 秒过渡到集中火力的 6.8 秒，总上限仍为稳定主炮的 14 秒。平行齐射按全中估算，追踪扇射按八成估算，最多计五条弹道。无追踪扇射只计稳定命中。双人局按在场的存活机师分别计算。

按每秒稳定命中的主炮伤害估算耐久，临时擦弹加速、闪电链、散射技能和队友合体保留实际收益。单人和双人分别按在场机师的主炮计算，房主结算。表中秒数指连续命中所需时间，实战还要走位、破盾与等待窗口。

| 对象 | 规则 |
|---|---|
| 精英 | 每位机师生命上限的 2.5 倍配本体、1 倍配盾。每次遭遇增加 10%，最高 2.8 倍。耐久在稳定主炮的 4 至 14 秒之间。普通局从第 6 级开始提高持续集火下的耐久下限，第 15 级封顶。追击最高每秒 182 像素。 |
| 母舰 | 保留首战最低耐久、双人协作系数与破盾增伤。等级与遭遇次数的乘积最高 1.65 倍。单人按至少两条、至多 3.4 条有效弹道估算，双人各自按原来的命中比例估算。 |
| 玩家激光 | 每发初始 5 点，10、20、30、40、50、60 级依次为 10、20、30、40、50、60 点，此后保持 60。 |
| 炸弹 | 清普通机。带盾精英、母舰最多扣满盾的 60%，不穿盾。无盾精英扣满血的 20%，无盾母舰扣满血的 12%。 |
| 母舰光束 | 亮芯半径 16.5，连续停留 0.35 秒致命。边缘至半径 55，沿用各机师独立的灼伤累计。 |

从项目根目录运行。普通机的同阵型回放会提前安排敌机出场，飞机自动开火，测试输入控制走位。联机实战使用两个本地进程，提前安排母舰入场。

精英回放在最后一次统计后先停战场，再等声音播完。这样混音收尾时主炮不会继续开火。计时和射击次数都取停战前的数值。

```bash
godot --headless --path . res://tests/combat_balance_probe.tscn
for mode in early mid parallel late plain; do
  godot --headless --fixed-fps 60 --path . res://tests/elite_pace_probe.tscn -- "$mode" || exit 1
done
godot --headless --path . res://tests/curve_probe.tscn
godot --headless --path . res://tests/wave_probe.tscn
godot --path . --windowed --fixed-fps 30 --audio-driver Dummy --write-movie /tmp/flight.avi res://tests/flight_replay.tscn
godot --path . --windowed --fixed-fps 30 --audio-driver Dummy --write-movie /tmp/beam.avi res://tests/flight_replay.tscn -- beam
bash tests/run_probe.sh 22671 pickup-tablet-host
bash tests/run_probe.sh 22672 pickup-tablet-client
bash tests/run_probe.sh 22512 fusion-live
```

第二段回放让飞机在母舰正下方等待光束，读到连续接触达到 0.18 秒后发出闪避输入，随后投放两枚炸弹。查看日志里的 `core_seconds` 和 `escaped`，并核对画面中的护盾与本体变化。两种平板布局都要验证过期强化不归房主，以及两位机师先后拾取炸弹时各结算一次。
