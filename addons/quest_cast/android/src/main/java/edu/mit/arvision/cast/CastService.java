package edu.mit.arvision.cast;

import android.app.Activity;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.graphics.Bitmap;
import android.graphics.PixelFormat;
import android.hardware.display.DisplayManager;
import android.hardware.display.VirtualDisplay;
import android.media.Image;
import android.media.ImageReader;
import android.media.projection.MediaProjection;
import android.media.projection.MediaProjectionManager;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.IBinder;
import android.os.SystemClock;
import android.util.Log;
import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;

/** Horizon's compositor writes to the Surface. Only the latest silent frame lives in RAM. */
public final class CastService extends Service {
    private static final int WIDTH = 768, HEIGHT = 432;
    private static final String CHANNEL = "staff_cast";
    private QuestCast.Session session;
    private MediaProjection projection;
    private VirtualDisplay display;
    private ImageReader images;
    private HandlerThread worker;
    private Handler encoder;
    private Bitmap pixels;
    private ByteBuffer rows;
    private final ByteArrayOutputStream output = new ByteArrayOutputStream(65536);
    private final MediaProjection.Callback callback = new MediaProjection.Callback() {
        @Override public void onStop() { session.finish("stopped"); }
    };

    @Override public IBinder onBind(Intent intent) { return null; }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (session != null) return START_NOT_STICKY;
        QuestCast.Session next = QuestCast.current;
        if (next == null || intent == null || intent.getIntExtra("session", -1) != next.id) {
            stopSelf(startId);
            return START_NOT_STICKY;
        }
        session = next;
        session.service = this;
        if (!session.active()) {
            stopSelf(startId);
            return START_NOT_STICKY;
        }
        session.lastImage = SystemClock.elapsedRealtime();
        try {
            getSystemService(NotificationManager.class).createNotificationChannel(
                    new NotificationChannel(CHANNEL, "Staff preview", NotificationManager.IMPORTANCE_LOW));
            Notification note = new Notification.Builder(this, CHANNEL)
                    .setSmallIcon(android.R.drawable.ic_menu_view)
                    .setContentTitle("Sharing the headset view with ARVision staff")
                    .setOngoing(true).build();
            startForeground(731, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION);
            Intent grant = intent.getParcelableExtra("permission");
            projection = getSystemService(MediaProjectionManager.class)
                    .getMediaProjection(Activity.RESULT_OK, grant);
            projection.registerCallback(callback, new Handler(getMainLooper()));
            worker = new HandlerThread("ARVision preview", android.os.Process.THREAD_PRIORITY_BACKGROUND);
            worker.start();
            encoder = new Handler(worker.getLooper());
            images = ImageReader.newInstance(WIDTH, HEIGHT, PixelFormat.RGBA_8888, 3);
            images.setOnImageAvailableListener(this::encode, encoder);
            display = projection.createVirtualDisplay("ARVision staff", WIDTH, HEIGHT,
                    getResources().getDisplayMetrics().densityDpi, DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
                    images.getSurface(), null, null);
            if (display == null) session.finish("error");
        } catch (RuntimeException error) {
            Log.e("QuestCast", "Cannot create projection", error);
            session.finish("error");
        }
        return START_NOT_STICKY;
    }

    private void encode(ImageReader source) {
        try (Image image = source.acquireLatestImage()) {
            long now = SystemClock.elapsedRealtime();
            if (image == null || !session.active() || now - session.lastImage < 95
                    || now - session.lastPoll > 2500) return;
            Image.Plane plane = image.getPlanes()[0];
            int stride = plane.getRowStride();
            if (plane.getPixelStride() != 4) throw new IllegalStateException("Expected RGBA");
            if (pixels == null) pixels = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888);
            ByteBuffer buffer = plane.getBuffer();
            if (stride == WIDTH * 4) {
                pixels.copyPixelsFromBuffer(buffer);
            } else {
                // Row padding is device dependent and may be absent on the last row.
                if (rows == null) rows = ByteBuffer.allocate(WIDTH * HEIGHT * 4);
                rows.clear();
                for (int y = 0; y < HEIGHT; y++) {
                    buffer.limit(y * stride + WIDTH * 4).position(y * stride);
                    rows.put(buffer);
                }
                rows.flip();
                pixels.copyPixelsFromBuffer(rows);
            }
            pixels.setHasAlpha(false);
            output.reset();
            if (!pixels.compress(Bitmap.CompressFormat.JPEG, 76, output)) return;
            session.publish(output.toByteArray(), now);
        } catch (RuntimeException error) {
            if (session.active()) {
                Log.e("QuestCast", "Cannot read projection", error);
                new Handler(getMainLooper()).post(() -> session.finish("error"));
            }
        }
    }

    @Override public void onDestroy() {
        if (session != null) {
            session.service = null;
            session.finish("stopped");
        }
        if (display != null) display.release();
        if (projection != null) {
            projection.unregisterCallback(callback);
            projection.stop();
        }
        if (images != null) {
            images.setOnImageAvailableListener(null, null);
            encoder.post(images::close);
        }
        if (worker != null) worker.quitSafely();
        super.onDestroy();
    }
}
