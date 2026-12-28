extends RefCounted

## --fixed-fps 会加速场景时钟，Dummy 音频线程仍按真实时间释放尾音。
## 只用于回归结束后，让后台混音和主线程都有机会处理 stop 请求。
static func finish(tree: SceneTree) -> void:
	BGM.stop_bgm()
	SFX.stop_all()
	var deadline := Time.get_ticks_msec() + 120
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(3)
		await tree.process_frame

## 回放控件可能挂在当前战场下。由静态函数接管退出，战场离树后仍能等待尾音。
static func quit_after_scene(tree: SceneTree, status: int) -> void:
	# 场景离树后不能再有发往战场的远端调用。只影响即将退出的回放进程。
	tree.multiplayer_poll = false
	var scene := tree.current_scene
	if is_instance_valid(scene):
		# 检查可能在 physics_frame 信号中结束。此时战机尚未执行本帧自动开火。
		# 先停战场，交给引擎在帧尾一并移除节点与 current_scene 引用。
		scene.process_mode = Node.PROCESS_MODE_DISABLED
		scene.queue_free()
		await tree.process_frame
		await tree.process_frame
	await finish(tree)
	tree.quit(status)
