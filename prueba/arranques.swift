import AppKit
setbuf(stdout, nil)
Timer.scheduledTimer(withTimeInterval: 9, repeats: false) { _ in print("VIVE", Store.shared.apps.count, NSApp.windows.map(\.frame.size)); exit(0) }
SweeepApp.main()
