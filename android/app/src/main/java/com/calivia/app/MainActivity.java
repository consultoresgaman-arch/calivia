package com.calivia.app;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(MicPermissionPlugin.class);
        registerPlugin(InstallSourcePlugin.class);
        registerPlugin(GroundingVibrationPlugin.class);
        super.onCreate(savedInstanceState);
    }
}
