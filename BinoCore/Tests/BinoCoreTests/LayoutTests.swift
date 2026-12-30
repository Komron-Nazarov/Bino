import Testing
@testable import BinoCore

struct LayoutTests {
    private let validator = LayoutValidator()

    @Test(arguments: Layouts.all)
    func layoutsFollowTheRules(layout: Layout) {
        #expect(validator.issues(in: layout) == [])
        #expect(validator.stackIssues(upper: layout, lower: layout) == [])
    }

    @Test func referenceFlat() throws {
        let rooms = Layouts.two49.levels[0].rooms
        #expect(rooms.map { ($0.area * 100).rounded() / 100 } == [17.28, 12.96, 5.28, 8.8, 4.4])
        #expect(abs(Layouts.two49.area - 48.72) < 1e-9)
    }

    @Test func validatorFindsProblems() {
        let bad = Layout(id: "bad", title: "", roomCount: 1, ceiling: 2.4, levels: [
            LayoutLevel(
                rooms: [
                    LayoutRoom(.living, x: 0...3, z: 0...4, window: RoomWindow(0.5, 1)),
                    LayoutRoom(.kitchen, x: 3...5, z: 0...2),
                    LayoutRoom(.bathroom, x: 8...9, z: 0...2)
                ],
                doors: [LayoutDoor(0, 1), LayoutDoor(0, 2)], entrance: 0
            )
        ])
        let issues = validator.issues(in: bad)
        #expect(issues.contains(.flatTooSmall(area: 18, minimum: 28)))
        #expect(issues.contains(.ceilingTooLow(height: 2.4, minimum: 2.7)))
        #expect(issues.contains(.roomTooSmall(level: 0, room: 0, area: 12, minimum: 14)))
        #expect(issues.contains(.roomTooSmall(level: 0, room: 1, area: 4, minimum: 5)))
        #expect(issues.contains(.windowTooSmall(level: 0, room: 0)))
        #expect(issues.contains(.noWindow(level: 0, room: 1)))
        #expect(issues.contains(.doorWithoutWall(level: 0, door: 1)))
    }

    @Test func bathroomMayNotSitAboveALivingRoom() {
        #expect(validator.stackIssues(upper: Layouts.three72, lower: Layouts.one36) == [.bathroomAboveRoom(level: 0, room: 5)])
    }
}
