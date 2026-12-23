import SMCKit
import XCTest

final class ChargePolicyTests: XCTestCase {
    private var policy = ChargePolicy()  // XCTest สร้าง instance ใหม่ทุก test → เริ่มสะอาดเสมอ

    /// ค่าเริ่มต้น: limit 80, ปิดกันร้อน, เสียบสาย, 30°C — แต่ละ test เปลี่ยนเฉพาะที่สนใจ
    private func config(limit: Int = 80, autoDischarge: Bool = false, dischargeTarget: Int? = nil,
                        heatLimit: Int = 0, preventSleep: Bool = true) -> ChargeConfig {
        ChargeConfig(limit: limit, autoDischarge: autoDischarge, dischargeTarget: dischargeTarget,
                     heatLimit: heatLimit, preventSleep: preventSleep)
    }

    private func decide(_ config: ChargeConfig, percent: Int, onAC: Bool = true,
                        temperature: Double? = 30, canDisableAdapter: Bool = true) -> ChargeDecision {
        policy.decide(config: config, battery: BatteryState(percent: percent, onAC: onAC, isCharging: false),
                      temperature: temperature, canDisableAdapter: canDisableAdapter)
    }

    // MARK: - จำกัด %

    func testChargesBelowLimitAndStopsAtLimit() {
        XCTAssertFalse(decide(config(), percent: 79).inhibited)
        XCTAssertTrue(decide(config(), percent: 80).inhibited)
    }

    func testResumesOnlyAfterDroppingFullGap() {
        XCTAssertTrue(decide(config(), percent: 80).inhibited)
        XCTAssertTrue(decide(config(), percent: 78).inhibited)
        XCTAssertFalse(decide(config(), percent: 77).inhibited)
        // ชาร์จกลับขึ้นมาในช่วงเดิม ต้องชาร์จต่อจนถึง limit
        XCTAssertFalse(decide(config(), percent: 79).inhibited)
    }

    func testLimitOffNeverInhibitsAndClearsHold() {
        XCTAssertTrue(decide(config(), percent: 80).inhibited)
        XCTAssertFalse(decide(config(limit: 0), percent: 100).inhibited)
        XCTAssertFalse(decide(config(), percent: 79).inhibited)
    }

    // MARK: - กันร้อน

    func testHeatHoldStopsAndResumesAfterCoolingFullGap() {
        let config = config(heatLimit: 35)
        XCTAssertFalse(decide(config, percent: 50, temperature: 34.9).heatHold)
        let hot = decide(config, percent: 50, temperature: 35)
        XCTAssertTrue(hot.heatHold)
        XCTAssertTrue(hot.inhibited)
        XCTAssertTrue(decide(config, percent: 50, temperature: 33.1).inhibited)
        XCTAssertFalse(decide(config, percent: 50, temperature: 33).inhibited)
    }

    func testHeatLimitOffIgnoresTemperature() {
        XCTAssertFalse(decide(config(heatLimit: 0), percent: 50, temperature: 60).inhibited)
    }

    func testUnknownTemperatureReleasesHeatHold() {
        let config = config(heatLimit: 35)
        XCTAssertTrue(decide(config, percent: 50, temperature: 40).heatHold)
        XCTAssertFalse(decide(config, percent: 50, temperature: nil).heatHold)
    }

    func testCoolingDownDoesNotReleaseLimitHold() {
        let config = config(heatLimit: 35)
        XCTAssertTrue(decide(config, percent: 80, temperature: 40).inhibited)
        let cooled = decide(config, percent: 79, temperature: 25)
        XCTAssertFalse(cooled.heatHold)
        XCTAssertTrue(cooled.inhibited)
    }

    // MARK: - Discharge

