extends RefCounted
## 战机就绪后、首波到来前一起加载，避免分别读场景和它引用的脚本时互相等待。
const ENEMY := preload("res://scenes/entities/enemy.tscn")
const POWERUP := preload("res://scenes/entities/powerup.tscn")
const ELITE := preload("res://scenes/entities/elite.tscn")
const BOSS := preload("res://scenes/entities/boss.tscn")
const BEAM := preload("res://scripts/battle/enemies/boss/boss_ultimate_laser_visual.gd")
