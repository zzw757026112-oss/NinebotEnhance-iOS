// NEKinetikTheme.h — 动能竞速 (kinetik) 主题渲染
// 逐行对照 huajiaoshu520/NinebotDashX：
//   DashboardThemes.swift kinetik() (554-616 行) + RidePanel 助手 (103-260 行)
//   DashCanvas.swift (画布抽象) + TelemetryModels.swift (MotorPowerGauge / TelemetrySnapshot)
// 只抄原代码的精确数值，不重新设计。设计画布 848x480，渲染时缩放到目标尺寸。
// v0.7.41：按 release IPA 实拍（用户 2026-11-30 发的原版照片）修正——
//   GitHub main 的 kinetik() 底部是车电/续航/功率，但 release 版底部是
//   纵向 G 值/定位/海拔/当前时间/峰值 G 值；圆环顶部有一段白色彗星动效。
//   所以底部改按实拍画，G 值接 CoreMotion，海拔/定位精度接 GPS，时间用当前时间。
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

// 一帧仪表要用的全部数据（NAN = 未知，对应 Swift 的 Optional nil）。
typedef struct {
    double speedKph;
    double maxSpeedKph;
    double avgSpeedKph;
    double tripDistanceKm;
    double tripDurationSec;   // 暂未在 kinetik 里画，保留
    double headingDegrees;    // 0-360
    double longitudinalG;     // v0.7.41：CoreMotion 纵向 G（有符号，+加速/-制动），NAN = 未知
    double peakLongitudinalG; // v0.7.41：本次会话 |纵向G| 峰值（峰值 G 值）
    double peakTotalG;        // v0.7.41：本次会话总 G 幅值峰值（圆环右下 0.65 G）
    double altitudeMeters;    // v0.7.41：GPS 海拔（米），NAN = 未知
    double gpsAccuracyMeters; // v0.7.41：GPS 水平精度（米），NAN = 未知
    BOOL hasGPSFix;
    BOOL isSimulated;
    double batteryPercent;    // 0-100，NAN = 未知（v0.7.41 底部不再画车电，功率环仍用）
    double vehicleRangeKm;    // NAN = 未知（v0.7.41 底部不再画续航）
    double vehiclePowerWatts; // 有符号：正放电 / 负回收，NAN = 未知
    double peakPowerWatts;
    double peakRegenWatts;
    double heldOutputWatts;
    double recordProgress;    // NAN = 无破纪录扫掠，否则 0..1（1.2 秒）
    CFAbsoluteTime timestamp; // 用于 phase（满载脉冲、圆环彗星）与速度特效 sweep；也用于当前时间
} NEKinetikSnapshot;

// 渲染一帧主题画面。返回 retained 的 CGImageRef（调用方负责 CGImageRelease），
// 失败返回 NULL。width/height 为目标尺寸（通常 848x480）；设计坐标按比例缩放。
CGImageRef NEKinetikRenderImage(const NEKinetikSnapshot *snap, size_t width, size_t height);

#ifdef __cplusplus
}
#endif
