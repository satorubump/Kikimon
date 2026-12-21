import UIKit
import os

private let logger = Logger(subsystem: "satoru.SwiftUIBasicApp", category: "lifecycle")

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    static var orientationLock = UIInterfaceOrientationMask.portrait

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // AdMob初期化 (Mock)
        AdsManager.shared.initialize()

        // logger.notice("Version Alpha 1")
        // logger.info("🔍 [AppDelegate] All Launch Arguments: \(ProcessInfo.processInfo.arguments)")
        
        // 1. DependencyFactory を使用して最適な位置情報プロバイダーを生成
        let userIchi = DependencyFactory.makeUserIchi()
        
        // 2. 各マネージャーに注入 (唯一の真実である UserIchi を共有)
        LocationManager.shared.configure(userIchi: userIchi)
        
        // 3. ShrineManager の設定
        var dbURL: URL? = nil
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-dbFile"), index + 1 < args.count {
            let dbFileName = args[index + 1]
            dbURL = Bundle.main.url(forResource: dbFileName, withExtension: "json")
            // logger.info("🛠 [AppDelegate] Configuring ShrineManager with specified database: \(dbFileName)")
        } else if userIchi is MockUserIchiManager {
            dbURL = Bundle.main.url(forResource: "shrine_database_mock", withExtension: "json")
            // logger.info("🛠 [AppDelegate] Configuring ShrineManager with default mock database")
        } else {
            // logger.info("🌍 [AppDelegate] Configuring ShrineManager with production database")
        }
        ShrineManager.shared.configure(databaseURL: dbURL, userIchi: userIchi)

        // 4. シミュレーターである場合、自動的に走行を開始させる
        if let simulationManager = userIchi as? MockUserIchiManager {
            // シミュレーションモードを有効にし、実機センサーによる方位上書きを防ぐ
            LocationManager.shared.isSimulationMode = true
            // logger.notice("🚀 [AppDelegate] Starting automatic simulation walk...")
            simulationManager.startSimulation()
        }
        
        return true
    }


    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return AppDelegate.orientationLock
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}
