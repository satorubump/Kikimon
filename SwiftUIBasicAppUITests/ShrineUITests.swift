import XCTest

/// UIテスト専用のシミュレーション定数
struct TestSimulationConstants {
    static let scenarioFromStationWaypoints: [CLLocationCoordinate2D] = [
        CLLocationCoordinate2D(latitude: 35.6800, longitude: 139.7000),
        CLLocationCoordinate2D(latitude: 35.6810, longitude: 139.6990)
    ]
}

final class ShrineUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// 指定した要素が述語（Predicate）を満たすまで待機し、失敗時には現在の画面上の全テキストをログに出力する
    private func waitForCondition(_ element: XCUIElement, predicate: NSPredicate, timeout: TimeInterval = 10.0, errorMessage: String = "") -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        
        if result != .completed {
            print("\n❌ [UI Debug] Condition failed for element: \(element.description)")
            print("Reason: \(errorMessage)")
            print("--- Current Visible Static Texts ---")
            let count = app.staticTexts.count
            if count == 0 {
                print("No static texts found on screen.")
            } else {
                for index in 0..<count {
                    let text = app.staticTexts.element(boundBy: index)
                    print("\(index): \(text.label)")
                }
            }
            print("-----------------------------------\n")
        }
        return result == .completed
    }

    /// シナリオテスト：神社に接近し、到着した際に名前および詳細情報が表示されることを確認する
    func testApproachingShrineScenario() throws {
        app.launchArguments = [
            "-simulation", 
            "-simulateWalk"
        ]
        app.launch()

        // --- 検証フェーズ1: アプリの基本起動確認 ---
        let headerText = app.staticTexts["AR Shrine Guide"]
        let existsPredicate = NSPredicate(format: "exists == true")
        
        if !waitForCondition(headerText, predicate: existsPredicate, timeout: 15.0, errorMessage: "Header 'AR Shrine Guide' not found. App may have crashed or is showing a different screen.") {
            XCTFail("❌ [Error] アプリが起動せず、ヘッダーが表示されませんでした。")
        }

        // --- 検証フェーズ2: 距離表示の出現待ち ---
        let distanceText = app.staticTexts["navDistance"]
        if !waitForCondition(distanceText, predicate: existsPredicate, timeout: 15.0, errorMessage: "'navDistance' label not found. ShrineManager might not have identified a shrine.") {
            XCTFail("ナビゲーションの距離表示が表示されませんでした。")
        }

        let initialDistanceValue = distanceText.label
        print("🚀 Start Distance: \(initialDistanceValue)")

        // --- 検証フェーズ3: 移動の確認 ---
        let movingPredicate = NSPredicate(format: "label != %@", initialDistanceValue)
        if !waitForCondition(distanceText, predicate: movingPredicate, timeout: 30.0, errorMessage: "Distance value did not change. Simulation might be frozen.") {
            XCTFail("シミュレーションにより距離が変化しているべきですが、値が変わっていません。")
        }
        
        let midDistanceValue = distanceText.label
        print("🚶 Mid Distance (Detected change): \(midDistanceValue)")

        // --- 検証フェーズ4: 到着確認（詳細情報の検証） ---
        print("🎯 Waiting for arrival at shrine...")
        let shrineNameText = app.staticTexts["shrineName"]
        
        let arrivedPredicate = NSPredicate(format: "exists == true AND label != ''")
        if !waitForCondition(shrineNameText, predicate: arrivedPredicate, timeout: 100.0, errorMessage: "Shrine name did not appear. User might not have reached the destination.") {
            XCTFail("神社に到着し、名前が表示されるべきです。")
        }
        
        print("✅ Arrival Confirmed! Shrine Name: \(shrineNameText.label)")

        // 到着後の詳細項目（アクセシビリティ識別子）が表示されているかを確認
        let expectedLabels = [
            "label_founding",
            "label_deities",
            "label_sacred_object",
            "label_episode"
        ]

        for label in expectedLabels {
            let detailText = app.staticTexts[label]
            if !waitForCondition(detailText, predicate: existsPredicate, timeout: 5.0, errorMessage: "Detail label '\(label)' not found.") {
                XCTFail("神社詳細の項目 '\(label)' が表示されていません。")
            }
            print("✅ Found detail label: \(label)")
        }

        print("⏳ Staying at destination for 15 seconds to verify stability...")
        Thread.sleep(forTimeInterval: 15.0)
    }
}
