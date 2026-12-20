import Foundation
import AtticKit

// Attic                              the app
// Attic --snapshot <out> <fixture>   render each section to PNG from a fixture library (no Photos access)
// Attic --make-fixture <dir>         write the synthetic test library
// Attic --make-icon <file.png>       render the 1024 px app icon
// Attic --make-demo <dir>            write the illustrated demo library (README screenshots)
// Attic --make-social <file.png>     render the repo's link preview
// Attic --bench [photos]             time the slow parts on a made-up library (default 20000)
// Attic --privacy-check              try to reach the internet; exit 0 if macOS blocks it
// Attic --export-check               export a demo event inside Pictures, then remove it
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot"), args.count > i + 2 {
    Snapshot.run(out: URL(fileURLWithPath: args[i + 1]), fixture: URL(fileURLWithPath: args[i + 2]))
} else if let i = args.firstIndex(of: "--make-fixture"), args.count > i + 1 {
    do { print(try Fixture.make(at: URL(fileURLWithPath: args[i + 1])).path) } catch { print(error); exit(1) }
} else if let i = args.firstIndex(of: "--make-demo"), args.count > i + 1 {
    do { print(try Demo.make(at: URL(fileURLWithPath: args[i + 1])).path) } catch { print(error); exit(1) }
} else if let i = args.firstIndex(of: "--make-icon"), args.count > i + 1 {
    MainActor.assumeIsolated { do { try Icon.png(to: URL(fileURLWithPath: args[i + 1])) } catch { print(error); exit(1) } }
} else if let i = args.firstIndex(of: "--make-social"), args.count > i + 1 {
    MainActor.assumeIsolated { do { try Icon.social(to: URL(fileURLWithPath: args[i + 1])) } catch { print(error); exit(1) } }
} else if let i = args.firstIndex(of: "--bench") {
    let n = args.count > i + 1 ? Int(args[i + 1]) ?? 0 : 20_000
    guard n >= 100 else { print("usage: Attic --bench [photos], at least 100"); exit(2) }
    do { try MainActor.assumeIsolated { try Bench.run(photos: n) } } catch { print(error); exit(1) }
} else if args.contains("--privacy-check") {
    exit(PrivacyCheck.run())
} else if args.contains("--export-check") {
    Task { @MainActor in
        do { try await PrivacyCheck.export(); print("export: works"); exit(0) } catch { print("export: FAILED, \(error)"); exit(1) }
    }
    RunLoop.main.run()
} else {
    AtticApp.main()
}
