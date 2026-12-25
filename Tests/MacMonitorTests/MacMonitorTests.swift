import XCTest
@testable import MacMonitor
@testable import MacMonitorShared

final class MacMonitorTests: XCTestCase {
    func testSMCKeyDataLayoutSize() {
        // AppleSMC 内核 ABI 严格要求 SMCKeyData_t 为 80 字节
        XCTAssertEqual(SMC.keyDataSize, 80)
    }

    func testSMCFourCCRoundTrip() {
        for key in ["Tp01", "Tg05", "flt ", "#KEY", "F0Md", "Ftst"] {
            let code = SMC.fourCC(key)
            XCTAssertEqual(SMC.keyString(code), key)
        }
        // 不足 4 字节时补空格，保持 4 字节 FourCC 语义
        XCTAssertEqual(SMC.keyString(SMC.fourCC("AB")), "AB  ")
    }

    @MainActor
    func testFanCurveInterpolation() {
        let curve: [(temp: Double, fraction: Double)] = [(60, 0.30), (70, 0.50), (90, 1.0)]
        XCTAssertEqual(FanControl.interpolate(curve, at: 50), 0.30, accuracy: 1e-9)
        XCTAssertEqual(FanControl.interpolate(curve, at: 60), 0.30, accuracy: 1e-9)
        XCTAssertEqual(FanControl.interpolate(curve, at: 65), 0.40, accuracy: 1e-9)
        XCTAssertEqual(FanControl.interpolate(curve, at: 80), 0.75, accuracy: 1e-9)
        XCTAssertEqual(FanControl.interpolate(curve, at: 100), 1.0, accuracy: 1e-9)
        XCTAssertEqual(FanControl.interpolate([], at: 70), 0.0, accuracy: 1e-9)
    }

    func testHealthScoring() {
        let normal = Health(
            cpu: CPUSample(total: 0.15),
            memory: MemorySample(total: 16_000_000_000, used: 6_000_000_000, swapUsed: 0, pressure: .normal),
            disk: DiskSample(total: 500_000_000_000, free: 250_000_000_000),
            thermal: ThermalSample(cpuTemp: 48, gpuTemp: 44)
        )
        XCTAssertEqual(normal.score, 100)
        XCTAssertEqual(normal.label, "优秀")
        XCTAssertEqual(normal.issue, "系统运行平稳")

        let stressed = Health(
            cpu: CPUSample(total: 1.0),
            memory: MemorySample(total: 16_000_000_000, used: 15_000_000_000, swapUsed: 8 * 1_073_741_824, pressure: .critical),
            disk: DiskSample(total: 500_000_000_000, free: 0),
            thermal: ThermalSample(cpuTemp: 100, gpuTemp: 85)
        )
        XCTAssertEqual(stressed.score, 0)
        XCTAssertEqual(stressed.label, "较差")
    }

    func testPowerUnitScaling() {
        XCTAssertEqual(PowerSampler.joules(per: "nJ") ?? -1, 1e-9, accuracy: 1e-18)
        XCTAssertEqual(PowerSampler.joules(per: "uJ") ?? -1, 1e-6, accuracy: 1e-15)
        XCTAssertEqual(PowerSampler.joules(per: "\u{00B5}J") ?? -1, 1e-6, accuracy: 1e-15)
        XCTAssertEqual(PowerSampler.joules(per: "\u{03BC}J") ?? -1, 1e-6, accuracy: 1e-15)
        XCTAssertEqual(PowerSampler.joules(per: " mJ ") ?? -1, 1e-3, accuracy: 1e-12)
        XCTAssertEqual(PowerSampler.joules(per: "J") ?? -1, 1.0, accuracy: 1e-12)
        XCTAssertNil(PowerSampler.joules(per: "unknown"))
    }

    func testFormatHelpers() {
        XCTAssertEqual(Format.percent(0.456), "46")
        XCTAssertEqual(Format.diskGB(500_000_000_000), "500 GB")
        XCTAssertEqual(Format.diskGB(1_500_000_000_000), "1.5 TB")
        XCTAssertEqual(Format.rate(512), "<1 KB/s")
        XCTAssertEqual(Format.rate(0), "0 KB/s")

        // 系统时钟回拨时不应出现负运行时间
        let now = Date()
        let futureBoot = now.addingTimeInterval(120)
        XCTAssertEqual(Format.uptime(since: futureBoot, now: now), "0 分钟")
    }

    @MainActor
    func testDashboardRowSplitting() {
        XCTAssertEqual(DashboardView.rows([]).map(\.count), [])
        XCTAssertEqual(DashboardView.rows([.health, .cpu, .gpu, .memory]).map(\.count), [4])
        XCTAssertEqual(DashboardView.rows([.health, .cpu, .gpu, .memory, .temperature]).map(\.count), [3, 2])
        XCTAssertEqual(DashboardView.rows([.health, .cpu, .gpu, .memory, .temperature, .disk]).map(\.count), [3, 3])
        XCTAssertEqual(DashboardView.rows(CardKind.allCases).map(\.count), [4, 4])
    }

    func testOutermostAppExtraction() {
        XCTAssertEqual(
            ProcessSampler.outermostApp(in: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"),
            "/Applications/Google Chrome.app"
        )
        XCTAssertEqual(ProcessSampler.outermostApp(in: "/Applications/Safari.app"), "/Applications/Safari.app")
        XCTAssertNil(ProcessSampler.outermostApp(in: "/usr/sbin/syslogd"))
    }
}
