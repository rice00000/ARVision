package edu.mit.arvision.cast;

import android.app.Activity;
import android.content.Intent;
import android.media.projection.MediaProjectionManager;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/** One user-approved projection per session. No permission tokens survive a stop. */
public final class QuestCast extends GodotPlugin {
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final byte[] EMPTY = new byte[0];
    private static int sequence;
    static volatile Session current;

    static final class Session {
        final int id = 0x5100 + (++sequence & 0xfff);
        volatile String state = "pending";
        volatile byte[] jpeg = EMPTY;
        volatile long lastPoll = SystemClock.elapsedRealtime();
        volatile long lastImage;
        volatile CastService service;

        boolean active() {
            return this == current && ("pending".equals(state) || "live".equals(state));
        }

        synchronized void publish(byte[] frame, long timestamp) {
            if (!active()) return;
            jpeg = frame;
            lastImage = timestamp;
            state = "live";
        }

        synchronized void finish(String reason) {
            if (!active()) return;
            state = reason;
            jpeg = EMPTY;
            if (service != null) service.stopSelf();
        }

        // Runs even when the Godot render loop has been suspended.
        void watch() {
            if (!active()) return;
            long now = SystemClock.elapsedRealtime();
            if (now - lastPoll > (service == null ? 90000 : 15000)) {
                finish("stopped");
            } else if (service != null && now - lastImage > 15000) {
                finish("error");
            } else {
                MAIN.postDelayed(this::watch, 1000);
            }
        }
    }

    public QuestCast(Godot godot) { super(godot); }

    @Override public String getPluginName() { return "QuestCast"; }

    @UsedByGodot public String startCast() {
        Session old = current;
        if (old != null && old.active()) return old.state;
        Session session = new Session();
        current = session;
        MAIN.post(() -> {
            if (!session.active()) return;
            try {
                Activity activity = getActivity();
                MediaProjectionManager manager = activity.getSystemService(MediaProjectionManager.class);
                activity.startActivityForResult(manager.createScreenCaptureIntent(), session.id);
                session.watch();
            } catch (RuntimeException error) {
                Log.e("QuestCast", "Cannot request screen sharing", error);
                session.finish("error");
            }
        });
        return "pending";
    }

    @Override public void onMainActivityResult(int request, int result, Intent data) {
        Session session = current;
        if (session == null || session.id != request || !session.active()) return;
        if (result != Activity.RESULT_OK || data == null) {
            session.finish("denied");
            return;
        }
        try {
            Activity activity = getActivity();
            session.lastPoll = SystemClock.elapsedRealtime();
            activity.startForegroundService(new Intent(activity, CastService.class)
                    .putExtra("session", request).putExtra("permission", data));
        } catch (RuntimeException error) {
            Log.e("QuestCast", "Cannot start projection service", error);
            session.finish("error");
        }
    }

    @UsedByGodot public String castStatus() {
        Session session = current;
        return session == null ? "stopped" : session.state;
    }

    @UsedByGodot public byte[] castFrame() {
        Session session = current;
        if (session == null || !session.active()) return EMPTY;
        long now = SystemClock.elapsedRealtime();
        session.lastPoll = now;
        return now - session.lastImage < 1500 ? session.jpeg : EMPTY;
    }

    @UsedByGodot public void stopCast() {
        Session session = current;
        // Invalidate synchronously so another viewer cannot reuse a grant.
        if (session != null) session.finish("stopped");
    }

    @Override public void onMainDestroy() { stopCast(); }
}
