package com.godot.game.harmony

import android.content.Context
import android.os.Build
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.util.Log
import android.view.RoundedCorner
import android.view.WindowInsets
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.net.Inet4Address
import java.net.InetAddress

class HarmonyNearbyGamePlugin(godot: Godot) : GodotPlugin(godot) {

	companion object {
		private const val TAG = "HarmonyNearbyGame"
		private const val SERVICE_TYPE = "_spacebullet._tcp"
		private val STATUS_SIGNAL = SignalInfo("status", String::class.java, Int::class.javaObjectType)
		private val HOST_DISCOVERED_SIGNAL = SignalInfo(
			"host_discovered",
			String::class.java,
			String::class.java,
			Int::class.javaObjectType,
			Int::class.javaObjectType
		)
	}

	private val nsdManager: NsdManager? by lazy {
		activity?.getSystemService(Context.NSD_SERVICE) as? NsdManager
	}

	private var registrationListener: NsdManager.RegistrationListener? = null
	private var discoveryListener: NsdManager.DiscoveryListener? = null
	private var resolveListener: NsdManager.ResolveListener? = null
	private var multicastLock: WifiManager.MulticastLock? = null
	private var isResolving: Boolean = false
	private var discoveryGeneration: Int = 0

	override fun getPluginName(): String = "HarmonyNearbyGame"

	override fun getPluginSignals(): Set<SignalInfo> = setOf(
		STATUS_SIGNAL,
		HOST_DISCOVERED_SIGNAL
	)

	@UsedByGodot
	fun getDiscoveryGeneration(): Int = discoveryGeneration

