package app.orbit.browser;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.view.View;

/** Draws Orbit's planet/ring/moon mark with a slowly orbiting moon. */
final class OrbitLogoView extends View {
    private static final int MIST = 0xFFE8EBFF;
    private static final int RING = 0xFF7C8CFF;
    private static final int SUN = 0xFFFFB347;

    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF bounds = new RectF();
    private float angle;
    private ValueAnimator animator;

    OrbitLogoView(Context context) {
        super(context);
        setWillNotDraw(false);
    }

    @Override protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        animator = ValueAnimator.ofFloat(0f, 360f);
        animator.setDuration(7000);
        animator.setRepeatCount(ValueAnimator.INFINITE);
        animator.addUpdateListener(animation -> {
            angle = (float) animation.getAnimatedValue();
            invalidate();
        });
        animator.start();
    }

    @Override protected void onDetachedFromWindow() {
        if (animator != null) animator.cancel();
        super.onDetachedFromWindow();
    }

    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float size = Math.min(getWidth(), getHeight());
        if (size <= 0) return;
        float scale = size / 128f;
        float cx = getWidth() / 2f;
        float cy = getHeight() / 2f;

        paint.setStyle(Paint.Style.STROKE);
        paint.setStrokeWidth(8 * scale);
        paint.setColor(MIST);
        canvas.drawCircle(cx, cy, 29 * scale, paint);

        paint.setColor(RING);
        paint.setStrokeWidth(8 * scale);
        canvas.save();
        canvas.rotate(-38, cx, cy);
        bounds.set(cx - 53 * scale, cy - 19 * scale, cx + 53 * scale, cy + 19 * scale);
        canvas.drawOval(bounds, paint);
        canvas.restore();

        double radians = Math.toRadians(angle);
        double ex = 53 * Math.cos(radians);
        double ey = 19 * Math.sin(radians);
        double rotated = Math.toRadians(-38);
        float mx = (float) (cx + (ex * Math.cos(rotated) - ey * Math.sin(rotated)) * scale);
        float my = (float) (cy + (ex * Math.sin(rotated) + ey * Math.cos(rotated)) * scale);
        paint.setStyle(Paint.Style.FILL);
        paint.setColor(SUN);
        canvas.drawCircle(mx, my, 7.5f * scale, paint);
    }
}
