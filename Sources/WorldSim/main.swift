import AppKit

if CityIdol.runIfRequested() || PortraitStudio.runIfRequested() || CityShot.runIfRequested() || BattleTool.runIfRequested() || TimeTool.runIfRequested() || SoulTool.runIfRequested() || VenueTool.runIfRequested() || RainTool.runIfRequested() || SnowTool.runIfRequested() || KingTool.runIfRequested() { exit(0) }

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.regular)
application.run()
