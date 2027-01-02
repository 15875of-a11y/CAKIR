#if DEBUG
import UIKit

/// What PencilKit's own recognisers do while a finger is held on a page, written to the file `-holdLog` names.
@MainActor
final class HoldLog: NSObject {
    static let shared = HoldLog()

    private let path = LaunchOptions.value("-holdLog")
    private var lines: [String] = []
    private var watched: [UIGestureRecognizer] = []
    private var states: [ObjectIdentifier: Int] = [:]
    private var menus: Set<String> = []
    private var start: CFTimeInterval = 0
    private var link: CADisplayLink?

    /// From the touch that may become a hold, for three seconds.
    func watch(_ view: UIView) {
        guard path != nil, link == nil else { return }
        start = CACurrentMediaTime()
        watched = []
        states = [:]
        menus = []
        lines.append("== touch down")
        collect(view)
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func collect(_ view: UIView) {
        let kind = String(describing: type(of: view))
        for interaction in view.interactions { lines.append("   interaction \(type(of: interaction)) on \(kind)") }
        for recognizer in view.gestureRecognizers ?? [] {
            watched.append(recognizer)
            recognizer.addTarget(self, action: #selector(fired))
            lines.append("   on \(kind): \(recognizer)")
        }
        view.subviews.forEach { collect($0) }
    }

    private func note(_ text: String) {
        lines.append(String(format: "%.3f ", CACurrentMediaTime() - start) + text)
    }

    private func name(_ recognizer: UIGestureRecognizer) -> String {
        let on = recognizer.view.map { String(describing: type(of: $0)) } ?? "-"
        return "\(type(of: recognizer)) \(recognizer.name ?? "-") on \(on) state \(recognizer.state.rawValue)"
    }

    @objc private func fired(_ recognizer: UIGestureRecognizer) { note("fired \(name(recognizer))") }

    @objc private func tick() {
        for recognizer in watched {
            let id = ObjectIdentifier(recognizer), now = recognizer.state.rawValue
            guard states[id, default: 0] != now else { continue }
            states[id] = now
            note("state \(name(recognizer))")
        }
        var open: Set<String> = []
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] { findMenus(window, into: &open) }
        }
        if open != menus {
            menus = open
            note("menus \(open.sorted())")
        }
        guard CACurrentMediaTime() - start > 3, let path else { return }
        link?.invalidate()
        link = nil
        for recognizer in watched { recognizer.removeTarget(self, action: #selector(fired)) }
        try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }

    private func findMenus(_ view: UIView, into open: inout Set<String>) {
        let kind = String(describing: type(of: view))
        if kind.contains("EditMenu") || kind.contains("Callout") { open.insert(kind) }
        for child in view.subviews { findMenus(child, into: &open) }
    }
}
#endif
