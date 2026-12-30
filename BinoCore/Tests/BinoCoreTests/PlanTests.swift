import Foundation
import Testing
@testable import BinoCore

private let allLevels = Layouts.all.flatMap { layout in layout.levels.indices.map { (layout, $0) } }

struct PlanGraphTests {
    let graph = PlanGraph(level: Layouts.two49.levels[0])

    @Test func findsRoomsOfReferenceFlat() {
        let areas = graph.rooms().map { ($0.area * 100).rounded() / 100 }.sorted()
        #expect(areas == [4.40, 5.28, 8.80, 12.96, 17.28])
        #expect(abs(PlanReport(graph).area - 48.72) < 1e-9)
        #expect(PlanReport(graph).rooms.allSatisfy { $0.issues.isEmpty })
        #expect(PlanReport(graph).flatIssues.isEmpty)
    }

    @Test func everyCatalogLayoutBecomesTheSameRooms() {
        for (layout, index) in allLevels {
            let level = layout.levels[index], graph = PlanGraph(level: level), report = PlanReport(graph)
            #expect(report.rooms.count == level.rooms.count, "\(layout.id) \(index)")
            #expect(abs(report.area - level.area) < 1e-6)
            #expect(report.rooms.map(\.kind.rawValue).sorted() == level.rooms.map(\.kind.rawValue).sorted())
            #expect(report.rooms.allSatisfy { $0.issues.isEmpty }, "\(layout.id) \(index)")
            #expect(graph.openings.filter { $0.kind == .door }.count == level.doors.count)
        }
    }

    @Test func movingWallKeepsConnections() throws {
        var graph = graph
        let wall = try #require(graph.nearestWall(to: Point(4.8, 5), within: 0.1))
        let connections = graph.walls.map { [$0.start, $0.end] }
        let step = graph.moveWall(wall.id, by: -0.52)
        #expect(abs(abs(step) - 0.5) < 1e-9)
        #expect(graph.walls.map { [$0.start, $0.end] } == connections)
        #expect(graph.rooms().count == 5)
        #expect(abs(PlanReport(graph).area - 48.72) < 1e-9)
        let kinds = PlanReport(graph).rooms.map(\.kind)
        #expect(Set(kinds) == [.kitchenLiving, .bedroom, .bathroom, .hall, .storage])
    }

    @Test func movingLongWallMovesTheWholeLine() throws {
        var graph = graph
        let wall = try #require(graph.nearestWall(to: Point(1, 3), within: 0.1))
        graph.moveWall(wall.id, by: 0.2)
        let line = graph.nodes.values.filter { abs($0.z - 3.2) < 1e-9 || abs($0.z - 2.8) < 1e-9 }
        #expect(line.count == 5)
        #expect(graph.rooms().count == 5)
    }

    @Test func wallStopsBeforeItsNeighbour() throws {
        var graph = graph
        let wall = try #require(graph.nearestWall(to: Point(2, 2), within: 0.1))
        graph.moveWall(wall.id, by: 50)
        graph.moveWall(wall.id, by: -50)
        #expect(graph.rooms().count == 5)
        #expect(graph.walls.allSatisfy { graph.segment($0).length >= PlanGraph.shortestWall - 1e-9 })
    }

