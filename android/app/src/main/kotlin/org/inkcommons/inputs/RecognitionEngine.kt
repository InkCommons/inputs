package org.inkcommons.inputs

import android.os.Handler
import android.os.Looper
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.io.IOException

/** Internal WebAssembly adapter. No JavaScript interface is exposed to the page. */
internal class RecognitionEngine(
    private val web: WebView,
    private val onState: (Boolean, String?) -> Unit,
    private val onResult: (Int, List<String>?, Map<String, String>, String?) -> Unit,
    private val onLegacyPreferences: (JSONObject?) -> Unit,
) {
    companion object { private const val ORIGIN = "inputs.inkcommons.invalid" }
    private val handler = Handler(Looper.getMainLooper())
    private var running = false
    private var polling = false
    private var reportedReady = false
    private var reportedError: String? = null
    private var preferencesChecked = false
    var ready = false
        private set
    var busy = false
        private set

    init {
        web.settings.javaScriptEnabled = true
        web.settings.allowFileAccess = false
        web.settings.allowContentAccess = false
        // Read settings left by the previous WebView-based keyboard; no ink is stored here.
        web.settings.domStorageEnabled = true
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = true
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                if (request.url.host != ORIGIN) return null
                val name = request.url.path?.removePrefix("/") ?: return WebResourceResponse("text/plain", "UTF-8", null)
                if (name !in setOf("engine.html", "engine.js", "worker.js", "mixed-reading.mjs", "mathml-sanitize.mjs", "rulings.mjs")) return WebResourceResponse("text/plain", "UTF-8", null)
                val mime = if (name.endsWith(".html")) "text/html" else "text/javascript"
                return try { WebResourceResponse(mime, "UTF-8", web.context.assets.open(name)) }
                catch (_: IOException) { WebResourceResponse("text/plain", "UTF-8", null) }
            }
        }
        web.loadUrl("https://$ORIGIN/engine.html")
    }

    fun start() {
        if (running) return
        running = true
        handler.post(::poll)
    }

    fun stop() {
        running = false
        handler.removeCallbacksAndMessages(null)
    }

    fun submit(ink: JSONArray, revision: Int, outputType: String): Boolean {
        if (!ready || busy) return false
        busy = true
        web.evaluateJavascript("window.inkEngine && window.inkEngine.submit($ink, $revision, ${JSONObject.quote(outputType)})") { response ->
            if (response != "true") {
                busy = false
                onResult(revision, null, emptyMap(), "Recognition could not start")
            }
        }
        return true
    }

    fun papers(callback: (JSONArray?) -> Unit) {
        web.evaluateJavascript("window.inkEngine ? window.inkEngine.papers() : null") { json ->
            val papers = try { JSONTokener(json ?: "null").nextValue() as? JSONArray } catch (_: Exception) { null }
            callback(papers)
        }
    }

    fun paperGeometry(id: String, width: Int, height: Int, guideHeight: Int, callback: (JSONObject?) -> Unit) {
        val script = "window.inkEngine ? window.inkEngine.paperGeometry(${JSONObject.quote(id)}, $width, $height, $guideHeight) : null"
        web.evaluateJavascript(script) { json ->
            val geometry = try { JSONTokener(json ?: "null").nextValue() as? JSONObject } catch (_: Exception) { null }
            callback(geometry)
        }
    }

    private fun poll() {
        if (!running || polling) return
        polling = true
        web.evaluateJavascript("window.inkEngine ? window.inkEngine.poll() : null") { json ->
            polling = false
            if (!running) return@evaluateJavascript
            try {
                val state = JSONTokener(json ?: "null").nextValue() as? JSONObject
                if (state != null) {
                    if (!preferencesChecked) {
                        preferencesChecked = true
                        onLegacyPreferences(state.optJSONObject("legacyPreferences"))
                    }
                    ready = state.optBoolean("ready", false)
                    val error = state.optString("error", "").takeUnless { it.isEmpty() || it == "null" }
                    if (ready != reportedReady || error != reportedError) {
                        reportedReady = ready; reportedError = error; onState(ready, error)
                    }
                    val result = state.optJSONObject("result")
                    if (result != null) {
                        busy = false
                        val revision = result.getInt("revision")
                        if (result.optString("type") == "failure") onResult(revision, null, emptyMap(), result.optString("message", "Recognition failed"))
                        else {
                            val values = result.optJSONArray("candidates") ?: JSONArray()
                            val candidates = (0 until values.length()).mapNotNull { values.optString(it).takeIf(String::isNotEmpty) }.distinct().take(4)
                            val entries = result.optJSONArray("mathmls") ?: JSONArray()
                            val mathml = (0 until entries.length()).mapNotNull { i ->
                                val item = entries.optJSONObject(i) ?: return@mapNotNull null
                                val latex = item.optString("latex"); val markup = item.optString("mathml")
                                if (latex.isEmpty() || markup.isEmpty()) null else latex to markup
                            }.toMap()
                            onResult(revision, candidates, mathml, null)
                        }
                    }
                }
            } catch (_: Exception) {
                // The page can be unavailable briefly while the WebView starts.
            }
            handler.postDelayed(::poll, 200)
        }
    }
}
