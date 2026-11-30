// NEKinetikTheme.m — 动能竞速 (kinetik) 主题渲染
// 逐行对照 huajiaoshu520/NinebotDashX：
//   DashboardThemes.swift kinetik() (554-616 行) + RidePanel 助手 (103-260 行)
//   DashCanvas.swift (画布抽象) + TelemetryModels.swift (MotorPowerGauge)
// 只抄原代码的精确数值，不重新设计。
// v0.7.41：按 release IPA 实拍修正（GitHub main 的 kinetik() 与 release 版不同）：
//   ① 圆环加白色彗星动效（沿环 -123°~123° 来回扫，5 秒一周期）；外圈细弧按实拍提亮。
//   ② 底部改按实拍：纵向 G 值 / 定位 GPS ±精度 / 海拔 / 当前时间 / 峰值 G 值 /
//      圆环右下总 G 峰值；不再画车电/续航/实时功率/峰值功率（main 才有，release 没有）。
//   ③ “回收”改“制动”（实拍左下角是“制动”），量程 “2000 W” 不画。
#import "NEKinetikTheme.h"
#import <CoreText/CoreText.h>
#import <UIKit/UIKit.h>
#import <math.h>

#define NEK_DESIGN_W 848.0
#define NEK_DESIGN_H 480.0

// ---------- 颜色 ----------
static UIColor *NEK_rgb(uint32_t v) {
    return [UIColor colorWithRed:((v >> 16) & 255) / 255.0
                           green:((v >> 8) & 255) / 255.0
                            blue:(v & 255) / 255.0
                           alpha:1.0];
}

// ---------- 画布（DashCanvas）----------
typedef struct { CGContextRef ctx; } NEKCanvas;

static void NEK_fillRect(NEKCanvas *c, CGRect r, UIColor *color) {
    CGContextSetFillColorWithColor(c->ctx, color.CGColor);
    CGContextFillRect(c->ctx, r);
}

static void NEK_fillPath(NEKCanvas *c, CGPathRef path, UIColor *color) {
    CGContextSaveGState(c->ctx);
    CGContextAddPath(c->ctx, path);
    CGContextSetFillColorWithColor(c->ctx, color.CGColor);
    CGContextFillPath(c->ctx);
    CGContextRestoreGState(c->ctx);
}

static void NEK_strokePath(NEKCanvas *c, CGPathRef path, UIColor *color, CGFloat w) {
    CGContextSaveGState(c->ctx);
    CGContextAddPath(c->ctx, path);
    CGContextSetStrokeColorWithColor(c->ctx, color.CGColor);
    CGContextSetLineWidth(c->ctx, w);
    CGContextSetLineCap(c->ctx, kCGLineCapButt);
    CGContextStrokePath(c->ctx);
    CGContextRestoreGState(c->ctx);
}

// 角度约定与 Swift DashCanvas.arc 一致：0 = 12 点，顺时针；内部换算 (deg-90)。
static void NEK_arc(NEKCanvas *c, CGFloat cx, CGFloat cy, CGFloat r,
                    CGFloat a0, CGFloat a1, UIColor *color, CGFloat w) {
    CGContextSaveGState(c->ctx);
    CGContextSetStrokeColorWithColor(c->ctx, color.CGColor);
    CGContextSetLineWidth(c->ctx, w);
    CGContextSetLineCap(c->ctx, kCGLineCapButt);
    CGFloat s = (a0 - 90) * M_PI / 180.0;
    CGFloat e = (a1 - 90) * M_PI / 180.0;
    CGContextAddArc(c->ctx, cx, cy, r, s, e, 0);
    CGContextStrokePath(c->ctx);
    CGContextRestoreGState(c->ctx);
}

static void NEK_roundedRect(NEKCanvas *c, CGRect rect, CGFloat radius, UIColor *fill) {
    UIBezierPath *bp = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius];
    NEK_fillPath(c, bp.CGPath, fill);
}

static void NEK_roundedRectStroke(NEKCanvas *c, CGRect rect, CGFloat radius, UIColor *color, CGFloat w) {
    UIBezierPath *bp = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius];
    NEK_strokePath(c, bp.CGPath, color, w);
}

