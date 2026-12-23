import AppKit

/// The menu bar. Items with no target travel the responder chain, so the window gets View and
/// Window commands and the app delegate gets File > Open….
@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let name =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? ProcessInfo.processInfo.processName
        let windowMenu = submenu("Window") {
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
            item("Zoom", #selector(NSWindow.performZoom(_:)))
            NSMenuItem.separator()
            item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)))
        }
        NSApp.windowsMenu = windowMenu.submenu
        let menu = NSMenu()
        menu.items = [
            submenu(name) {
                item("About \(name)", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
                NSMenuItem.separator()
                item("Hide \(name)", #selector(NSApplication.hide(_:)), "h")
                item(
                    "Hide Others",
                    #selector(NSApplication.hideOtherApplications(_:)),
                    "h",
                    [.command, .option]
                )
                item("Show All", #selector(NSApplication.unhideAllApplications(_:)))
                NSMenuItem.separator()
                item("Quit \(name)", #selector(NSApplication.terminate(_:)), "q")
            },
            submenu("File") {
                item("Open…", #selector(AppDelegate.openDocument(_:)), "o")
                item("Close", #selector(NSWindow.performClose(_:)), "w")
            },
            submenu("View") {
                item(
                    "Enter Full Screen",
                    #selector(NSWindow.toggleFullScreen(_:)),
                    "f",
                    [.command, .control]
                )
            },
            windowMenu,
        ]
        return menu
    }

    private static func submenu(
        _ title: String,
        @MenuBuilder items: () -> [NSMenuItem]
    ) -> NSMenuItem {
        let submenu = NSMenu(title: title)
        submenu.items = items()
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    private static func item(
        _ title: String,
        _ action: Selector,
        _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        return item
    }
}

@resultBuilder
enum MenuBuilder {
    static func buildBlock(_ items: NSMenuItem...) -> [NSMenuItem] {
        items
    }
}
