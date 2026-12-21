package org.inkcommons.inputs;

import android.app.Activity;
import android.os.Bundle;
import android.provider.Settings;
import android.content.Intent;
import android.text.InputType;
import android.view.inputmethod.InputMethodManager;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Local test fields: no entered text is persisted or sent. */
public final class TestActivity extends Activity {
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        int padding = (int) (16 * getResources().getDisplayMetrics().density);
        layout.setPadding(padding, padding, padding, padding);
        TextView info = new TextView(this);
        info.setText("Experimental handwriting keyboard. Enable it in system settings, then choose it. Type in the test field below. The model is downloaded from InkCommons and Hugging Face; ink is processed on-device. Ink and text are not saved; preferences stay on this device.");
        layout.addView(info);
        Button settings = new Button(this);
        settings.setText("Open keyboard settings");
        settings.setOnClickListener(v -> startActivity(new Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)));
        layout.addView(settings);
        Button choose = new Button(this);
        choose.setText("Choose keyboard");
        choose.setOnClickListener(v -> ((InputMethodManager) getSystemService(INPUT_METHOD_SERVICE)).showInputMethodPicker());
        layout.addView(choose);
        EditText test = new EditText(this);
        test.setHint("Test text (not saved)");
        test.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        test.setSaveEnabled(false);
        layout.addView(test);
        EditText password = new EditText(this);
        password.setHint("Password-field test (not saved)");
        password.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        password.setSaveEnabled(false);
        layout.addView(password);
        setContentView(layout);
    }
}