// ---------- RidePanel 助手 ----------
static CGPathRef NEK_makePath(const CGPoint *pts, int n, BOOL close) {
    CGMutablePathRef p = CGPathCreateMutable();
    if (n <= 0) return p;
    CGPathMoveToPoint(p, NULL, pts[0].x, pts[0].y);
    for (int i = 1; i < n; i++) CGPathAddLineToPoint(p, NULL, pts[i].x, pts[i].y);
    if (close) CGPathCloseSubpath(p);
    return p;
}

static CGPoint NEK_pos(CGFloat x, CGFloat y, CGFloat r, CGFloat deg) {
    CGFloat a = (deg - 90) * M_PI / 180.0;
    return CGPointMake(x + r * cos(a), y + r * sin(a));
}

// type()：按设计矩形缩放字形；斜体剪切 0.17；"—" 画横线；支持 glow 阴影。
// 与 Swift 版逐行对应（UIFont.systemFont(ofSize: height, weight:) + CTLine 量字形 + 缩放）。
static void NEK_type(NEKCanvas *c, NSString *text, CGFloat x, CGFloat y, CGFloat w, CGFloat h,
                     UIColor *color, NSTextAlignment align, BOOL italic, UIFontWeight weight, UIColor *glow) {
    if (w <= 0 || h <= 0 || text.length == 0) return;
    if ([text isEqualToString:@"—"]) {
        CGFloat ww = MIN(w, h * 1.05);
        CGFloat dx = 0;
        if (align == NSTextAlignmentRight) dx = w - ww;
        else if (align == NSTextAlignmentCenter) dx = (w - ww) / 2;
        NEK_roundedRect(c, CGRectMake(x + dx, y + h * 0.47, ww, MAX(1, h * 0.08)), 0, color);
        return;
    }
    UIFont *font = [UIFont systemFontOfSize:h weight:weight];
    NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: color };
    NSAttributedString *attrStr = [[NSAttributedString alloc] initWithString:text attributes:attrs];
    CTLineRef line = CTLineCreateWithAttributedString((CFAttributedStringRef)attrStr);
    CGRect ink = CTLineGetBoundsWithOptions(line, kCTLineBoundsUseGlyphPathBounds);
    if (ink.size.width <= 0 || ink.size.height <= 0) { CFRelease(line); return; }
    CGFloat shear = italic ? 0.17 : 0;
    CGAffineTransform shearT = CGAffineTransformMake(1, 0, shear, 1, 0, 0);
    CGRect bounds = CGRectApplyAffineTransform(ink, shearT);
    CGFloat scale = MIN(h / bounds.size.height, w / bounds.size.width);
    CGFloat rendered = bounds.size.width * scale;
    CGFloat left = x;
    if (align == NSTextAlignmentCenter) left = x + (w - rendered) / 2;
    else if (align == NSTextAlignmentRight) left = x + (w - rendered);
    CGContextRef ctx = c->ctx;
    CGContextSaveGState(ctx);
    if (glow) CGContextSetShadowWithColor(ctx, CGSizeZero, 9, glow.CGColor);
    CGContextTranslateCTM(ctx, left - CGRectGetMinX(bounds) * scale,
                          y + (h - ink.size.height * scale) / 2 + CGRectGetMaxY(ink) * scale);
    CGContextScaleCTM(ctx, scale, -scale);
    CGContextConcatCTM(ctx, shearT);
    CGContextSetTextMatrix(ctx, CGAffineTransformIdentity);
    CGContextSetTextPosition(ctx, 0, 0);
    CTLineDraw(line, ctx);
    CGContextRestoreGState(ctx);
    CFRelease(line);
}

static void NEK_rect(NEKCanvas *c, CGFloat x, CGFloat y, CGFloat w, CGFloat h, UIColor *color, CGFloat radius) {
    if (w <= 0 || h <= 0) return;
    NEK_roundedRect(c, CGRectMake(x, y, w, h), radius, color);
}

static void NEK_card(NEKCanvas *c, CGFloat x, CGFloat y, CGFloat w, CGFloat h,
                     UIColor *fill, UIColor *edge, CGFloat r) {
    CGRect frame = CGRectMake(x, y, w, h);
    NEK_roundedRect(c, frame, r, fill); // wallpaper 为 nil，alpha 为 1
    NEK_roundedRectStroke(c, frame, r, edge, 1.3);
}

