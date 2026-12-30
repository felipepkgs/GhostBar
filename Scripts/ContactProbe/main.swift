import Foundation

let reader = TouchPositionReader.shared
var peak = 0
var downs = 0
var releases = 0
var moves = 0
var previous: Float?
reader.onTouch = { x, count in
    peak = max(peak, count)
    if count == 0 {
        if previous != nil { releases += 1 }
        previous = nil
    } else {
        if let previous {
            if abs(previous - x) > 0.001 { moves += 1 }
        } else {
            downs += 1
        }
        previous = x
    }
}
reader.start()
if let reason = reader.unavailableReason {
    print(reason)
    exit(1)
}
print("Observing Touch Bar for 10 seconds. Native actions remain enabled.")
RunLoop.main.run(until: Date(timeIntervalSinceNow: 10))
reader.stop()
print("downs", downs, "moves", moves, "releases", releases, "peak count", peak)
