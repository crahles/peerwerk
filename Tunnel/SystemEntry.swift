#if DIRECT_DISTRIBUTION
import Foundation
import NetworkExtension

@main
enum SystemEntry {
    static func main() {
        autoreleasepool { NEProvider.startSystemExtensionMode() }
        dispatchMain()
    }
}
#endif
