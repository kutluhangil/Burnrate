/// The spending of each day as a row of houses: a house is as tall as its day beside the busiest
/// one, and its windows are lit in the colours of the tools that spent.
struct Skyline: Equatable {
    static let cols = 46
    static let rows = 13
    /// The columns the houses share, whatever the number of days.
    private static let built = 42
    private static let margin = 2

    enum Ink: Equatable { case wall, roof, today, window(String) }
    struct Dot: Equatable { let x: Int, y: Int, ink: Ink }

    /// The dots of every house, day by day. Rows count from the top; a day without use has none.
    let houses: [[Dot]]
    private let width: Int

    init(days: [LiteBoard.DayBar]) {
        let width = max(Self.built / max(days.count, 1), 1)
        let peak = days.map(\.value).max() ?? 0
        self.width = width
        houses = days.enumerated().map { i, day in
            guard day.value > 0, peak > 0 else { return [] }
            let height = max(Int((day.value / peak * Double(Self.rows)).rounded()), 2)
            let floors = LiteBoard.dots(day, peak: day.value, rows: height - 1).flatMap { Array(repeating: $0.id, count: $0.dots) }
            return (0..<height).flatMap { floor in
                (0..<width).map { column in
                    let ink: Ink = if floor == height - 1 {
                        i == days.count - 1 ? .today : .roof
                    } else if width > 1, column == width / 2 || (floor * 3 + column * 2 + i).isMultiple(of: 7) {
                        .wall
                    } else {
                        .window(floors[floor])
                    }
                    return Dot(x: Self.margin + i * width + column, y: Self.rows - 1 - floor, ink: ink)
                }
            }
        }
    }

    /// The day whose house stands on a column.
    func day(atColumn x: Int) -> Int? {
        guard x >= Self.margin else { return nil }
        let day = (x - Self.margin) / width
        return houses.indices.contains(day) ? day : nil
    }
}
