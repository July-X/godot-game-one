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
