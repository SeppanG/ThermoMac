import XCTest
@testable import ThermoCore

final class SMCValueTests: XCTestCase {
    func testDecodesKnownBytes() {
        XCTAssertEqual(SMCValue(type: "sp78", bytes: [0x3E, 0x80]).double, 62.5)
        XCTAssertEqual(SMCValue(type: "sp78", bytes: [0xFF, 0x00]).double, -1)
        XCTAssertEqual(SMCValue(type: "fpe2", bytes: [0x1F, 0x40]).double, 2000)
        XCTAssertEqual(SMCValue(type: "flt ", bytes: [0x00, 0x00, 0xFA, 0x44]).double, 2000)
        XCTAssertEqual(SMCValue(type: "ui32", bytes: [0, 0, 1, 2]).double, 258)
        XCTAssertNil(SMCValue(type: "ch8*", bytes: [1, 2]).double)
        XCTAssertNil(SMCValue(type: "flt ", bytes: [0, 0]).double)
    }

    func testEncodesKnownBytes() {
        XCTAssertEqual(SMCValue.encode(2000, type: "flt "), [0x00, 0x00, 0xFA, 0x44])
        XCTAssertEqual(SMCValue.encode(2000, type: "fpe2"), [0x1F, 0x40])
        XCTAssertEqual(SMCValue.encode(3, type: "ui16"), [0, 3])
        XCTAssertNil(SMCValue.encode(300, type: "ui8 "))
        XCTAssertNil(SMCValue.encode(-1, type: "fpe2"))
        XCTAssertNil(SMCValue.encode(.nan, type: "flt "))
    }
}

final class SensorTests: XCTestCase {
    func testSkipsImplausibleValues() {
        let smc = SimulatedSMC(cpu: 60, gpu: 0)
        let reader = SensorReader(smc: smc, appleSilicon: false)
        XCTAssertEqual(reader.temperatures(), Temperatures(cpu: 60, gpu: nil))
        // Senza scheda dedicata si usa la GPU integrata.
        smc.set("TCGC", 48, type: "sp78")
        XCTAssertEqual(reader.temperatures().gpu, 48)
    }

    /// Valori misurati su un MacBookPro16,1 con la CPU sotto carico.
    func testIdleDedicatedGPUDoesNotHideTheHeat() {
        let smc = SimulatedSMC(cpu: 79, gpu: 35)
        smc.set("TG0P", 55.4, type: "flt ")
        smc.set("TCGC", 66, type: "sp78")
        let reader = SensorReader(smc: smc, appleSilicon: false)
        XCTAssertEqual(reader.temperatures().gpu!, 55.4, accuracy: 0.01)
        // La scheda si attiva: il sensore interno torna vero ed è il più caldo.
        smc.set("TGDD", 65, type: "sp78")
        XCTAssertEqual(reader.temperatures().gpu, 65)
    }

    func testChosenSensorsReplaceTheAutomaticOnes() {
        let smc = SimulatedSMC(cpu: 60, gpu: 50)
        smc.set("TC0E", 68, type: "sp78")
        smc.set("TG0P", 45, type: "sp78")
        let reader = SensorReader(smc: smc, appleSilicon: false)
        XCTAssertEqual(reader.temperatures(cpuKey: "TC0E"), Temperatures(cpu: 68, gpu: 50))
        XCTAssertEqual(reader.temperatures(cpuKey: "TC0E", gpuKey: "TG0P"), Temperatures(cpu: 68, gpu: 45))
        // Sensore scelto spento o inesistente: si torna a quello automatico.
        smc.set("TC0E", 0, type: "sp78")
        XCTAssertEqual(reader.temperatures(cpuKey: "TC0E", gpuKey: "ZZZZ"), Temperatures(cpu: 60, gpu: 50))
    }

    func testHottestLooksAtEveryCore() {
        let smc = SimulatedSMC(cpu: 60, gpu: 50)
        smc.set("TC5C", 99, type: "sp78")
        XCTAssertEqual(SensorReader(smc: smc, appleSilicon: false).hottest(), 99)
    }

