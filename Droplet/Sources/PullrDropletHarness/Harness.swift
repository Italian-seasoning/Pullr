import DroppyKit
import DroppyKitHarness
import PullrDroplet

@main
struct Harness: DropletHarnessApp {
    static func makeDroplet() -> any Droplet { PullrDroplet() }
}
