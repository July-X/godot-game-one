extends RefCounted
## 两个入口共用脚本，顺序读取，避免并行初始化同一份资源。
const LOBBY := preload("res://scenes/ui/lobby.tscn")
const OUTPOST := preload("res://scenes/ui/outpost.tscn")