    func testAppleSiliconAveragesGroups() {
        let smc = SimulatedSMC()
        smc.set("Tp01", 50, type: "flt ")
        smc.set("Te05", 40, type: "flt ")
        smc.set("Tg0D", 44, type: "flt ")
        XCTAssertEqual(SensorReader(smc: smc, appleSilicon: true).temperatures(), Temperatures(cpu: 45, gpu: 44))
    }
}

final class FanCurveTests: XCTestCase {
    func testInterpolation() {
        let curve = FanCurve(points: [.init(50, 0), .init(70, 40), .init(90, 100)])!
        XCTAssertEqual(curve.percent(at: 20), 0)
        XCTAssertEqual(curve.percent(at: 60), 20)
        XCTAssertEqual(curve.percent(at: 70), 40)
        XCTAssertEqual(curve.percent(at: 80), 70)
        XCTAssertEqual(curve.percent(at: 120), 100)
    }

    func testRejectsInvalidCurves() throws {
        XCTAssertNil(FanCurve(points: [.init(50, 0)]))
        XCTAssertNil(FanCurve(points: [.init(70, 0), .init(50, 100)]))
        XCTAssertNil(FanCurve(points: [.init(50, 80), .init(70, 20)]))
        let bad = Data(#"{"points":[{"celsius":90,"percent":0},{"celsius":50,"percent":100}]}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(FanCurve.self, from: bad))
        let saved = try JSONEncoder().encode(FanCurve.quiet)
        XCTAssertEqual(try JSONDecoder().decode(FanCurve.self, from: saved), .quiet)
    }

    func testEditingKeepsTheCurveValid() {
        var curve = FanCurve.balanced
        curve.move(1, to: .init(200, -50))
        curve.insert(.init(70, 5))
        curve.insert(.init(85, 100))
        curve.move(0, to: .init(99, 99))
        curve.remove(2)
        XCTAssertNotNil(FanCurve(points: curve.points))
        while curve.points.count > 2 { curve.remove(0) }
        curve.remove(0)
        XCTAssertEqual(curve.points.count, 2)
    }

    func testSmootherRisesFasterThanItFalls() {
        var up = TemperatureSmoother(), down = TemperatureSmoother()
        _ = up.next(50, elapsed: 0)
        _ = down.next(90, elapsed: 0)
        let rise = up.next(90, elapsed: 2) - 50
        let fall = 90 - down.next(50, elapsed: 2)
        XCTAssertGreaterThan(rise, 3 * fall)
        XCTAssertGreaterThan(fall, 0)
    }
}

final class FanControllerTests: XCTestCase {
    private var time: TimeInterval = 0
    private var marker: URL!

    override func setUp() {
        time = 0
        marker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: marker) }

    private func controller(_ smc: SimulatedSMC, appleSilicon: Bool = false) -> FanController {
        FanController(smc: smc, marker: marker, appleSilicon: appleSilicon, now: { self.time })
    }

    func testSetsSpeedWithinLimits() {
        let smc = SimulatedSMC()
        let fans = controller(smc)
        XCTAssertNil(fans.request(percents: [50, 50]))
        XCTAssertEqual(smc.number("F0Md"), 1)
        XCTAssertEqual(smc.number("F1Tg"), 3700)
        XCTAssertNil(fans.request(percents: [900, 900]))
        XCTAssertEqual(smc.number("F0Tg"), 5600)
        XCTAssertNil(fans.request(percents: [-5, -5]))
        XCTAssertEqual(smc.number("F0Tg"), 1800)
    }

    func testEachFanHasItsOwnSpeed() {
        let smc = SimulatedSMC()
        let fans = controller(smc)
        XCTAssertNil(fans.request(percents: [0, 100]))
        XCTAssertEqual(smc.number("F0Tg"), 1800)
        XCTAssertEqual(smc.number("F1Tg"), 5600)
        // In emergenza vanno al massimo tutte e due, anche se scotta solo la GPU.
        smc.set("TGDD", 98, type: "sp78")
        fans.update()
        XCTAssertEqual(smc.number("F0Tg"), 5600)
    }

    func testWrongNumberOfSpeedsReleasesTheFans() {
        let smc = SimulatedSMC()
        let fans = controller(smc)
        _ = fans.request(percents: [50, 50])
        XCTAssertEqual(fans.request(percents: [50]), .noFans)
        XCTAssertEqual(smc.number("F0Md"), 0)
    }

