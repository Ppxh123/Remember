package io.github.ppxh123.remember.qareceiver;

import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.os.Bundle;
import android.util.Log;
import android.widget.TextView;

public final class ClipboardProbeActivity extends Activity {
    private TextView result;
    private boolean checked;

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        result = new TextView(this);
        result.setTextSize(24);
        result.setPadding(32, 96, 32, 32);
        setContentView(result);
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (!hasFocus || checked) return;
        checked = true;
        String expected = getIntent().getStringExtra("fixture");
        ClipboardManager clipboard = getSystemService(ClipboardManager.class);
        ClipData clip = clipboard.getPrimaryClip();
        CharSequence text = clip != null && clip.getItemCount() == 1
            ? clip.getItemAt(0).coerceToText(this)
            : null;
        boolean matches = expected != null && text != null && expected.contentEquals(text);
        boolean sensitive = clip != null && clip.getDescription().getExtras() != null
            && clip.getDescription().getExtras().getBoolean("android.content.extra.IS_SENSITIVE");
        String verdict = matches && sensitive ? "PASS" : "FAIL";
        String message = verdict + ": fixture match=" + matches + ", sensitive=" + sensitive;
        result.setText(message);
        Log.i("RememberQaClipboard", message);
    }
}
