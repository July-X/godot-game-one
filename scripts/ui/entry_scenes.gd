extends RefCounted
## 标题排版时只提交一次请求。两个入口共享的脚本按顺序读取。
const LOBBY := preload("res://scenes/ui/lobby.tscn")
const OUTPOST := preload("res://scenes/ui/outpost.tscn")
