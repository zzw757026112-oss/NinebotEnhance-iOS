// NEKinetikTheme.h — 动能竞速 (kinetik) 主题渲染
// 逐行对照 huajiaoshu520/NinebotDashX：
//   DashboardThemes.swift kinetik() (554-616 行) + RidePanel 助手 (103-260 行)
//   DashCanvas.swift (画布抽象) + TelemetryModels.swift (MotorPowerGauge / TelemetrySnapshot)
// 只抄原代码的精确数值，不重新设计。设计画布 848x480，渲染时缩放到目标尺寸。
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
    double longitudinalG;     // kinetik 里不用（功率缺失时显示 "—"），保留作占位
    BOOL hasGPSFix;
    BOOL isSimulated;
    double batteryPercent;    // 0-100，NAN = 未知
    double vehicleRangeKm;    // NAN = 未知
    double vehiclePowerWatts; // 有符号：正放电 / 负回收，NAN = 未知
    double peakPowerWatts;
    double peakRegenWatts;
    double heldOutputWatts;
    double recordProgress;    // NAN = 无破纪录扫掠，否则 0..1（1.2 秒）
    CFAbsoluteTime timestamp; // 用于 phase（满载脉冲）与速度特效 sweep
} NEKinetikSnapshot;

// 渲染一帧主题画面。返回 retained 的 CGImageRef（调用方负责 CGImageRelease），
// 失败返回 NULL。width/height 为目标尺寸（通常 848x480）；设计坐标按比例缩放。
CGImageRef NEKinetikRenderImage(const NEKinetikSnapshot *snap, size_t width, size_t height);

#ifdef __cplusplus
}
#endif
