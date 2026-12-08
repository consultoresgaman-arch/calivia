package com.calivia.app;

import android.content.Context;
import android.media.AudioAttributes;
import android.os.Build;
import android.os.VibrationAttributes;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.os.VibratorManager;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

// Latido del anclaje ("pon los dedos aquí"), hecho del lado nativo.
//
// El plugin genérico de Haptics vibra sin decir para qué (uso "desconocido"),
// y desde Android 13 el sistema puede silenciar esas vibraciones según los
// ajustes de vibración táctil del teléfono: en un Motorola con Android 16 el
// anclaje no vibraba nada. Acá la vibración se marca como de contenido
// (USAGE_MEDIA), con amplitud máxima, y el patrón se repite en el propio
// motor de vibración en vez de dispararse golpe a golpe con timers de JS.
@CapacitorPlugin(name = "GroundingVibration")
public class GroundingVibrationPlugin extends Plugin {

    // lub, pausa, dub, descanso: ciclo de 950 ms (~63 latidos por minuto), igual
    // al latido sonoro de useHeartbeatSound para que vibración y sonido calcen.
    private static final long[] TIMINGS = { 0, 110, 110, 140, 590 };
    private static final int[] AMPLITUDES = { 0, 255, 0, 200, 0 };

    private Vibrator vibrator() {
        Context ctx = getContext();
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            VibratorManager vm = (VibratorManager) ctx.getSystemService(Context.VIBRATOR_MANAGER_SERVICE);
            return vm != null ? vm.getDefaultVibrator() : null;
        }
        return (Vibrator) ctx.getSystemService(Context.VIBRATOR_SERVICE);
    }

    @PluginMethod
    public void isAvailable(PluginCall call) {
        Vibrator v = vibrator();
        JSObject ret = new JSObject();
        ret.put("available", v != null && v.hasVibrator());
        call.resolve(ret);
    }

    @PluginMethod
    public void start(PluginCall call) {
        Vibrator v = vibrator();
        if (v == null || !v.hasVibrator()) {
            call.reject("no-vibrator");
            return;
        }
        try {
            v.cancel();
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                VibrationEffect effect = v.hasAmplitudeControl()
                    ? VibrationEffect.createWaveform(TIMINGS, AMPLITUDES, 0)
                    : VibrationEffect.createWaveform(TIMINGS, 0);
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    v.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_MEDIA));
                } else {
                    AudioAttributes attrs = new AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build();
                    v.vibrate(effect, attrs);
                }
            } else {
                v.vibrate(TIMINGS, 0);
            }
            call.resolve();
        } catch (Exception e) {
            call.reject("vibrate-failed", e);
        }
    }

    @PluginMethod
    public void stop(PluginCall call) {
        Vibrator v = vibrator();
        if (v != null) v.cancel();
        call.resolve();
    }

    @Override
    protected void handleOnPause() {
        // Si la persona sale de la app con el dedo puesto, no seguir vibrando.
        Vibrator v = vibrator();
        if (v != null) v.cancel();
        super.handleOnPause();
    }
}
