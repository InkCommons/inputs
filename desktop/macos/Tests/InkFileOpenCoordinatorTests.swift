import AppKit

private final class FakeTarget: InkFileOpenTarget {
    var available = false
    var received: [[URL]] = []
    var completion: ((Bool) -> Void)?
    func openInkMLFiles(_ urls: [URL], completion: @escaping (Bool) -> Void) -> Bool {
        guard available else { return false }
        received.append(urls); self.completion = completion; return true
    }
}

@main struct InkFileOpenCoordinatorTests {
    static func main() {
        let coordinator = InkFileOpenCoordinator(noticesEnabled: false), target = FakeTarget()
        let a = URL(fileURLWithPath: "/tmp/a.inkml"), b = URL(fileURLWithPath: "/tmp/b.inkml")
        precondition(!coordinator.enqueue([URL(string: "https://example.com/a.inkml")!]))
        precondition(!coordinator.enqueue([URL(fileURLWithPath: "/tmp/not-ink.txt")]))
        precondition(coordinator.enqueue([a]) && coordinator.pendingCount == 1)
        coordinator.attach(target); precondition(target.received.isEmpty && coordinator.pendingCount == 1)
        target.available = true; coordinator.attach(target)
        precondition(target.received == [[a]] && coordinator.pendingCount == 0)
        precondition(coordinator.enqueue([b]) && coordinator.pendingCount == 1)
        target.completion?(true)
        precondition(target.received == [[a], [b]] && coordinator.pendingCount == 0)
        target.completion?(false)
        precondition(coordinator.pendingCount == 1, "A session change must keep the file request pending")
        coordinator.attach(target)
        precondition(target.received == [[a], [b], [b]] && coordinator.pendingCount == 0)
        coordinator.detach(target); target.completion?(true)
        print("Open With waits for an available target and serializes file batches")
    }
}
