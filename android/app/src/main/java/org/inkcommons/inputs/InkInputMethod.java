package org.inkcommons.inputs;

import android.inputmethodservice.InputMethodService;
import android.graphics.Color;
import android.content.res.Configuration;
import android.icu.text.BreakIterator;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.text.InputType;
import android.view.View;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;
import org.json.JSONTokener;
import org.json.JSONObject;
import java.io.IOException;
import java.util.Locale;

/** Experimental local input view. No JavaScript bridge is exposed. */
public final class InkInputMethod extends InputMethodService {
    private static final String ORIGIN = "inputs.inkcommons.invalid";
    private WebView web;
    private View sensitivePanel;
    private int generation;
    private int insertSerial;
    private boolean inserting;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private boolean sensitive;

    @Override public boolean onEvaluateFullscreenMode() { return false; }

    @Override public View onCreateInputView() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.rgb(23, 25, 27));
        LinearLayout fallback = new LinearLayout(this);
        fallback.setOrientation(LinearLayout.VERTICAL);
        int fallbackPadding = (int) (12 * getResources().getDisplayMetrics().density);
        fallback.setPadding(fallbackPadding, fallbackPadding, fallbackPadding, fallbackPadding);
        TextView fallbackText = new TextView(this);
        fallbackText.setTextColor(Color.WHITE);
        fallbackText.setText("Use another keyboard for password fields.");
        fallback.addView(fallbackText);
        Button chooseKeyboard = new Button(this);
        chooseKeyboard.setText("Choose another keyboard");
        chooseKeyboard.setOnClickListener(v -> showKeyboardPicker());
        fallback.addView(chooseKeyboard);
        sensitivePanel = fallback;
        root.addView(fallback, new LinearLayout.LayoutParams(-1, (int) (150 * getResources().getDisplayMetrics().density)));
        web = new WebView(this);
        WebSettings settings = web.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setDomStorageEnabled(true); // The local page stores preferences, not ink.
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                if (request.isForMainFrame() && request.hasGesture() && "https".equals(request.getUrl().getScheme())
                        && ORIGIN.equals(request.getUrl().getHost())) {
                    if ("/__insert".equals(request.getUrl().getPath())) insertText();
                    else if ("/__switch".equals(request.getUrl().getPath())) showKeyboardPicker();
                    else if ("/__backspace".equals(request.getUrl().getPath())) deletePrevious();
                    else if ("/__space".equals(request.getUrl().getPath())) insertSpace();
                }
                return true;
            }
            @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                if (!ORIGIN.equals(request.getUrl().getHost())) return null;
                String path = request.getUrl().getPath();
                if (path == null) return new WebResourceResponse("text/plain", "UTF-8", null);
                String name = path.equals("/") ? "index.html" : path.substring(1);
                if (!name.equals("index.html") && !name.equals("style.css") && !name.equals("main.js") && !name.equals("worker.js"))
                    return new WebResourceResponse("text/plain", "UTF-8", null);
                String mime = name.endsWith(".html") ? "text/html" : name.endsWith(".css") ? "text/css" : "text/javascript";
                try { return new WebResourceResponse(mime, "UTF-8", getAssets().open(name)); }
                catch (IOException e) { return new WebResourceResponse("text/plain", "UTF-8", null); }
            }
            @Override public void onPageFinished(WebView view, String url) {
                view.evaluateJavascript("document.querySelector('#text').readOnly=true;", null);
            }
        });
        boolean landscape = getResources().getConfiguration().orientation == Configuration.ORIENTATION_LANDSCAPE;
        web.loadUrl("https://" + ORIGIN + (landscape ? "/?ime=landscape" : "/?ime=1"));
        root.addView(web, new LinearLayout.LayoutParams(-1, (int) ((landscape ? 235 : 360) * getResources().getDisplayMetrics().density)));
        updateField();
        return root;
    }
    @Override public void onStartInput(EditorInfo info, boolean restarting) {
        super.onStartInput(info, restarting);
        generation++;
        inserting = false;
        insertSerial++;
        if (web != null) web.setEnabled(true);
        int variation = info.inputType & (InputType.TYPE_MASK_CLASS | InputType.TYPE_MASK_VARIATION);
        sensitive = variation == (InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD)
            || variation == (InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD)
            || variation == (InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD)
            || variation == (InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_VARIATION_PASSWORD);
        updateField();
        if (!restarting && web != null) web.evaluateJavascript("document.querySelector('#clear').click(); document.querySelector('#text').value='';", null);
    }
    private void updateField() {
        if (web == null) return;
        web.setVisibility(sensitive ? View.GONE : View.VISIBLE);
        if (sensitivePanel != null) sensitivePanel.setVisibility(sensitive ? View.VISIBLE : View.GONE);
    }
    private void showKeyboardPicker() {
        ((InputMethodManager) getSystemService(INPUT_METHOD_SERVICE)).showInputMethodPicker();
    }
    private void insertSpace() {
        InputConnection connection = getCurrentInputConnection();
        if (sensitive || connection == null) return;
        if (inserting) { inserting = false; insertSerial++; if (web != null) web.setEnabled(true); updateField(); }
        if (!connection.commitText(" ", 1)) Toast.makeText(this, "Could not insert space", Toast.LENGTH_SHORT).show();
    }
    private void deletePrevious() {
        InputConnection connection = getCurrentInputConnection();
        if (sensitive || connection == null) return;
        if (inserting) { inserting = false; insertSerial++; if (web != null) web.setEnabled(true); updateField(); }
        connection.beginBatchEdit();
        try {
            CharSequence selection = connection.getSelectedText(0);
            if (selection != null && selection.length() > 0) {
                connection.commitText("", 1);
                return;
            }
            CharSequence before = connection.getTextBeforeCursor(128, 0);
            if (before == null || before.length() == 0) return;
            String text = before.toString();
            BreakIterator boundaries = BreakIterator.getCharacterInstance(Locale.ROOT);
            boundaries.setText(text);
            int previous = boundaries.preceding(text.length());
            if (previous != BreakIterator.DONE) connection.deleteSurroundingText(text.length() - previous, 0);
        } finally {
            connection.endBatchEdit();
        }
    }
    private void insertText() {
        final InputConnection connection = getCurrentInputConnection();
        final int requestGeneration = generation;
        if (inserting || sensitive || connection == null || web == null) return;
        inserting = true;
        int serial = ++insertSerial;
        web.setEnabled(false);
        pollInsert(connection, web, requestGeneration, serial, -1, SystemClock.uptimeMillis() + 30000);
    }
    private void finishInsert(int requestGeneration, int serial, String status) {
        if (requestGeneration != generation || serial != insertSerial) return;
        inserting = false;
        if (web != null) web.setEnabled(true);
        if (!status.equals("Inserted")) Toast.makeText(this, status, Toast.LENGTH_SHORT).show();
    }
    private void pollInsert(InputConnection connection, WebView target, int requestGeneration, int serial, long expectedRevision, long deadline) {
        if (requestGeneration != generation || serial != insertSerial || target != web || sensitive) return;
        if (connection != getCurrentInputConnection()) { finishInsert(requestGeneration, serial, "Input changed"); return; }
        if (SystemClock.uptimeMillis() > deadline) { finishInsert(requestGeneration, serial, "Reading timed out"); return; }
        target.evaluateJavascript("window.inkcommonsInsertState ? window.inkcommonsInsertState() : null", json -> {
            if (requestGeneration != generation || serial != insertSerial || target != web || sensitive) return;
            if (connection != getCurrentInputConnection()) { finishInsert(requestGeneration, serial, "Input changed"); return; }
            try {
                Object decoded = new JSONTokener(json).nextValue();
                if (!(decoded instanceof JSONObject)) { finishInsert(requestGeneration, serial, "Not ready"); return; }
                JSONObject state = (JSONObject) decoded;
                long currentRevision = state.getLong("revision");
                if (expectedRevision != -1 && expectedRevision != currentRevision) {
                    finishInsert(requestGeneration, serial, "Ink changed; choose again");
                    return;
                }
                String kind = state.getString("state");
                if (kind.equals("pending")) {
                    handler.postDelayed(() -> pollInsert(connection, target, requestGeneration, serial, currentRevision, deadline), 150);
                } else if (kind.equals("ready")) {
                    String result = state.optString("text", "");
                    if (result.isEmpty()) { finishInsert(requestGeneration, serial, "No reading found"); return; }
                    if (state.optBoolean("appendSpace", false)) {
                        CharSequence selection = connection.getSelectedText(0);
                        CharSequence after = connection.getTextAfterCursor(1, 0);
                        if ((selection == null || selection.length() == 0) && after != null && after.length() == 0) result += " ";
                    }
                    if (!connection.commitText(result, 1)) { finishInsert(requestGeneration, serial, "Could not insert text"); return; }
                    target.evaluateJavascript("document.querySelector('#clear').click(); document.querySelector('#text').value='';", ignored -> finishInsert(requestGeneration, serial, "Inserted"));
                } else if (kind.equals("drawing")) finishInsert(requestGeneration, serial, "Finish writing first");
                else if (kind.equals("empty")) finishInsert(requestGeneration, serial, "Write something first");
                else if (kind.equals("error")) finishInsert(requestGeneration, serial, "Recognition failed; retry");
                else finishInsert(requestGeneration, serial, "Model not ready");
            } catch (Exception e) { finishInsert(requestGeneration, serial, "Could not read result"); }
        });
    }
    @Override public void onFinishInput() { generation++; insertSerial++; inserting = false; if (web != null) web.setEnabled(true); super.onFinishInput(); }
    @Override public void onDestroy() { if (web != null) { web.destroy(); web = null; } super.onDestroy(); }
}
