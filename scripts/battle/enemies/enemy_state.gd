extends CharacterBody2D
## 战场和联机快照依赖这组数据。机身绘制与攻击逻辑等战机就绪后再加载。

signal enemy_died
signal transport_exited

const TRANSPORT_HP := 12
const TRANSPORT_SPEED := 300.0

@export var enemy_type: int = 0
@export var health: int = 2
@export var move_speed: float = 60.0
@export var shoot_cooldown: float = 2.0
@export var drop_chance: float = 0.20

## 章节主题的敌弹速度倍率（wave_director.gd CHAPTER_THEMES）。
##
## 为什么要做成字段而不是在 `_shoot_*` 里读全局：生成包必须带着它走，
## 否则联机两端弹幕速度不一致，擦弹和走位预案全部失效（见 main.gd `_rpc_spawn_enemy`）。
## 默认 1.0 = 原始三档速度，不受主题影响。
var bullet_speed_mult: float = 1.0
var ordinary_attack := false
var is_transport := false
## 双钳和回声分别占用剪翼与环卫的数值档位。
var is_sentry := false
var duo_shear := false
## 试飞可单独安排一轮定向齐射。机体耐久、炮口、预警与子弹沿用同一套实现。
var fixed_salvo := Vector2.ZERO
var defeated_by := -1

var entity_id: int = 0

var _is_network_ghost: bool = false

enum AttackPhase { FLIGHT, PREPARE, FOLLOW_THROUGH, RECOVER }

var attack_phase := AttackPhase.FLIGHT
var attack_stamp := 0
var attack_origin := Vector2.ZERO
var attack_heading := 0.0
var attack_angles := PackedFloat32Array()
var attack_first_count := 0
var attack_release := false

func get_entity_id() -> int:
	return entity_id
