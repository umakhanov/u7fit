import SwiftUI

/// Generated from /home/claude/ranks/map.py — body map in a 200×420 box. group nil = neutral body.
struct MapShape {
    var group: MuscleGroup?
    var ellipse: CGRect? = nil
    var points: [CGPoint] = []
    init(group: MuscleGroup?, ellipse: CGRect) { self.group = group; self.ellipse = ellipse }
    init(group: MuscleGroup?, points: [CGPoint]) { self.group = group; self.points = points }
}

enum BodyMap {
    static let front: [MapShape] = [
        MapShape(group: nil, ellipse: CGRect(x: 81, y: 7, width: 38, height: 46)),
        MapShape(group: nil, points: [CGPoint(x: 91, y: 50), CGPoint(x: 109, y: 50), CGPoint(x: 111, y: 70), CGPoint(x: 89, y: 70)]),
        MapShape(group: nil, points: [CGPoint(x: 70, y: 74), CGPoint(x: 130, y: 74), CGPoint(x: 136, y: 118), CGPoint(x: 127, y: 210), CGPoint(x: 73, y: 210), CGPoint(x: 64, y: 118)]),
        MapShape(group: nil, points: [CGPoint(x: 52, y: 80), CGPoint(x: 70, y: 82), CGPoint(x: 66, y: 150), CGPoint(x: 60, y: 206), CGPoint(x: 42, y: 204), CGPoint(x: 44, y: 148)]),
        MapShape(group: nil, points: [CGPoint(x: 156, y: 148), CGPoint(x: 158, y: 204), CGPoint(x: 140, y: 206), CGPoint(x: 134, y: 150), CGPoint(x: 130, y: 82), CGPoint(x: 148, y: 80)]),
        MapShape(group: nil, points: [CGPoint(x: 73, y: 206), CGPoint(x: 100, y: 212), CGPoint(x: 99, y: 300), CGPoint(x: 93, y: 402), CGPoint(x: 77, y: 402), CGPoint(x: 69, y: 300)]),
        MapShape(group: nil, points: [CGPoint(x: 131, y: 300), CGPoint(x: 123, y: 402), CGPoint(x: 107, y: 402), CGPoint(x: 101, y: 300), CGPoint(x: 100, y: 212), CGPoint(x: 127, y: 206)]),
        MapShape(group: nil, ellipse: CGRect(x: 43, y: 207, width: 14, height: 22)),
        MapShape(group: nil, ellipse: CGRect(x: 143, y: 207, width: 14, height: 22)),
        MapShape(group: nil, points: [CGPoint(x: 76, y: 400), CGPoint(x: 94, y: 400), CGPoint(x: 96, y: 412), CGPoint(x: 72, y: 412)]),
        MapShape(group: nil, points: [CGPoint(x: 128, y: 412), CGPoint(x: 104, y: 412), CGPoint(x: 106, y: 400), CGPoint(x: 124, y: 400)]),
        MapShape(group: .traps, points: [CGPoint(x: 80, y: 74), CGPoint(x: 92, y: 62), CGPoint(x: 97, y: 72), CGPoint(x: 86, y: 78)]),
        MapShape(group: .traps, points: [CGPoint(x: 114, y: 78), CGPoint(x: 103, y: 72), CGPoint(x: 108, y: 62), CGPoint(x: 120, y: 74)]),
        MapShape(group: .shoulders, ellipse: CGRect(x: 49, y: 77, width: 30, height: 30)),
        MapShape(group: .shoulders, ellipse: CGRect(x: 121, y: 77, width: 30, height: 30)),
        MapShape(group: .chest, points: [CGPoint(x: 98, y: 80), CGPoint(x: 98, y: 122), CGPoint(x: 85, y: 127), CGPoint(x: 72, y: 119), CGPoint(x: 69, y: 101), CGPoint(x: 77, y: 84)]),
        MapShape(group: .chest, points: [CGPoint(x: 123, y: 84), CGPoint(x: 131, y: 101), CGPoint(x: 128, y: 119), CGPoint(x: 115, y: 127), CGPoint(x: 102, y: 122), CGPoint(x: 102, y: 80)]),
        MapShape(group: .biceps, ellipse: CGRect(x: 46.5, y: 109, width: 17.0, height: 38)),
        MapShape(group: .biceps, ellipse: CGRect(x: 136.5, y: 109, width: 17.0, height: 38)),
        MapShape(group: .forearms, points: [CGPoint(x: 47, y: 150), CGPoint(x: 60, y: 150), CGPoint(x: 57, y: 200), CGPoint(x: 44, y: 198)]),
        MapShape(group: .forearms, points: [CGPoint(x: 156, y: 198), CGPoint(x: 143, y: 200), CGPoint(x: 140, y: 150), CGPoint(x: 153, y: 150)]),
        MapShape(group: .abs, points: [CGPoint(x: 88, y: 128), CGPoint(x: 98, y: 128), CGPoint(x: 98, y: 146), CGPoint(x: 88, y: 146)]),
        MapShape(group: .abs, points: [CGPoint(x: 112, y: 146), CGPoint(x: 102, y: 146), CGPoint(x: 102, y: 128), CGPoint(x: 112, y: 128)]),
        MapShape(group: .abs, points: [CGPoint(x: 88, y: 150), CGPoint(x: 98, y: 150), CGPoint(x: 98, y: 168), CGPoint(x: 88, y: 168)]),
        MapShape(group: .abs, points: [CGPoint(x: 112, y: 168), CGPoint(x: 102, y: 168), CGPoint(x: 102, y: 150), CGPoint(x: 112, y: 150)]),
        MapShape(group: .abs, points: [CGPoint(x: 88, y: 172), CGPoint(x: 98, y: 172), CGPoint(x: 98, y: 190), CGPoint(x: 88, y: 190)]),
        MapShape(group: .abs, points: [CGPoint(x: 112, y: 190), CGPoint(x: 102, y: 190), CGPoint(x: 102, y: 172), CGPoint(x: 112, y: 172)]),
        MapShape(group: .abs, ellipse: CGRect(x: 73, y: 141, width: 12, height: 44)),
        MapShape(group: .abs, ellipse: CGRect(x: 115, y: 141, width: 12, height: 44)),
        MapShape(group: .quads, points: [CGPoint(x: 76, y: 214), CGPoint(x: 98, y: 219), CGPoint(x: 96, y: 290), CGPoint(x: 89, y: 304), CGPoint(x: 76, y: 300), CGPoint(x: 70, y: 252)]),
        MapShape(group: .quads, points: [CGPoint(x: 130, y: 252), CGPoint(x: 124, y: 300), CGPoint(x: 111, y: 304), CGPoint(x: 104, y: 290), CGPoint(x: 102, y: 219), CGPoint(x: 124, y: 214)]),
        MapShape(group: .calves, points: [CGPoint(x: 77, y: 318), CGPoint(x: 90, y: 320), CGPoint(x: 88, y: 382), CGPoint(x: 80, y: 382)]),
        MapShape(group: .calves, points: [CGPoint(x: 120, y: 382), CGPoint(x: 112, y: 382), CGPoint(x: 110, y: 320), CGPoint(x: 123, y: 318)])
    ]
    static let back: [MapShape] = [
        MapShape(group: nil, ellipse: CGRect(x: 81, y: 7, width: 38, height: 46)),
        MapShape(group: nil, points: [CGPoint(x: 91, y: 50), CGPoint(x: 109, y: 50), CGPoint(x: 111, y: 70), CGPoint(x: 89, y: 70)]),
        MapShape(group: nil, points: [CGPoint(x: 70, y: 74), CGPoint(x: 130, y: 74), CGPoint(x: 136, y: 118), CGPoint(x: 127, y: 210), CGPoint(x: 73, y: 210), CGPoint(x: 64, y: 118)]),
        MapShape(group: nil, points: [CGPoint(x: 52, y: 80), CGPoint(x: 70, y: 82), CGPoint(x: 66, y: 150), CGPoint(x: 60, y: 206), CGPoint(x: 42, y: 204), CGPoint(x: 44, y: 148)]),
        MapShape(group: nil, points: [CGPoint(x: 156, y: 148), CGPoint(x: 158, y: 204), CGPoint(x: 140, y: 206), CGPoint(x: 134, y: 150), CGPoint(x: 130, y: 82), CGPoint(x: 148, y: 80)]),
        MapShape(group: nil, points: [CGPoint(x: 73, y: 206), CGPoint(x: 100, y: 212), CGPoint(x: 99, y: 300), CGPoint(x: 93, y: 402), CGPoint(x: 77, y: 402), CGPoint(x: 69, y: 300)]),
        MapShape(group: nil, points: [CGPoint(x: 131, y: 300), CGPoint(x: 123, y: 402), CGPoint(x: 107, y: 402), CGPoint(x: 101, y: 300), CGPoint(x: 100, y: 212), CGPoint(x: 127, y: 206)]),
        MapShape(group: nil, ellipse: CGRect(x: 43, y: 207, width: 14, height: 22)),
        MapShape(group: nil, ellipse: CGRect(x: 143, y: 207, width: 14, height: 22)),
        MapShape(group: nil, points: [CGPoint(x: 76, y: 400), CGPoint(x: 94, y: 400), CGPoint(x: 96, y: 412), CGPoint(x: 72, y: 412)]),
        MapShape(group: nil, points: [CGPoint(x: 128, y: 412), CGPoint(x: 104, y: 412), CGPoint(x: 106, y: 400), CGPoint(x: 124, y: 400)]),
        MapShape(group: .traps, points: [CGPoint(x: 80, y: 74), CGPoint(x: 100, y: 64), CGPoint(x: 120, y: 74), CGPoint(x: 111, y: 108), CGPoint(x: 100, y: 118), CGPoint(x: 89, y: 108)]),
        MapShape(group: .shoulders, ellipse: CGRect(x: 50, y: 78, width: 28, height: 28)),
        MapShape(group: .shoulders, ellipse: CGRect(x: 122, y: 78, width: 28, height: 28)),
        MapShape(group: .back, points: [CGPoint(x: 87, y: 106), CGPoint(x: 98, y: 122), CGPoint(x: 98, y: 178), CGPoint(x: 88, y: 184), CGPoint(x: 73, y: 150), CGPoint(x: 70, y: 112)]),
        MapShape(group: .back, points: [CGPoint(x: 130, y: 112), CGPoint(x: 127, y: 150), CGPoint(x: 112, y: 184), CGPoint(x: 102, y: 178), CGPoint(x: 102, y: 122), CGPoint(x: 113, y: 106)]),
        MapShape(group: .back, points: [CGPoint(x: 91, y: 184), CGPoint(x: 109, y: 184), CGPoint(x: 109, y: 206), CGPoint(x: 91, y: 206)]),
        MapShape(group: .triceps, ellipse: CGRect(x: 46.5, y: 107, width: 17.0, height: 38)),
        MapShape(group: .triceps, ellipse: CGRect(x: 136.5, y: 107, width: 17.0, height: 38)),
        MapShape(group: .forearms, points: [CGPoint(x: 47, y: 150), CGPoint(x: 60, y: 150), CGPoint(x: 57, y: 200), CGPoint(x: 44, y: 198)]),
        MapShape(group: .forearms, points: [CGPoint(x: 156, y: 198), CGPoint(x: 143, y: 200), CGPoint(x: 140, y: 150), CGPoint(x: 153, y: 150)]),
        MapShape(group: .glutes, ellipse: CGRect(x: 72, y: 210, width: 28, height: 34)),
        MapShape(group: .glutes, ellipse: CGRect(x: 100, y: 210, width: 28, height: 34)),
        MapShape(group: .hamstrings, points: [CGPoint(x: 74, y: 248), CGPoint(x: 98, y: 248), CGPoint(x: 96, y: 302), CGPoint(x: 79, y: 304), CGPoint(x: 72, y: 274)]),
        MapShape(group: .hamstrings, points: [CGPoint(x: 128, y: 274), CGPoint(x: 121, y: 304), CGPoint(x: 104, y: 302), CGPoint(x: 102, y: 248), CGPoint(x: 126, y: 248)]),
        MapShape(group: .calves, ellipse: CGRect(x: 76, y: 313, width: 18, height: 50)),
        MapShape(group: .calves, ellipse: CGRect(x: 106, y: 313, width: 18, height: 50))
    ]
}
