import Foundation
import os

private let logger = Logger(subsystem: "satoru.SwiftUIBasicApp", category: "lifecycle")

struct DependencyFactory {
    static func makeUserIchi() -> UserIchiProtocol {
        #if DEBUG
        // 起動引数に "-simulation" が含まれている場合はモックを返す
        if ProcessInfo.processInfo.arguments.contains("-simulation") {
            // logger.info("🛠 [DependencyFactory] Injecting MockUserIchiManager (Simulation Mode)")
            return MockUserIchiManager()
        }
        #endif
        
        // logger.info("🌍 [DependencyFactory] Injecting UserIchiManager (Production Mode)")
        return UserIchiManager()
    }
}