    @Test func openingsStayOnTheirWall() throws {
        var graph = graph
        let wall = try #require(graph.nearestWall(to: Point(4.8, 5), within: 0.1))
        graph.moveWall(wall.id, by: -2)
        graph.moveWall(wall.id, by: 3)
        for opening in graph.openings {
            let line = graph.segment(try #require(graph.wall(opening.wall)))
            #expect(opening.position * line.length - opening.width / 2 >= -1e-9)
            #expect((1 - opening.position) * line.length - opening.width / 2 >= -1e-9)
        }
        #expect(graph.openings.count == self.graph.openings.count)
    }

    @Test func newWallSplitsRoomAndRemovingItRestores() throws {
        var graph = graph
        let isAdded = graph.addWall(from: Point(2.4, 3.02), to: Point(2.45, 6.55))
        #expect(isAdded)
        #expect(graph.rooms().count == 6)
        #expect(abs(PlanReport(graph).area - 48.72) < 1e-6)
        let wall = try #require(graph.nearestWall(to: Point(2.4, 4), within: 0.1))
        graph.removeWall(wall.id)
        #expect(graph.rooms().count == 5)
        #expect(graph.walls.count == self.graph.walls.count)
    }

    @Test func diagonalWallCutsCorner() {
        var graph = graph
        let isAdded = graph.addWall(from: Point(4.8, 5), to: Point(6.4, 6.6))
        #expect(isAdded)
        #expect(graph.rooms().count == 6)
        #expect(graph.rooms().contains { abs($0.area - 1.28) < 0.01 })
    }

    @Test func scalingReachesTheArea() {
        var graph = graph
        graph.scale(toArea: 60)
        #expect(abs(PlanReport(graph).area - 60) < 1e-6)
        graph.scale(width: 9, depth: 6)
        #expect(abs(PlanReport(graph).area - 54) < 1e-6)
    }

    @Test func tooSmallRoomIsReported() throws {
        var graph = graph
        let wall = try #require(graph.nearestWall(to: Point(4.8, 5), within: 0.1))
        let step = graph.moveWall(wall.id, by: 2)
        let bedroom = try #require(PlanReport(graph).rooms.first { $0.kind == .bedroom })
        let kitchen = try #require(PlanReport(graph).rooms.first { $0.kind == .kitchenLiving })
        #expect(abs(step) == 2)
        #expect(!(bedroom.issues + kitchen.issues).isEmpty)
    }

    @Test func survivesSaving() throws {
        let data = try JSONEncoder().encode(graph)
        #expect(try JSONDecoder().decode(PlanGraph.self, from: data) == graph)
    }
}

struct FurnitureTests {
    @Test func readySetsStandFreely() {
        for (layout, index) in allLevels {
            let graph = PlanGraph(level: layout.levels[index]), items = Furnisher.furnish(graph)
            for item in items {
                #expect(graph.placementIssues(item, among: items).isEmpty, "\(layout.id) \(item.kind)")
            }
            #expect(items.contains { $0.kind == .doubleBed || $0.kind == .sofa }, "\(layout.id) \(index)")
        }
    }

    @Test func warnsAboutWallsAndDoors() throws {
        let graph = PlanGraph(level: Layouts.two49.levels[0])
        let inWall = PlacedItem(id: 1, kind: .sofa, position: Point(4.8, 5))
        #expect(graph.placementIssues(inWall).contains(.crossesWall))
        let door = try #require(graph.openings.first { $0.kind == .door })
        let atDoor = PlacedItem(id: 2, kind: .chair, position: try #require(graph.centre(of: door)) + Point(0, 0.4))
        #expect(graph.placementIssues(atDoor).contains(.blocksDoor))
        #expect(graph.placementIssues(PlacedItem(id: 3, kind: .chair, position: Point(1.5, 5))).isEmpty)
    }

    @Test func turnsInSteps() {
        var item = PlacedItem(id: 1, kind: .chair, position: Point(0, 0), rotation: 345)
        item.turn()
        #expect(item.rotation == 0)
    }

    @Test func offersAboutThirtyItems() { #expect(FurnitureKind.allCases.count >= 30) }
}

struct WalkTests {
    @Test func reachesEveryRoomOnFoot() throws {
        for (layout, index) in allLevels {
            let map = WalkMap(PlanGraph(level: layout.levels[index]))
            let start = map.rooms[0].label
            for room in map.rooms {
                let route = try #require(map.route(from: start, to: room.label), "\(layout.id) \(index)")
                var point = start
                for stop in route.dropFirst() {
                    for _ in 0..<400 where point.distance(to: stop) > 0.02 {
                        let offset = stop - point, length = point.distance(to: stop)
                        point = map.move(from: point, by: offset * (min(0.1, length) / length))
                    }
                }
                #expect(room.contains(point), "\(layout.id) \(index)")
            }
        }
    }

    @Test func wallsStopThePerson() {
        let map = WalkMap(PlanGraph(level: Layouts.two49.levels[0]))
        let end = map.move(from: Point(2.4, 5), by: Point(0, 20))
        #expect(end.z < 6.6 && map.isFree(end))
        let side = map.move(from: Point(2.4, 5), by: Point(20, 0.3))
        #expect(side.x < 4.8 && map.isFree(side))
    }
}
