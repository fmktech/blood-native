import XCTest

/// Real synthesized touches on the installed app. A board is a 25-bit mask, bit = row * 5 + column.
final class TapTests: XCTestCase {
    struct State: Equatable, CustomStringConvertible {
        var board = 0, moves = -1, texts: [String] = []
        var description: String {
            let cells = (0..<25).map { (i: Int) -> String in
                (i > 0 && i % 5 == 0 ? "/" : "") + (board >> i & 1 == 1 ? "#" : ".")
            }
            return "moves=\(moves) \(cells.joined())"
        }
        static func == (a: State, b: State) -> Bool { a.board == b.board && a.moves == b.moves }
    }

    let app = XCUIApplication(bundleIdentifier: "dev.local.bloodlights")

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(app.buttons["New game"].waitForExistence(timeout: 10))
        touch(app.buttons["New game"])
        try expect(moves: 0)
    }

    func test1CornerEdgeCentre() throws {
        shoot("before")
        for (i, cell) in [(0, 0), (0, 2), (2, 2)].enumerated() {
            let old = try read()
            touch(cell.0, cell.1)
            try expect(old.board ^ mask(cell.0, cell.1), moves: i + 1)
        }
        shoot("after-tap")
    }

    func test2SameCellTwiceRestores() throws {
        let old = try read()
        touch(3, 1)
        try expect(old.board ^ mask(3, 1), moves: 1)
        touch(3, 1)
        try expect(old.board, moves: 2)
    }

    func test3NewGame() throws {
        touch(1, 1)
        try expect(moves: 1)
        let old = try read()
        touch(app.buttons["New game"])
        try expect(moves: 0)
        XCTAssertNotEqual(try read().board, old.board)
    }

    func test4RelaunchKeepsState() throws {
        for (i, cell) in [(0, 4), (2, 3), (4, 1)].enumerated() {
            touch(cell.0, cell.1)
            try expect(moves: i + 1)
        }
        let old = try read()
        app.terminate()
        XCTAssertEqual(app.state, .notRunning)
        app.launch()
        XCTAssertTrue(app.buttons["New game"].waitForExistence(timeout: 10))
        try expect(old.board, moves: old.moves)
    }

    func test5SolveAndWin() throws {
        var board = try read().board
        let cells = try XCTUnwrap(solve(board), "unsolvable board")
        for (i, cell) in cells.enumerated() {
            touch(cell / 5, cell % 5)
            board ^= mask(cell / 5, cell % 5)
            try expect(board, moves: i + 1)
        }
        let n = cells.count, texts = try read().texts
        XCTAssertTrue(app.staticTexts["Lights out! Solved in \(n) \(n == 1 ? "move" : "moves")"]
            .waitForExistence(timeout: 3), "texts: \(texts)")
        touch(2, 2)
        settle()
        XCTAssertEqual(try read(), State(board: 0, moves: n))
        shoot("won")
    }

    func test6DragDoesNotToggle() throws {
        let old = try read()
        let start = centre(app.buttons["Row 3, column 3"])
        for delta in [CGVector(dx: 12, dy: 0), CGVector(dx: 0, dy: 90)] {
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(delta))
            settle()
            XCTAssertEqual(try read(), old, "drag by \(delta)")
        }
        touch(2, 2) // The same spot does respond to a tap.
        try expect(old.board ^ mask(2, 2), moves: 1)
    }

    // MARK: Helpers

    func centre(_ e: XCUIElement) -> XCUICoordinate {
        e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }
    func touch(_ e: XCUIElement) { centre(e).tap() }
    func touch(_ r: Int, _ c: Int) { touch(app.buttons["Row \(r + 1), column \(c + 1)"]) }
    func settle() { Thread.sleep(forTimeInterval: 0.8) }

    func mask(_ r: Int, _ c: Int) -> Int {
        [(r, c), (r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)]
            .filter { 0..<5 ~= $0.0 && 0..<5 ~= $0.1 }
            .reduce(0) { $0 | 1 << ($1.0 * 5 + $1.1) }
    }

    /// The whole screen from one accessibility snapshot; throws unless all 25 cells are there once.
    func read() throws -> State {
        var state = State(), seen = 0, count = 0
        func walk(_ e: XCUIElementSnapshot) {
            let value = e.value.map { "\($0)" } ?? ""
            let n = e.label.split { !$0.isNumber }.compactMap { Int($0) }
            if e.elementType == .button, n.count == 2, e.label == "Row \(n[0]), column \(n[1])",
               value == "on" || value == "off" {
                let bit = 1 << ((n[0] - 1) * 5 + n[1] - 1)
                seen |= bit
                count += 1
                if value == "on" { state.board |= bit }
            } else if e.elementType == .staticText {
                state.texts.append(e.label)
                if e.label == "Moves" { state.moves = Int(value) ?? -1 }
            }
            e.children.forEach(walk)
        }
        walk(try app.snapshot())
        XCTAssertTrue(seen == 1 << 25 - 1 && count == 25, "saw \(count) cells")
        return state
    }

    /// Waits up to 3 s for the board (when given) and move count, then asserts them.
    func expect(_ board: Int? = nil, moves: Int, line: UInt = #line) throws {
        let deadline = Date() + 3
        var now = try read()
        while now != State(board: board ?? now.board, moves: moves), Date() < deadline { now = try read() }
        XCTAssertEqual(now, State(board: board ?? now.board, moves: moves), line: line)
        print("STATE \(now)")
    }

    /// Light chasing: try each first row, then clear every row from the one below it.
    func solve(_ start: Int) -> [Int]? {
        (0..<32).compactMap { first -> [Int]? in
            var board = start, taps: [Int] = []
            for cell in 0..<25 where cell < 5 ? first >> cell & 1 == 1 : board >> (cell - 5) & 1 == 1 {
                board ^= mask(cell / 5, cell % 5)
                taps.append(cell)
            }
            return board == 0 ? taps : nil
        }.min { $0.count < $1.count }
    }

    func shoot(_ name: String) {
        settle()
        let dir = ProcessInfo.processInfo.environment["SHOT_DIR"]!
        XCTAssertNoThrow(try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "\(dir)/\(name).png")))
    }
}
