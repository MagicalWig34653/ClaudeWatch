// Accessibility helper for the HIG audit (CI only).
//   hig-ax dump | press <text> | set <text> <value> | select <text>
// <text> matches title, description, help, value or placeholder of an element.
import AppKit
import ApplicationServices

let arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first,
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: ProcessInfo.processInfo.environment["AX_BUNDLE"] ?? "com.claudewatch.ClaudeWatch").first else {
    print("no command or app not running")
    exit(1)
}
app.activate(options: [])
usleep(700_000)

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func text(_ element: AXUIElement, _ name: String) -> String? {
    attribute(element, name) as? String
}

func children(_ element: AXUIElement) -> [AXUIElement] {
    attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
}

let names = [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute, kAXValueAttribute, "AXPlaceholderValue"]

func walk(_ element: AXUIElement, _ depth: Int, _ visit: (AXUIElement, Int) -> Bool) -> Bool {
    if visit(element, depth) { return true }
    if depth > 30 { return false }
    for child in children(element) where walk(child, depth + 1, visit) { return true }
    return false
}

let root = AXUIElementCreateApplication(app.processIdentifier)
let windows = attribute(root, kAXWindowsAttribute) as? [AXUIElement] ?? []

if command == "dump" {
    for window in windows {
        _ = walk(window, 0) { element, depth in
            var line = String(repeating: " ", count: depth) + (text(element, kAXRoleAttribute) ?? "?")
            for name in names {
                if let value = text(element, name), !value.isEmpty {
                    line += " \(name)=\"\(value.prefix(80))\""
                }
            }
            var size = CGSize.zero
            if let value = attribute(element, kAXSizeAttribute), AXValueGetValue(value as! AXValue, .cgSize, &size) {
                line += " \(Int(size.width))x\(Int(size.height))"
            }
            print(line)
            return false
        }
    }
    exit(0)
}

guard arguments.count > 1 else { exit(64) }
let wanted = arguments[1]
for window in windows {
    let found = walk(window, 0) { element, _ in
        guard names.contains(where: { text(element, $0) == wanted }) else { return false }
        switch command {
        case "press":
            return AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
        case "set":
            AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            return AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, arguments[2] as CFString) == .success
        default:
            return false
        }
    }
    if found {
        print("\(command) ok: \(wanted)")
        exit(0)
    }
}
print("not found: \(wanted)")
exit(1)
