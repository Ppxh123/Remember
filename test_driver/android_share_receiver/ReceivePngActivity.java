package io.github.ppxh123.remember.qareceiver;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.net.Uri;
import android.os.Bundle;
import android.util.Log;
import android.widget.TextView;
import java.io.InputStream;

public final class ReceivePngActivity extends Activity {
    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        TextView result = new TextView(this);
        result.setTextSize(24);
        result.setPadding(32, 96, 32, 32);
        setContentView(result);
        try {
            Intent intent = getIntent();
            if (!Intent.ACTION_SEND.equals(intent.getAction()) || !"image/png".equals(intent.getType())) {
                throw new IllegalArgumentException("Expected PNG ACTION_SEND");
            }
            Uri uri = intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri.class);
            if (uri == null || !"content".equals(uri.getScheme())) {
                throw new IllegalArgumentException("Expected a content URI");
            }
            try (InputStream input = getContentResolver().openInputStream(uri)) {
                Bitmap png = BitmapFactory.decodeStream(input);
                if (png == null || png.getWidth() != 64 || png.getHeight() != 64
                    || png.getPixel(32, 32) != 0xff6a82a2) {
                    throw new IllegalArgumentException("Fixture PNG did not match");
                }
                png.recycle();
            }
            result.setText("QA PNG received: 64 x 64");
            Log.i("RememberQaReceiver", "PASS: decoded 64x64 fixture from granted URI");
        } catch (Exception error) {
            result.setText("QA PNG receipt failed");
            Log.e("RememberQaReceiver", "FAIL: could not decode granted PNG", error);
        }
    }
}
