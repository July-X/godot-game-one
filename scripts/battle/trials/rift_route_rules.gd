extends RefCounted
## Shared route descriptions and authored timing for the two post-draft waves.

const ORIGINAL := "原版航道 · 第二波换边"
const REMIX := "变奏航道 · 第二波同侧，纵列先发"
const DUAL_INTERCEPT := "裂隙变奏：双线截击"
const ESCORT := "救生舱掩护"
const Routes := preload("res://scripts/battle/trials/trial_routes.gd")
# 独立身份只用于大厅校验。普通合作与 06 保留原有字节，07 不会与旧版误开战。
const PAIRED := {
	Routes.DUAL: {"room": DUAL_INTERCEPT, "title": "双线截击", "tag": ":dual-intercept"},
	Routes.ESCORT: {"room": ESCORT, "title": ESCORT, "tag": ":escort"},
}
const REMIX_BUILD_HINT := "第二波同侧，纵列先发 · 中路可绕行"

static func description(remix: bool) -> String:
	return REMIX if remix else ORIGINAL