    func testReleaseGivesFansBack() {
        let smc = SimulatedSMC()
        let fans = controller(smc)
        _ = fans.request(percents: [50, 50])
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
        XCTAssertNil(fans.release())
        XCTAssertEqual(smc.number("F0Md"), 0)
        XCTAssertEqual(smc.number("F1Md"), 0)
        XCTAssertFalse(fans.isControlling)
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
    }

    func testReleasesWhenTheAppGoesSilent() {
        let smc = SimulatedSMC()
        let fans = controller(smc)
        _ = fans.request(percents: [50, 50])
        time = 9
        fans.update()
        XCTAssertTrue(fans.isControlling)
        time = 11
        fans.update()
        XCTAssertFalse(fans.isControlling)
        XCTAssertEqual(smc.number("F0Md"), 0)
    }

    func testFullSpeedWhenTooHotUntilItCoolsDown() {
        let smc = SimulatedSMC()
        let fans = controller(smc)
        _ = fans.request(percents: [0, 0])
        XCTAssertEqual(smc.number("F0Tg"), 1800)
        smc.set("TCXC", 98, type: "sp78")
        fans.update()
        XCTAssertEqual(smc.number("F0Tg"), 5600)
        smc.set("TCXC", 93, type: "sp78")
        fans.update()
        XCTAssertEqual(smc.number("F0Tg"), 5600)
        smc.set("TCXC", 85, type: "sp78")
        fans.update()
        XCTAssertEqual(smc.number("F0Tg"), 1800)
    }

    func testReleasesWithoutTemperatures() {
        let smc = SimulatedSMC()
        let fans = controller(smc)
        _ = fans.request(percents: [20, 20])
        smc.set("TCXC", 0, type: "sp78")
        smc.set("TGDD", 0, type: "sp78")
        XCTAssertEqual(fans.update(), .noTemperature)
        XCTAssertEqual(smc.number("F0Md"), 0)
    }

    func testRecoversAfterACrash() {
        let smc = SimulatedSMC()
        _ = controller(smc).request(percents: [20, 20])
        let restarted = controller(smc)
        XCTAssertTrue(restarted.isControlling)
        restarted.release()
        XCTAssertEqual(smc.number("F0Md"), 0)
    }

    func testKeepsTryingWhenReleaseFails() {
        let smc = SimulatedSMC()
        let fans = controller(smc)
        _ = fans.request(percents: [20, 20])
        smc.refusesWrites = true
        XCTAssertEqual(fans.release(), .writeFailed)
        XCTAssertTrue(fans.isControlling)
        smc.refusesWrites = false
        fans.update()
        XCTAssertFalse(fans.isControlling)
        XCTAssertEqual(smc.number("F0Md"), 0)
    }

    func testOlderMacsUseTheBitMask() {
        let smc = SimulatedSMC()
        smc.values["F0Md"] = nil
        smc.values["F1Md"] = nil
        smc.set("FS! ", 0, type: "ui16")
        let fans = controller(smc)
        XCTAssertNil(fans.request(percents: [50, 50]))
        XCTAssertEqual(smc.number("FS! "), 3)
        fans.release()
        XCTAssertEqual(smc.number("FS! "), 0)
    }

    func testNeverWritesWithoutReliableLimitsOrOnAppleSilicon() {
        let broken = SimulatedSMC()
        broken.set("F1Mx", 0, type: "flt ")
        XCTAssertEqual(controller(broken).request(percents: [50, 50]), .noFans)
        XCTAssertEqual(broken.writes, [])
        let silicon = SimulatedSMC()
        XCTAssertEqual(controller(silicon, appleSilicon: true).request(percents: [50, 50]), .unsupported)
        XCTAssertEqual(silicon.writes, [])
    }
}

final class ChangelogTests: XCTestCase {
    func testParsesReleases() {
        let text = "# Novità\n\n- fuori posto\n\n## 1.1.0\n\n- Uno\n- Due\n\n## 1.0.0\n- Tre\n"
        XCTAssertEqual(Release.parse(text), [
            Release(version: "1.1.0", changes: ["Uno", "Due"]),
            Release(version: "1.0.0", changes: ["Tre"]),
        ])
    }
}
