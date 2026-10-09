import AppKit

/// Where Finder would put a new file: the folder of its front window, or the desktop when none is open.
enum FinderFolder {
    /// Blocks: call it off the main thread. The first call shows the Automation prompt for Finder and
    /// waits for the answer. Asks through osascript rather than NSAppleScript so the AppleScript runtime
    /// (about 14 MB) is never loaded into the launcher. Nil when access is denied, Finder does not answer
    /// within `timeout`, or the front window shows no folder (Recents, a search).
    static func insertionLocation(timeout: TimeInterval) -> URL? {
        let finder = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
        guard let target = finder.aeDesc,
              AEDeterminePermissionToAutomateTarget(target, typeWildCard, typeWildCard, true) == noErr else { return nil }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "tell application \"Finder\" to POSIX path of (insertion location as alias)"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        do { try p.run() } catch { return nil }
        if done.wait(timeout: .now() + timeout) == .timedOut {
            p.terminate()
            return nil
        }
        guard p.terminationStatus == 0,
              let path = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                  .trimmingCharacters(in: .newlines),
              !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}