    func testAutoDischargeRunsOnlyAboveLimit() {
        let config = config(autoDischarge: true)
        let above = decide(config, percent: 81)
        XCTAssertTrue(above.discharging)
        XCTAssertTrue(above.inhibited)
        let atLimit = decide(config, percent: 80)
        XCTAssertFalse(atLimit.discharging)
        XCTAssertTrue(atLimit.inhibited)
    }

    func testAutoDischargeNeedsLimit() {
        XCTAssertFalse(decide(config(limit: 0, autoDischarge: true), percent: 100).discharging)
    }

    func testManualDischargeRunsUntilTarget() {
        let config = config(limit: 0, dischargeTarget: 40)
        let above = decide(config, percent: 41)
        XCTAssertTrue(above.discharging)
        XCTAssertTrue(above.inhibited)
        XCTAssertFalse(above.dischargeTargetReached)
        let reached = decide(config, percent: 40)
        XCTAssertFalse(reached.discharging)
        XCTAssertFalse(reached.inhibited)
        XCTAssertTrue(reached.dischargeTargetReached)
    }

    func testTargetIsReachedEvenWhenUnplugged() {
        XCTAssertTrue(decide(config(dischargeTarget: 40), percent: 39, onAC: false).dischargeTargetReached)
    }

    func testNoTargetIsNeverReached() {
        XCTAssertFalse(decide(config(), percent: 0).dischargeTargetReached)
    }

    func testNeverDischargesWhenUnpluggedOrUnsupported() {
        let config = config(limit: 0, dischargeTarget: 40)
        XCTAssertFalse(decide(config, percent: 90, onAC: false).discharging)
        let unsupported = decide(config, percent: 90, canDisableAdapter: false)
        XCTAssertFalse(unsupported.discharging)
        XCTAssertFalse(unsupported.inhibited)
    }

    // MARK: - กัน sleep

    func testPreventsSleepOnlyWhileChargingTowardLimit() {
        XCTAssertTrue(decide(config(), percent: 50).preventSleep)
        XCTAssertFalse(decide(config(), percent: 50, onAC: false).preventSleep)
        XCTAssertFalse(decide(config(limit: 0), percent: 50).preventSleep)
        XCTAssertFalse(decide(config(preventSleep: false), percent: 50).preventSleep)
        XCTAssertFalse(decide(config(heatLimit: 35), percent: 50, temperature: 40).preventSleep)
        XCTAssertFalse(decide(config(), percent: 80).preventSleep)
    }

    func testInhibitsBeforeSleepOnlyWhenLimitIsOn() {
        XCTAssertTrue(ChargePolicy.shouldInhibitBeforeSleep(config: config(limit: 80)))
        XCTAssertFalse(ChargePolicy.shouldInhibitBeforeSleep(config: config(limit: 0)))
    }
}

final class ChargeConfigTests: XCTestCase {
    private func sanitized(limit: Int = 0, target: Int? = nil, heat: Int = 0) -> ChargeConfig {
        ChargeConfig(limit: limit, autoDischarge: false, dischargeTarget: target,
                     heatLimit: heat, preventSleep: false).sanitized()
    }

    func testLimitIsClampedOrTurnedOff() {
        let expected = [-5: 0, 0: 0, 1: 50, 50: 50, 80: 80, 95: 95, 99: 95, 100: 0, 500: 0]
        for (input, output) in expected {
            XCTAssertEqual(sanitized(limit: input).limit, output, "limit \(input)")
        }
    }

    func testDischargeTargetIsClamped() {
        XCTAssertNil(sanitized(target: nil).dischargeTarget)
        XCTAssertEqual(sanitized(target: 0).dischargeTarget, 20)
        XCTAssertEqual(sanitized(target: 100).dischargeTarget, 95)
    }

    func testHeatLimitIsClampedOrTurnedOff() {
        XCTAssertEqual(sanitized(heat: -1).heatLimit, 0)
        XCTAssertEqual(sanitized(heat: 10).heatLimit, 30)
        XCTAssertEqual(sanitized(heat: 90).heatLimit, 50)
    }
}