	// The engine's immersive safe area accounts for cutouts, but omits gesture navigation.
	@UsedByGodot
	@Suppress("DEPRECATION")
	fun getWindowUiInsets(): IntArray {
		val insets = activity?.window?.decorView?.rootWindowInsets ?: return intArrayOf()
		val gestures = when {
			Build.VERSION.SDK_INT >= Build.VERSION_CODES.R ->
				insets.getInsets(WindowInsets.Type.systemGestures())
			Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> insets.systemGestureInsets
			else -> return intArrayOf()
		}
		val edges = intArrayOf(gestures.left, gestures.top, gestures.right, gestures.bottom)
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
			val topLeft = insets.getRoundedCorner(RoundedCorner.POSITION_TOP_LEFT)?.radius ?: 0
			val topRight = insets.getRoundedCorner(RoundedCorner.POSITION_TOP_RIGHT)?.radius ?: 0
			val bottomRight = insets.getRoundedCorner(RoundedCorner.POSITION_BOTTOM_RIGHT)?.radius ?: 0
			val bottomLeft = insets.getRoundedCorner(RoundedCorner.POSITION_BOTTOM_LEFT)?.radius ?: 0
			edges[0] = maxOf(edges[0], topLeft, bottomLeft)
			edges[1] = maxOf(edges[1], topLeft, topRight)
			edges[2] = maxOf(edges[2], topRight, bottomRight)
			edges[3] = maxOf(edges[3], bottomRight, bottomLeft)
		}
		return edges
	}

	@UsedByGodot
	fun publishNearbyGame(roomName: String, gamePort: Int) {
		try {
			startHostAdvertise(roomName, gamePort)
		} catch (t: Throwable) {
			Log.e(TAG, "publishNearbyGame fatal", t)
			emitStatus("发布房间异常：${t.javaClass.simpleName}")
		}
	}

	@UsedByGodot
	fun startHostAdvertise(roomName: String, gamePort: Int) {
		val generation = ++discoveryGeneration
		try {
		val manager = nsdManager
		if (manager == null) {
			emitStatus("NSD 不可用，无法发布房间")
			return
		}
		stopRegistration()
		val advertisedName = buildAdvertisedRoomName(roomName)
		val info = NsdServiceInfo().apply {
			serviceName = advertisedName
			serviceType = SERVICE_TYPE
			port = gamePort
		}
		registrationListener = object : NsdManager.RegistrationListener {
			override fun onServiceRegistered(serviceInfo: NsdServiceInfo) = dispatchNsdCallback(generation) {
				val publishedName = safeServiceName(serviceInfo.serviceName, advertisedName)
				emitStatus("房间已发布：$publishedName")
			}

			override fun onRegistrationFailed(serviceInfo: NsdServiceInfo, errorCode: Int) = dispatchNsdCallback(generation) {
				emitStatus("发布失败，错误码=$errorCode")
			}

			override fun onServiceUnregistered(serviceInfo: NsdServiceInfo) = dispatchNsdCallback(generation) {
				emitStatus("房间已取消发布")
			}

			override fun onUnregistrationFailed(serviceInfo: NsdServiceInfo, errorCode: Int) = dispatchNsdCallback(generation) {
				emitStatus("取消发布失败，错误码=$errorCode")
			}
		}
		try {
			manager.registerService(info, NsdManager.PROTOCOL_DNS_SD, registrationListener)
		} catch (e: Exception) {
			Log.e(TAG, "registerService failed", e)
			emitStatus("发布异常：${e.message}")
		}
		} catch (t: Throwable) {
			Log.e(TAG, "startHostAdvertise fatal", t)
			emitStatus("发布房间异常：${t.javaClass.simpleName}")
		}
	}

	@UsedByGodot
	fun findNearbyGame() {
		try {
			startScan()
		} catch (t: Throwable) {
			Log.e(TAG, "findNearbyGame fatal", t)
			emitStatus("扫描房间异常：${t.javaClass.simpleName}")
		}
	}

	@UsedByGodot
	fun startScan() {
		val generation = ++discoveryGeneration
		try {
		val manager = nsdManager
		if (manager == null) {
			emitStatus("NSD 不可用，无法扫描房间")
			return
		}
		stopDiscovery()
		stopResolve()

		acquireMulticastLock()
		resolveListener = object : NsdManager.ResolveListener {
			override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) = dispatchNsdCallback(generation) {
				Log.w(TAG, "resolve failed: $errorCode ${serviceInfo.serviceName}")
				isResolving = false
				emitStatus("解析失败：${safeServiceName(serviceInfo.serviceName, "UnknownRoom")}($errorCode)")
			}

			override fun onServiceResolved(serviceInfo: NsdServiceInfo) = dispatchNsdCallback(generation) {
				try {
					val host: InetAddress? = serviceInfo.host
					val ip = extractPreferredIp(host)
					val port = serviceInfo.port
					val roomName = safeServiceName(serviceInfo.serviceName, "HarmonyHost")
					if (ip.isBlank() || port <= 0) {
						emitStatus("解析到无效房间：$roomName（仅支持 IPv4）")
						return@dispatchNsdCallback
					}
					emitHostDiscovered(roomName, ip, port)
					emitStatus("发现房间：$roomName @ $ip:$port")
				} catch (e: Exception) {
					Log.e(TAG, "onServiceResolved crash-guard", e)
					emitStatus("解析房间异常：${e.message}")
				} finally {
					isResolving = false
				}
			}
		}

		discoveryListener = object : NsdManager.DiscoveryListener {
			override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) = dispatchNsdCallback(generation) {
				emitStatus("扫描启动失败，错误码=$errorCode")
				stopDiscovery()
			}

			// Stop failures are reported for a retired listener; don't stop the new scan.
			override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {
				Log.w(TAG, "stopServiceDiscovery failed: $errorCode")
			}

			override fun onDiscoveryStarted(serviceType: String) = dispatchNsdCallback(generation) {
				emitStatus("正在扫描附近房间… type=$serviceType")
			}

			override fun onDiscoveryStopped(serviceType: String) = dispatchNsdCallback(generation) {
				emitStatus("已停止扫描")
			}

			override fun onServiceFound(serviceInfo: NsdServiceInfo) = dispatchNsdCallback(generation) {
				try {
					val resolver = resolveListener
					if (resolver == null) {
						return@dispatchNsdCallback
					}
					if (!isTargetServiceType(serviceInfo.serviceType)) {
						Log.d(TAG, "ignore service: ${serviceInfo.serviceName}, type=${serviceInfo.serviceType}")
						return@dispatchNsdCallback
					}
					if (isResolving) {
						Log.d(TAG, "skip resolve while busy: ${serviceInfo.serviceName}")
						return@dispatchNsdCallback
					}
					val roomName = safeServiceName(serviceInfo.serviceName, "UnknownRoom")
					emitStatus("发现候选房间：$roomName")
					isResolving = true
					manager.resolveService(serviceInfo, resolver)
				} catch (e: Exception) {
					isResolving = false
					Log.w(TAG, "resolveService exception", e)
					emitStatus("解析候选房间异常：${e.javaClass.simpleName}: ${e.message}")
				} catch (t: Throwable) {
					isResolving = false
					Log.e(TAG, "resolveService fatal", t)
					emitStatus("解析候选房间致命异常：${t.javaClass.simpleName}")
				}
			}

			override fun onServiceLost(serviceInfo: NsdServiceInfo) = dispatchNsdCallback(generation) {
				emitStatus("房间离线：${safeServiceName(serviceInfo.serviceName, "UnknownRoom")}")
			}
		}

		try {
			manager.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, discoveryListener)
		} catch (e: Exception) {
			Log.e(TAG, "discoverServices failed", e)
			emitStatus("扫描异常：${e.message}")
		}
		} catch (t: Throwable) {
			Log.e(TAG, "startScan fatal", t)
			emitStatus("扫描房间异常：${t.javaClass.simpleName}")
		}
	}

	@UsedByGodot
	fun destroyNearbyGame() {
		try {
			stopAll()
		} catch (t: Throwable) {
			Log.e(TAG, "destroyNearbyGame fatal", t)
		}
	}

	@UsedByGodot
	fun stopAll() {
		discoveryGeneration++
		try {
			stopDiscovery()
			stopRegistration()
			stopResolve()
			releaseMulticastLock()
			emitStatus("已停止互联服务")
		} catch (t: Throwable) {
			Log.e(TAG, "stopAll fatal", t)
		}
	}

	// Check for an active listener first. Even looking up NSD requires INTERNET on
	// Android 15, and the Bluetooth-only build also runs this cleanup on lobby entry.
	private fun stopRegistration() {
		val listener = registrationListener ?: return
		try {
			nsdManager?.unregisterService(listener)
		} catch (e: Exception) {
			Log.w(TAG, "unregisterService failed", e)
		}
		registrationListener = null
	}

	private fun stopDiscovery() {
		val listener = discoveryListener ?: return
		try {
			nsdManager?.stopServiceDiscovery(listener)
		} catch (e: Exception) {
			Log.w(TAG, "stopServiceDiscovery failed", e)
		}
		discoveryListener = null
		releaseMulticastLock()
	}

	private fun stopResolve() {
		resolveListener = null
		isResolving = false
	}

	private fun emitStatus(message: String) {
		emitSignalSafely(STATUS_SIGNAL.name, message, discoveryGeneration)
	}

	private fun emitHostDiscovered(name: String, ip: String, port: Int) {
		emitSignalSafely(HOST_DISCOVERED_SIGNAL.name, name, ip, port, discoveryGeneration)
	}

	// NSD callbacks run off-thread. Check ownership on the same thread as start and stop.
	private fun dispatchNsdCallback(generation: Int, callback: () -> Unit) {
		runOnRenderThread {
			if (generation == discoveryGeneration) callback()
		}
	}

	private fun emitSignalSafely(signalName: String, vararg args: Any) {
		try {
			// Godot queues delivery again, so the bridge checks the generation on receipt.
			emitSignal(signalName, *args)
		} catch (t: Throwable) {
			Log.e(TAG, "emitSignal failed: $signalName", t)
		}
	}

	private fun normalizeServiceType(raw: String?): String {
		val base = raw
			?.substringBefore('&')
			?.trim()
			?.lowercase()
			?.trimEnd('.')
			.orEmpty()
		return base
			.replace("_tcp", "._tcp")
			.replace("_udp", "._udp")
	}

	private fun isTargetServiceType(raw: String?): Boolean {
		return normalizeServiceType(raw) == normalizeServiceType(SERVICE_TYPE)
	}

	private fun acquireMulticastLock() {
		val wifiManager = activity?.applicationContext?.getSystemService(Context.WIFI_SERVICE) as? WifiManager
		if (wifiManager == null) {
			emitStatus("Wi-Fi 管理器不可用，可能影响房间发现")
			return
		}
		if (multicastLock == null) {
			multicastLock = wifiManager.createMulticastLock("spacebullet_nsd_lock").apply {
				setReferenceCounted(true)
			}
		}
		try {
			if (multicastLock?.isHeld != true) {
				multicastLock?.acquire()
			}
		} catch (e: Exception) {
			Log.w(TAG, "acquireMulticastLock failed", e)
			emitStatus("获取组播锁失败：${e.message}")
		}
	}

	private fun releaseMulticastLock() {
		try {
			if (multicastLock?.isHeld == true) {
				multicastLock?.release()
			}
		} catch (_: Exception) {
		}
	}

	private fun safeServiceName(raw: String?, fallback: String): String {
		val value = raw?.trim().orEmpty()
		val normalized = if (value.isBlank() || value.equals("null", ignoreCase = true)) fallback else value
		return normalized.replace("(null)", "").replace("null", "").trim().ifBlank { fallback }
	}

	private fun buildAdvertisedRoomName(baseName: String): String {
		val base = safeServiceName(baseName, "Space")
			.replace("\\s+".toRegex(), "")
			.take(10)
			.ifBlank { "Space" }
		val vendor = (Build.MANUFACTURER ?: "").trim().replace("\\s+".toRegex(), "")
		val model = (Build.MODEL ?: "").trim().replace("\\s+".toRegex(), "")
		var hardware = when {
			model.isNotBlank() && !model.equals("unknown", true) -> model
			vendor.isNotBlank() -> vendor
			else -> "Device"
		}
		hardware = hardware.replace(Regex("[^A-Za-z0-9_-]"), "").take(8).ifBlank { "Device" }
		return "$base-$hardware"
	}

	private fun extractPreferredIp(host: InetAddress?): String {
		if (host == null) {
			return ""
		}
		if (host is Inet4Address) {
			return host.hostAddress.orEmpty()
		}
		val raw = host.hostAddress.orEmpty()
		if (raw.isBlank() || raw.contains(":")) {
			return ""
		}
		return raw.substringBefore('%')
	}
}
