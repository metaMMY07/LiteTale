package opensource.wild

import android.net.Uri
import android.net.ConnectivityManager
import android.os.*
import android.view.*
import android.webkit.CookieManager
import android.webkit.WebSettings
import androidx.annotation.NonNull
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import dev.flutter.packages.file_selector_android.FileSelectorAndroidPlugin
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.newSingleThreadContext
import kotlinx.coroutines.sync.Mutex
import kotlin.coroutines.EmptyCoroutineContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.nio.file.Files
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

class MainActivity : FlutterFragmentActivity() {

    private val scope = CoroutineScope(EmptyCoroutineContext)
    private val uiThreadHandler = Handler(Looper.getMainLooper())
    private var epubArtwork: EpubArtworkChannel? = null
    private var epubPages: EpubPageChannel? = null
    private var readerImages: ReaderImageChannel? = null
    private var readerSpeech: ReaderSpeechChannel? = null
    
    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Android-only --no-pub builds can retain an older generated registrant
        // when desktop symlinks are unavailable. Never register the picker twice.
        if (!flutterEngine.plugins.has(FileSelectorAndroidPlugin::class.java)) {
            flutterEngine.plugins.add(FileSelectorAndroidPlugin())
        }

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "litetale/ptq_curl",
            PTQPageCurlPlatformViewFactory(flutterEngine.dartExecutor.binaryMessenger),
        )
        LauncherIconChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        SettingsDocumentChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        epubArtwork = EpubArtworkChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        epubPages = EpubPageChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        readerImages = ReaderImageChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        readerSpeech = ReaderSpeechChannel(this, flutterEngine.dartExecutor.binaryMessenger)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "litetale/window_insets")
            .setMethodCallHandler { call, result ->
                if (call.method == "stableTopInset") {
                    val insets = ViewCompat.getRootWindowInsets(window.decorView)
                    val types = WindowInsetsCompat.Type.statusBars() or WindowInsetsCompat.Type.displayCutout()
                    result.success(insets?.getInsetsIgnoringVisibility(types)?.top)
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "litetale/web_session")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "flushCookies" -> {
                        // flush() performs disk I/O. Keep it off the UI thread and
                        // acknowledge persistence before Flutter saves login state.
                        scope.launch {
                            try {
                                CookieManager.getInstance().flush()
                                uiThreadHandler.post { result.success(null) }
                            } catch (_: Exception) {
                                uiThreadHandler.post {
                                    result.error("web_session_save_failed", "无法保存网页会话，请重试。", null)
                                }
                            }
                        }
                    }
                    "captureScopedSession" -> {
                        val rawOrigins = (call.argument<List<*>>("origins") ?: emptyList<Any?>())
                        val scopedOrigins = linkedMapOf<String, Uri>()
                        for (item in rawOrigins) {
                            val parsed = Uri.parse(item?.toString() ?: continue)
                            val scheme = parsed.scheme?.lowercase() ?: continue
                            if (scheme != "http" && scheme != "https") continue
                            val host = parsed.host?.lowercase() ?: continue
                            if (host.isEmpty() || !parsed.userInfo.isNullOrEmpty()) continue
                            val port = parsed.port
                            val explicitPort = if (port != -1 && ((scheme == "http" && port != 80) || (scheme == "https" && port != 443))) ":$port" else ""
                            val originKey = "$scheme://$host$explicitPort"
                            scopedOrigins.putIfAbsent(originKey, parsed)
                        }
                        if (scopedOrigins.isEmpty()) {
                            result.error("web_session_scope_denied", "缺少合法的来源域，已拒绝读取会话。", null)
                            return@setMethodCallHandler
                        }
                        val providedUa = call.argument<String>("userAgent")?.trim().orEmpty()
                        val target = call.argument<String>("target")?.let { Uri.parse(it) }
                        val resolvedUa = if (providedUa.isNotEmpty()) {
                            providedUa
                        } else {
                            try {
                                WebSettings.getDefaultUserAgent(this@MainActivity) ?: ""
                            } catch (_: Exception) {
                                ""
                            }
                        }
                        if (resolvedUa.isEmpty()) {
                            result.error("web_session_unavailable", "无法获取浏览器 User-Agent。", null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            try {
                                val manager = CookieManager.getInstance()
                                manager.flush()
                                val cookiesByOrigin = linkedMapOf<String, List<Map<String, Any?>>>()
                                for ((originKey, originUri) in scopedOrigins) {
                                    val host = originUri.host?.lowercase() ?: continue
                                    val secure = originUri.scheme.equals("https", ignoreCase = true)
                                    fun effectivePort(uri: Uri): Int = if (uri.port != -1) uri.port
                                        else if (uri.scheme.equals("https", ignoreCase = true)) 443 else 80
                                    val captureUri = target?.takeIf {
                                        it.userInfo.isNullOrEmpty() &&
                                            it.scheme.equals(originUri.scheme, ignoreCase = true) &&
                                            it.host.equals(host, ignoreCase = true) &&
                                            effectivePort(it) == effectivePort(originUri)
                                    } ?: originUri
                                    // Query the original path so HttpOnly cookies scoped to
                                    // /api/... are available. Android exposes no attributes
                                    // here, so bind unknown paths to this exact request path.
                                    val header = manager.getCookie(captureUri.toString()).orEmpty()
                                    val parsedCookies = mutableListOf<Map<String, Any?>>()
                                    for (segment in header.split(';')) {
                                        val trimmed = segment.trim()
                                        if (trimmed.isEmpty()) continue
                                        val eq = trimmed.indexOf('=')
                                        if (eq <= 0) continue
                                        val name = trimmed.substring(0, eq).trim()
                                        if (name.isEmpty()) continue
                                        val value = trimmed.substring(eq + 1)
                                        parsedCookies.add(
                                            mapOf(
                                                "name" to name,
                                                "value" to value,
                                                "domain" to host,
                                                "path" to (captureUri.path?.takeIf { it.isNotEmpty() } ?: "/"),
                                                "secure" to secure,
                                                "httpOnly" to false
                                            )
                                        )
                                    }
                                    cookiesByOrigin[originKey] = parsedCookies
                                }
                                uiThreadHandler.post {
                                    result.success(
                                        mapOf(
                                            "userAgent" to resolvedUa,
                                            "cookiesByOrigin" to cookiesByOrigin
                                        )
                                    )
                                }
                            } catch (_: Exception) {
                                uiThreadHandler.post {
                                    result.error("web_session_capture_failed", "无法读取目标站点的网页会话，请重试。", null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "methods").setMethodCallHandler { call, result ->
            result.withCoroutine {
                when (call.method) {
                    "copySystemProxy" -> {
                        val proxy = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            (getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager).defaultProxy
                        } else null
                        val host = proxy?.host ?: System.getProperty("https.proxyHost")
                            ?: System.getProperty("http.proxyHost")
                        val port = proxy?.port ?: (System.getProperty("https.proxyPort")
                            ?: System.getProperty("http.proxyPort"))?.toIntOrNull()
                        result.success(if (host.isNullOrBlank() || port == null) null
                            else mapOf("host" to host, "port" to port))
                    }
                    "dataRoot" -> {
                        androidDataLocal()
                    }
                    "getKeepScreenOn" -> getKeepScreenOn()
                    "setKeepScreenOn" -> setKeepScreenOn(call.arguments as Boolean)
                    else -> {
                        null
                    }
                }
            }
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "volume_button")
            .setStreamHandler(volumeStreamHandler)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        readerSpeech?.dispose()
        readerSpeech = null
        readerImages?.dispose()
        readerImages = null
        epubArtwork?.dispose()
        epubArtwork = null
        epubPages?.dispose()
        epubPages = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        readerSpeech?.setForeground(true)
    }

    override fun onPause() {
        readerSpeech?.setForeground(false)
        super.onPause()
    }

    private fun MethodChannel.Result.withCoroutine(exec: () -> Any?) {
        scope.launch {
            try {
                val data = exec()
                uiThreadHandler.post {
                    when (data) {
                        null -> {
                            notImplemented()
                        }
                        is Unit -> {
                            success(null)
                        }
                        else -> {
                            success(data)
                        }
                    }
                }
            } catch (e: Exception) {
                uiThreadHandler.post {
                    error("", e.message, "")
                }
            }

        }
    }

    private fun androidDataLocal(): String {
        val localFile = File(filesDir.absolutePath, "data.local")
        if (localFile.exists()) {
            val path = String(FileInputStream(localFile).use { it.readBytes() })
            if (File(path).isDirectory) {
                return path
            }
        }
        return filesDir.absolutePath
    }

    private fun getKeepScreenOn() =
        WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON.and(window.attributes.flags) > 0

    private fun setKeepScreenOn(value: Boolean) =
        uiThreadHandler.post {
            if (value)
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            else
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }


// volume_buttons

    private var volumeEvents: EventChannel.EventSink? = null
    private val capturedVolumeKeys = mutableSetOf<Int>()

    private val volumeStreamHandler = object : EventChannel.StreamHandler {

        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            volumeEvents = events
        }

        override fun onCancel(arguments: Any?) {
            volumeEvents = null
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val keyCode = event.keyCode
        if (keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || keyCode == KeyEvent.KEYCODE_VOLUME_UP) {
            when (event.action) {
                KeyEvent.ACTION_DOWN -> {
                    if (event.repeatCount == 0) {
                        capturedVolumeKeys.remove(keyCode)
                        volumeEvents?.takeUnless { readerSpeech?.isSpeaking == true }?.let { sink ->
                            capturedVolumeKeys.add(keyCode)
                            sink.success(if (keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) "DOWN" else "UP")
                            return true
                        }
                    } else if (keyCode in capturedVolumeKeys) {
                        // One physical press turns one page. Android repeats a
                        // held key; do not skip several pages while it is held.
                        return true
                    }
                }
                KeyEvent.ACTION_UP -> {
                    // Pair the consumed down/up even if a modal or preference
                    // change cancelled the stream while the key was held.
                    if (capturedVolumeKeys.remove(keyCode)) return true
                }
            }
        }
        // No active reader subscription: preserve the system volume behavior,
        // including events dispatched to a focused native curl view.
        return super.dispatchKeyEvent(event)
    }

}