static void NEK_stroke(NEKCanvas *c, const CGPoint *pts, int n, UIColor *color, CGFloat w) {
    CGPathRef p = NEK_makePath(pts, n, NO);
    NEK_strokePath(c, p, color, w);
    CGPathRelease(p);
}

static void NEK_gradient(NEKCanvas *c, CGPathRef shape, CGPoint start, CGPoint end, NSArray<UIColor *> *colors) {
    NSMutableArray *cgColors = [NSMutableArray array];
    for (UIColor *u in colors) [cgColors addObject:(id)u.CGColor];
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGGradientRef grad = CGGradientCreateWithColors(cs, (CFArrayRef)cgColors, NULL);
    CGColorSpaceRelease(cs);
    if (!grad) return;
    CGContextSaveGState(c->ctx);
    CGContextAddPath(c->ctx, shape);
    CGContextClip(c->ctx);
    CGContextDrawLinearGradient(c->ctx, grad, start, end,
        kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGContextRestoreGState(c->ctx);
    CGGradientRelease(grad);
}

static void NEK_dot(NEKCanvas *c, CGFloat x, CGFloat y, CGFloat r, UIColor *color) {
    NEK_rect(c, x - r, y - r, r * 2, r * 2, color, r);
}

// 速度数字：intensity>0 时叠加 magenta 扫光（与 Swift speedDigits 一致；
// kinetik 调用时 italic 默认为 NO，weight 为 .black）。
static void NEK_speedDigits(NEKCanvas *c, NSString *speed, CGFloat x, CGFloat y, CGFloat w, CGFloat h,
                            NSTextAlignment align, UIColor *accent, double intensity, double sweep) {
    if (intensity <= 0) {
        NEK_type(c, speed, x, y, w, h, [UIColor whiteColor], align, NO, UIFontWeightBlack, nil);
        return;
    }
    CGContextRef ctx = c->ctx;
    CGContextSaveGState(ctx);
    CGContextBeginTransparencyLayer(ctx, NULL);
    NEK_type(c, speed, x, y, w, h, [UIColor whiteColor], align, NO, UIFontWeightBlack, nil);
    CGContextSetBlendMode(ctx, kCGBlendModeSourceAtop);
    CGRect inkRect = CGRectMake(x - 1, y - 1, w + 2, h + 2);
    CGPathRef ink = CGPathCreateWithRect(inkRect, NULL);
    CGFloat center = x - 0.22 * w + w * 1.44 * sweep;
    NSArray *cols = @[[accent colorWithAlphaComponent:0.12 * intensity],
                      [accent colorWithAlphaComponent:0.77 * intensity],
                      [accent colorWithAlphaComponent:0.12 * intensity]];
    NEK_gradient(c, ink, CGPointMake(center - 0.24 * w, y), CGPointMake(center + 0.24 * w, y), cols);
    CGPathRelease(ink);
    CGContextEndTransparencyLayer(ctx);
    CGContextRestoreGState(ctx);
}

// 破纪录扫掠：kinetik 的 slot 是 (54,169,46,5)，magenta。
static void NEK_drawRecordSweep(NEKCanvas *c, double progress) {
    CGRect slot = CGRectMake(54, 169, 46, 5);
    UIColor *color = NEK_rgb(0xf13561);
    CGFloat alpha = MIN(1, MAX(0, (1 - progress) * 4));
    UIBezierPath *bp = [UIBezierPath bezierPathWithRoundedRect:slot cornerRadius:2];
    NEK_fillPath(c, bp.CGPath, [color colorWithAlphaComponent:0.30 * alpha]);
    CGFloat halfWidth = slot.size.width * 0.21;
    CGFloat x = CGRectGetMinX(slot) + (slot.size.width + halfWidth) * progress;
    NSArray *cols = @[[UIColor clearColor],
                      [color colorWithAlphaComponent:alpha],
                      [UIColor clearColor]];
    NEK_gradient(c, bp.CGPath,
                 CGPointMake(x - halfWidth, CGRectGetMidY(slot)),
                 CGPointMake(x + halfWidth, CGRectGetMidY(slot)), cols);
}

// ---------- MotorPowerGauge ----------
typedef NS_ENUM(NSInteger, NEKPowerLevel) {
    NEKPowerUnavailable, NEKPowerIdle, NEKPowerRecovery,
    NEKPowerEco, NEKPowerSport, NEKPowerBoost, NEKPowerMaximum
};

typedef struct {
    BOOL hasWatts;
    double watts;
    double outputScale;
    double recoveryScale;
    double output;    // 0-1
    double recovery;  // 0-1
    double hold;      // 0-1
    NEKPowerLevel level;
} NEKGauge;

static NEKGauge NEK_makeGauge(const NEKinetikSnapshot *s) {
    NEKGauge g;
    g.hasWatts = isfinite(s->vehiclePowerWatts);
    g.watts = g.hasWatts ? s->vehiclePowerWatts : 0;
    double current = g.hasWatts ? g.watts : 0;
    double held = MAX(0, s->heldOutputWatts);
    double peak = s->peakPowerWatts;
    g.outputScale = MAX(2000, ceil(MAX(MAX(current, held), peak) / 500.0) * 500.0);
    g.recoveryScale = MAX(600, ceil(MAX(-current, fabs(s->peakRegenWatts)) / 200.0) * 200.0);
    g.output = (current > 15) ? MIN(1, current / g.outputScale) : 0;
    g.recovery = (current < -15) ? MIN(1, -current / g.recoveryScale) : 0;
    g.hold = g.hasWatts ? MIN(1, held / g.outputScale) : 0;
    if (!g.hasWatts) g.level = NEKPowerUnavailable;
    else if (current < -15) g.level = NEKPowerRecovery;
    else if (current <= 15) g.level = NEKPowerIdle;
    else if (g.output < 0.30) g.level = NEKPowerEco;
    else if (g.output < 0.60) g.level = NEKPowerSport;
    else if (g.output < 0.85) g.level = NEKPowerBoost;
    else g.level = NEKPowerMaximum;
    return g;
}

// ---------- 航向字符串：与 Swift RidePanel.heading 一致 ----------
static NSString *NEK_headingString(const NEKinetikSnapshot *s) {
    if (!s->hasGPSFix && !s->isSimulated) return @"—";
    int d = (int)lround(s->headingDegrees) % 360;
    d = (d + 360) % 360;
    NSArray *names = @[@"N", @"NE", @"E", @"SE", @"S", @"SW", @"W", @"NW"];
    NSString *dir = names[((d + 22) / 45) % 8];
    return [NSString stringWithFormat:@"%@ %d°", dir, d];
}

// ---------- 当前时间 HH:MM（v0.7.41 实拍右下角“当前时间”；用 snapshot timestamp）----------
static NSString *NEK_clockString(CFAbsoluteTime t) {
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"HH:mm";
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    });
    NSDate *date = [NSDate dateWithTimeIntervalSinceReferenceDate:t];
    return [fmt stringFromDate:date];
}

