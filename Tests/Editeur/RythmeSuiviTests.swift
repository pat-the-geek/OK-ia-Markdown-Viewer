import XCTest

final class RythmeSuiviTests: XCTestCase {
    func testRepos() {
        let r = RythmeSuivi(maintenant: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(r.intervalle, 5)
    }

    func testUnChangementIntensifiePuisLeCalmeRalentit() {
        let t0 = Date(timeIntervalSince1970: 0)
        var r = RythmeSuivi(maintenant: t0)
        r.changement(t0)
        XCTAssertEqual(r.intervalle, 1)
        XCTAssertTrue(r.enCours(t0.addingTimeInterval(2)))
        var t = t0
        var suite: [TimeInterval] = []
        for _ in 0..<6 {
            t = t.addingTimeInterval(r.intervalle)
            r.rienDeNeuf(t)
            suite.append(r.intervalle)
        }
        XCTAssertEqual(suite, [1.5, 2.25, 3.375, 5, 5, 5])
        XCTAssertFalse(r.enCours(t.addingTimeInterval(20)))
    }

    func testLongCalme() {
        let t0 = Date(timeIntervalSince1970: 0)
        var r = RythmeSuivi(maintenant: t0)
        r.rienDeNeuf(t0.addingTimeInterval(130))
        XCTAssertEqual(r.intervalle, 7.5)
        r.rienDeNeuf(t0.addingTimeInterval(140))
        XCTAssertEqual(r.intervalle, 10)
        r.changement(t0.addingTimeInterval(150))
        XCTAssertEqual(r.intervalle, 1)
        r.rienDeNeuf(t0.addingTimeInterval(151))
        XCTAssertEqual(r.intervalle, 1.5)
    }

    func testReprendre() {
        let t0 = Date(timeIntervalSince1970: 0)
        var r = RythmeSuivi(maintenant: t0)
        r.rienDeNeuf(t0.addingTimeInterval(300))
        r.rienDeNeuf(t0.addingTimeInterval(310))
        XCTAssertEqual(r.intervalle, 10)
        r.reprendre(t0.addingTimeInterval(320))
        XCTAssertEqual(r.intervalle, 5)
    }
}
