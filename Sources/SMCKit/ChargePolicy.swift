// ตรรกะตัดสินใจเรื่องการชาร์จ — ไม่แตะ SMC / ไฟล์ / เวลา จึงเขียน test ได้โดยไม่ต้องมีแบตจริง
// (ตัวที่สั่งฮาร์ดแวร์ตามผลลัพธ์คือ ChargeDaemon ใน MacHubChargeHelper)

/// สถานะแบตที่ระบบรายงาน
public struct BatteryState: Equatable {
    public let percent: Int
    public let onAC: Bool
    public let isCharging: Bool

    public init(percent: Int, onAC: Bool, isCharging: Bool) {
        self.percent = percent
        self.onAC = onAC
        self.isCharging = isCharging
    }
}

/// สิ่งที่ต้องสั่งฮาร์ดแวร์ในรอบนี้
public struct ChargeDecision: Equatable {
    public let inhibited: Bool             // หยุดชาร์จ
    public let discharging: Bool           // ตัดไฟจากสาย ใช้แบต
    public let heatHold: Bool              // หยุดเพราะแบตร้อน
    public let preventSleep: Bool          // ห้ามเครื่อง sleep
    public let dischargeTargetReached: Bool  // discharge ครั้งเดียวถึงเป้าแล้ว → ล้าง dischargeTarget ได้
}

/// จำสถานะข้ามรอบไว้ กันสลับหยุด/ชาร์จไปมาถี่ๆ
public struct ChargePolicy {
    private var limitHold = false  // ถึง limit แล้ว หยุดชาร์จอยู่
    private var heatHold = false   // ร้อนเกิน หยุดชาร์จอยู่

    public init() {}

    public mutating func decide(config: ChargeConfig, battery: BatteryState,
                                temperature: Double?, canDisableAdapter: Bool) -> ChargeDecision {
        updateLimitHold(config: config, percent: battery.percent)
        updateHeatHold(config: config, temperature: temperature)

        // discharge ครั้งเดียว: ลงไปถึงเป้า / อัตโนมัติ: เกิน limit → ใช้แบตจนลงมาถึง limit
        let targetReached = config.dischargeTarget.map { battery.percent <= $0 } ?? false
        let manualDischarge = config.dischargeTarget != nil && !targetReached
        let autoDischarge = config.autoDischarge && config.isLimitOn && battery.percent > config.limit
        let discharging = battery.onAC && canDisableAdapter && (manualDischarge || autoDischarge)

        let inhibited = limitHold || heatHold || discharging
        return ChargeDecision(
            inhibited: inhibited,
            discharging: discharging,
            heatHold: heatHold,
            // กันชาร์จเกินตอน sleep: กำลังชาร์จขึ้นไปหา limit → ห้าม sleep จนกว่าจะถึง
            preventSleep: config.preventSleep && config.isLimitOn && battery.onAC && !inhibited,
            dischargeTargetReached: targetReached
        )
    }

    /// ตั้ง limit ไว้แต่เครื่องกำลังจะ sleep → ตัวช่วยดูไม่ได้ หยุดชาร์จไว้ก่อน กันชาร์จเกิน
    public static func shouldInhibitBeforeSleep(config: ChargeConfig) -> Bool {
        config.isLimitOn
    }

    /// ถึง limit → หยุด, ลดลงครบ resumeGap → ชาร์จต่อ, ระหว่างนั้นคงสถานะเดิม
    private mutating func updateLimitHold(config: ChargeConfig, percent: Int) {
        if !config.isLimitOn {
            limitHold = false
        } else if percent >= config.limit {
            limitHold = true
        } else if percent <= config.limit - ChargeConfig.resumeGap {
            limitHold = false
        }
    }

    /// ร้อนถึง heatLimit → หยุด, เย็นลงครบ heatGap → ชาร์จต่อ (อ่านอุณหภูมิไม่ได้ = ไม่หยุด)
    private mutating func updateHeatHold(config: ChargeConfig, temperature: Double?) {
        guard config.heatLimit > 0, let temperature else {
            heatHold = false
            return
        }
        let limit = Double(config.heatLimit)
        if temperature >= limit {
            heatHold = true
        } else if temperature <= limit - ChargeConfig.heatGap {
            heatHold = false
        }
    }
}
