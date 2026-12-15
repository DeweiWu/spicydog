import AppKit
let path = URL(fileURLWithPath: CommandLine.arguments[1]).path
guard let image = NSImage(contentsOfFile: CommandLine.arguments[2]),
      NSWorkspace.shared.setIcon(image, forFile: path, options: []) else { exit(1) }