// ---------- kinetik() 本体（逐行照抄 Swift 554-616 行；
//   v0.7.41 底部与圆环动效按 release IPA 实拍改，见文件头注释）----------
static void NEK_kinetik(NEKCanvas *c, const NEKinetikSnapshot *s, const NEKGauge *meter) {
    UIColor *pink = NEK_rgb(0xf23664);
    UIColor *inside = NEK_rgb(0x0d0b10);
    UIColor *muted = NEK_rgb(0xa7b4cb);
    UIColor *green = NEK_rgb(0x30e694);
    UIColor *magenta = NEK_rgb(0xf13561);
    UIColor *white = [UIColor whiteColor];

    NEK_fillRect(c, CGRectMake(0, 0, NEK_DESIGN_W, NEK_DESIGN_H), [UIColor blackColor]);

    static const CGPoint outerPts[16] = {
        {14,68},{28,54},{594,54},{608,68},{608,260},{622,274},{824,274},{838,288},
        {838,456},{824,470},{28,470},{14,456},{14,291},{5,273},{5,242},{14,226}
    };
    CGPathRef outer = NEK_makePath(outerPts, 16, YES);
    NEK_fillPath(c, outer, inside); // wallpaper 为 nil，alpha 为 1
    NEK_strokePath(c, outer, NEK_rgb(0x413744), 1.6);
    CGContextSaveGState(c->ctx);
    CGContextAddPath(c->ctx, outer);
    CGContextClip(c->ctx);
    UIColor *gridColor = [[UIColor whiteColor] colorWithAlphaComponent:0.045];
    for (int gx = 35; gx <= 838; gx += 36) {
        CGPoint pts[2] = {{gx, 54}, {gx, 471}};
        NEK_stroke(c, pts, 2, gridColor, 1);
    }
    for (int gy = 76; gy <= 470; gy += 36) {
        CGPoint pts[2] = {{13, gy}, {838, gy}};
        NEK_stroke(c, pts, 2, gridColor, 1);
    }
    CGContextRestoreGState(c->ctx);
    CGPathRelease(outer);

    NEK_dot(c, 58, 74, 4, white);
    NSString *source = s->isSimulated ? @"模拟骑行" : @"GPS 车速";
    NEK_type(c, source, 69, 69, 120, 11, muted, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
    NEK_type(c, @"K I N E T I K", 376, 69, 86, 11, muted, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
    NEK_dot(c, 468, 78, 2, pink);

    // 极速 / 均速
    {
        const char *labels[2] = {"极速", "均速"};
        double vals[2] = {s->maxSpeedKph, s->avgSpeedKph};
        for (int i = 0; i < 2; i++) {
            CGFloat x = 54 + i * 102;
            NEK_type(c, [NSString stringWithUTF8String:labels[i]], x, 106, 70, 12, muted, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
            NEK_type(c, [NSString stringWithFormat:@"%.0f", vals[i]], x, 133, 72, 27, white, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
            NEK_rect(c, x, 170, 46, 3, (i == 0 ? white : pink), 0);
        }
    }

    // 里程 / 航向
    {
        NSString *headingStr = NEK_headingString(s);
        NSString *vals[2] = {
            [NSString stringWithFormat:@"%.1f km", s->tripDistanceKm],
            headingStr
        };
        const char *labels[2] = {"里程", "航向"};
        for (int i = 0; i < 2; i++) {
            CGFloat y = 221 + i * 72;
            NEK_type(c, [NSString stringWithUTF8String:labels[i]], 54, y + 5, 40, 12, muted, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
            NEK_type(c, vals[i], 98, y, 150, 18, white, NSTextAlignmentRight, NO, UIFontWeightHeavy, nil);
            NEK_rect(c, 54, y + 29, 194, 3, NEK_rgb(0x343038), 0);
            double f;
            if (i == 0) f = MIN(1, MAX(0, s->tripDistanceKm / 20.0));
            else f = (s->hasGPSFix || s->isSimulated) ? (s->headingDegrees / 360.0) : 0;
            NEK_rect(c, 54, y + 28, MIN(194, MAX(0, 194 * f)), 5, (i == 0 ? pink : white), 0);
        }
    }

    // 左侧粉色折线
    {
        CGPoint pts[3] = {{31, 233}, {15, 255}, {31, 277}};
        NEK_stroke(c, pts, 3, pink, 5);
    }

    // 中置功率环
    CGFloat cx = 420, cy = 237, r = 128;
    NEK_arc(c, cx, cy, r, -123, 123, NEK_rgb(0x302a31), 15);
    NEK_arc(c, cx, cy, r, -123, -90, [green colorWithAlphaComponent:0.16], 15);
    NEK_arc(c, cx, cy, r, 62, 123, [pink colorWithAlphaComponent:0.2], 15);
    if (meter->output > 0) NEK_arc(c, cx, cy, r, -90, -90 + 213 * meter->output, white, 15);
    if (meter->recovery > 0) NEK_arc(c, cx, cy, r, -90 - 33 * meter->recovery, -90, green, 15);
    if (meter->hold > meter->output + 0.012) {
        CGFloat angle = -90 + 213 * meter->hold;
        NEK_arc(c, cx, cy, r, angle - 1, angle + 1, pink, 15);
    }
    // v0.7.41 圆环彗星动效（实拍顶部白色亮弧，会动）：一段白色弧沿环来回扫，
    // 5 秒一周期；亮头 24° + 两侧淡光晕。phase 取 timestamp 秒数。
    // 中心角限制在 -111°~111°，亮头不超出环的 -123°~123° 两端。
    {
        double ph = fmod(s->timestamp, 3600.0);
        double t = fmod(ph, 5.0) / 5.0; // 0..1，5 秒一周期
        double comet = -111 + 222 * (0.5 - 0.5 * cos(t * 2 * M_PI));
        NEK_arc(c, cx, cy, r, comet - 24, comet + 24, [white colorWithAlphaComponent:0.25], 15);
        NEK_arc(c, cx, cy, r, comet - 12, comet + 12, white, 15);
    }
    // v0.7.41 外圈细弧按实拍提亮（main 是 muted 0.48，实拍是亮白）。
    NEK_arc(c, cx, cy, r + 8, -123, 123, [white colorWithAlphaComponent:0.9], 2);
    {
        CGFloat angles[5] = {-90, -37, 16, 69, 123};
        for (int i = 0; i < 5; i++) {
            CGPoint p1 = NEK_pos(cx, cy, r + 4, angles[i]);
            CGPoint p2 = NEK_pos(cx, cy, r + 11, angles[i]);
            CGPoint pts[2] = {p1, p2};
            NEK_stroke(c, pts, 2, muted, 2);
        }
    }
    {
        CGPoint pts[2] = {{281, 237}, {303, 237}};
        NEK_stroke(c, pts, 2, white, 2.4);
    }

    // 速度数字 + km/h（速度特效：dialLimit 默认 80，红线 0.75 起）
    NSString *speedStr = [NSString stringWithFormat:@"%.0f", s->speedKph];
    double fraction = s->speedKph / 80.0;
    double lvl = MIN(1, MAX(0, (fraction - 0.75) / 0.25));
    double intensity = lvl * lvl * (3 - 2 * lvl);
    double sweep = fmod(s->timestamp, 1.6) / 1.6;
    NEK_speedDigits(c, speedStr, 318, 176, 204, 92, NSTextAlignmentCenter, magenta, intensity, sweep);
    NEK_type(c, @"km/h", 361, 283, 117, 12, muted, NSTextAlignmentCenter, NO, UIFontWeightHeavy, nil);

    // v0.7.41 底部按实拍：纵向 G 值（中央，替实时功率）；“回收”改“制动”，量程不画。
    NEK_type(c, @"制动", 284, 320, 47, 11, muted, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
    NSString *gStr = !isnan(s->longitudinalG)
        ? [NSString stringWithFormat:@"%+.2f G", s->longitudinalG] : @"—";
    NEK_type(c, gStr, 334, 322, 174, 24, white, NSTextAlignmentCenter, NO, UIFontWeightHeavy, nil);
    NEK_type(c, @"纵向 G 值", 357, 357, 124, 12, muted, NSTextAlignmentCenter, NO, UIFontWeightHeavy, nil);

    // 满载圆点：level==maximum 时才有脉冲阴影（blur 7+2*sin(phase*6π)）
    {
        CGContextSaveGState(c->ctx);
        if (meter->level == NEKPowerMaximum) {
            double phase = fmod(s->timestamp, 3600.0);
            CGFloat blur = 7 + 2 * sin(phase * 6 * M_PI);
            CGContextSetShadowWithColor(c->ctx, CGSizeZero, blur, pink.CGColor);
        }
        UIColor *dotColor = (meter->level == NEKPowerMaximum) ? pink : [pink colorWithAlphaComponent:0.45];
        NEK_arc(c, 582, 248, 9, 0, 360, dotColor, 3);
        CGContextRestoreGState(c->ctx);
    }
    NEK_type(c, @"满载", 557, 266, 48, 11, pink, NSTextAlignmentCenter, NO, UIFontWeightHeavy, nil);
    // v0.7.41 圆环右下总 G 峰值（实拍 0.65 G，在满载标签下方）。
    NSString *totalGStr = [NSString stringWithFormat:@"%.2f G", s->peakTotalG];
    NEK_type(c, totalGStr, 557, 290, 60, 16, white, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);

    // v0.7.41 右列：当前时间 + 峰值 G 值（替峰值功率）。
    NSString *clock = NEK_clockString(s->timestamp);
    NEK_type(c, clock, 627, 288, 197, 30, white, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
    NEK_type(c, @"当前时间", 627, 322, 130, 11, muted, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
    NSString *peakGStr = [NSString stringWithFormat:@"%.2f G", s->peakLongitudinalG];
    NEK_type(c, peakGStr, 627, 348, 194, 21, pink, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
    NEK_type(c, @"峰值 G 值", 627, 372, 130, 11, pink, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);

    // v0.7.41 定位 / 海拔（替车电 / 续航）。
    NSString *gpsStr = (s->hasGPSFix && !isnan(s->gpsAccuracyMeters))
        ? [NSString stringWithFormat:@"GPS ±%.0fm", s->gpsAccuracyMeters] : @"—";
    NEK_type(c, @"定位", 54, 391, 64, 12, muted, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
    NEK_type(c, gpsStr, 443, 388, 143, 17, white, NSTextAlignmentRight, NO, UIFontWeightHeavy, nil);
    NEK_rect(c, 54, 411, 532, 3, NEK_rgb(0x373038), 0);
    if (s->hasGPSFix && !isnan(s->gpsAccuracyMeters)) {
        // 精度越好条越满：±5m 满格，每差 60m 减一格，最低 0.2。
        double fill = MIN(1, MAX(0.2, 1.0 - (s->gpsAccuracyMeters - 5.0) / 60.0));
        NEK_rect(c, 54, 411, 532 * fill, 6, white, 0);
    }
    NSString *altStr = !isnan(s->altitudeMeters)
        ? [NSString stringWithFormat:@"%.0f m", s->altitudeMeters] : @"—";
    NEK_type(c, @"海拔", 54, 431, 62, 12, pink, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);
    NEK_type(c, altStr, 418, 428, 168, 16, pink, NSTextAlignmentRight, NO, UIFontWeightHeavy, nil);
    NEK_rect(c, 54, 451, 532, 3, [pink colorWithAlphaComponent:0.22], 0);
    if (!isnan(s->altitudeMeters)) {
        NEK_rect(c, 54, 450, 532 * MIN(1, MAX(0, s->altitudeMeters / 250.0)), 6, pink, 0);
    }

    // 均速差值卡
    NEK_card(c, 626, 409, 198, 29, NEK_rgb(0x100e13), NEK_rgb(0x49404b), 3);
    double delta = s->speedKph - s->avgSpeedKph;
    double fill = MIN(105, fabs(delta) * 2.6);
    if (fill > 0) {
        CGPoint gpts[4] = {{628, 411}, {628 + fill, 411}, {628 + fill, 435}, {628, 435}};
        CGPathRef shape = NEK_makePath(gpts, 4, YES);
        UIColor *c0 = (delta < 0) ? pink : white;
        NSArray *cols = @[c0, [UIColor clearColor]];
        NEK_gradient(c, shape, CGPointMake(628, 0), CGPointMake(628 + fill, 0), cols);
        CGPathRelease(shape);
    }
    NEK_type(c, [NSString stringWithFormat:@"%+.1f", delta], 707, 416, 110, 13, white, NSTextAlignmentRight, NO, UIFontWeightHeavy, nil);
    NEK_type(c, @"均速差值", 627, 446, 130, 11, muted, NSTextAlignmentLeft, NO, UIFontWeightHeavy, nil);

    // 破纪录扫掠
    if (!isnan(s->recordProgress)) {
        NEK_drawRecordSweep(c, s->recordProgress);
    }
}

// ---------- 入口 ----------
CGImageRef NEKinetikRenderImage(const NEKinetikSnapshot *snap, size_t width, size_t height) {
    if (!snap || width == 0 || height == 0) return NULL;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    if (!cs) return NULL;
    CGContextRef ctx = CGBitmapContextCreate(NULL, width, height, 8, 0, cs,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(cs);
    if (!ctx) return NULL;
    // 翻转为 y-down 设计坐标（与 Swift DashCanvas 的 flipped space 一致）
    CGContextTranslateCTM(ctx, 0, height);
    CGContextScaleCTM(ctx, 1, -1);
    // 设计坐标 848x480 缩放到目标尺寸
    CGContextScaleCTM(ctx, (CGFloat)width / NEK_DESIGN_W, (CGFloat)height / NEK_DESIGN_H);
    NEKCanvas canvas = { ctx };
    NEKGauge meter = NEK_makeGauge(snap);
    NEK_kinetik(&canvas, snap, &meter);
    CGImageRef out = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    return out;
}
