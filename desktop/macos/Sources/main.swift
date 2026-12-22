import AppKit
import InputMethodKit

let application = NSApplication.shared
let fileCoordinator = InkFileOpenCoordinator.shared
application.delegate = fileCoordinator
let connection = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as! String
let identifier = Bundle.main.bundleIdentifier!
let inputServer = IMKServer(name: connection, bundleIdentifier: identifier)
if inputServer == nil {
    fputs("Could not start InputMethodKit server\n", stderr)
    exit(1)
}
application.run()
