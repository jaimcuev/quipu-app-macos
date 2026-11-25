import AVFoundation
import XCTest

final class QuipuUITests: XCTestCase {
    @MainActor
    func testOrganizationChartRemainsReachableAfterOpeningMeeting() throws {
        let token = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUIOrganization-\(token)")
        let suite = "com.morph.Quipu.UITests.\(token)"
        let organizationID = UUID().uuidString
        let projectID = UUID().uuidString
        let meetingID = UUID().uuidString
        let folder = root.appendingPathComponent("sessions").appendingPathComponent(meetingID)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: [["id": organizationID, "name": "Example Organization"]]).write(to: root.appendingPathComponent("organizations.json"))
        try JSONSerialization.data(withJSONObject: [["id": projectID, "name": "Example Project", "organizationID": organizationID]]).write(to: root.appendingPathComponent("projects.json"))
        let metadata: [String: Any] = ["id": meetingID, "projectID": projectID, "title": "Example Meeting", "startedAt": "2026-01-01T12:00:00Z", "duration": 1, "participants": [], "status": "completed"]
        try JSONSerialization.data(withJSONObject: metadata).write(to: folder.appendingPathComponent("metadata.json"))
        let app = XCUIApplication()
        app.launchEnvironment["QUIPU_UI_TEST_ROOT"] = root.path
        app.launchEnvironment["QUIPU_UI_TEST_DEFAULTS"] = suite
        defer {
            app.terminate()
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        app.launch()
        let organization = app.staticTexts["Example Organization"].firstMatch
        XCTAssertTrue(organization.waitForExistence(timeout: 15))
        organization.click()
        XCTAssertTrue(app.buttons["shareOrganizationButton"].waitForExistence(timeout: 5))
        let meeting = app.staticTexts["Example Meeting"].firstMatch
        XCTAssertTrue(meeting.waitForExistence(timeout: 5))
        meeting.click()
        XCTAssertTrue(app.buttons["organizationChartButton"].waitForExistence(timeout: 5))
        app.buttons["organizationChartButton"].click()
        XCTAssertTrue(app.buttons["shareOrganizationButton"].waitForExistence(timeout: 5))
    }
    @MainActor
    func testRenamingOrganizationPersists() throws {
        let token = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUIRename-\(token)")
        let suite = "com.morph.Quipu.UITests.\(token)"
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let organizationID = UUID().uuidString
        try JSONSerialization.data(withJSONObject: [["id": organizationID, "name": "Original Organization"]])
            .write(to: root.appendingPathComponent("organizations.json"))
        let app = XCUIApplication()
        app.launchEnvironment["QUIPU_UI_TEST_ROOT"] = root.path
        app.launchEnvironment["QUIPU_UI_TEST_DEFAULTS"] = suite
        app.launchArguments += ["-interfaceLanguage", "en"]
        defer {
            app.terminate()
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        app.launch()
        let original = app.staticTexts["Original Organization"].firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 15))
        original.click()
        let rename = app.buttons["renameOrganizationButton"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        rename.click()
        let name = app.textFields["Organization name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeKey("a", modifierFlags: .command)
        name.typeText("Renamed Organization")
        app.buttons["Save"].click()
        XCTAssertTrue(app.staticTexts["Renamed Organization"].firstMatch.waitForExistence(timeout: 5))
        let data = try Data(contentsOf: root.appendingPathComponent("organizations.json"))
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("Renamed Organization"))
    }

    @MainActor
    func testJoinReviewShowsBothProfilesAndRequiresConflictResolution() throws {
        let token = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUIJoin-\(token)")
        let suite = "com.morph.Quipu.UITests.\(token)"
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let organizationID = UUID().uuidString
        let personID = UUID().uuidString
        try JSONSerialization.data(withJSONObject: [["id": organizationID, "name": "BCP"]])
            .write(to: root.appendingPathComponent("organizations.json"))
        let person: [String: Any] = ["id": personID, "name": "Ana Example", "role": "Engineer", "department": "", "email": "ana@example.test", "linkedinURL": "", "notes": "", "customValues": []]
        try JSONSerialization.data(withJSONObject: [["id": organizationID, "people": [person], "customFields": []]])
            .write(to: root.appendingPathComponent("organization-directories.json"))
        let app = XCUIApplication()
        app.launchEnvironment["QUIPU_UI_TEST_ROOT"] = root.path
        app.launchEnvironment["QUIPU_UI_TEST_DEFAULTS"] = suite
        app.launchEnvironment["QUIPU_UI_TEST_JOIN"] = "1"
        app.launchArguments += ["-interfaceLanguage", "en"]
        defer {
            app.terminate()
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        app.launch()
        let organization = app.popUpButtons["joinOrganizationPicker"]
        XCTAssertTrue(organization.waitForExistence(timeout: 15))
        organization.click()
        app.menuItems["BCP"].click()
        let personPicker = app.popUpButtons["joinPerson-\(personID)"]
        XCTAssertTrue(personPicker.waitForExistence(timeout: 5))
        personPicker.click()
        let match = app.menuItems.matching(NSPredicate(format: "label CONTAINS %@", "ana@example.test")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        match.click()
        let confirm = app.buttons["confirmOrganizationJoin"]
        XCTAssertFalse(confirm.isEnabled)
        let localRole = app.radioButtons.matching(NSPredicate(format: "label CONTAINS %@", "Engineer")).firstMatch
        XCTAssertTrue(localRole.waitForExistence(timeout: 5))
        localRole.click()
        XCTAssertTrue(confirm.isEnabled)
        app.buttons["cancelOrganizationJoin"].click()
    }

    @MainActor
    func testRecordingSetupAccessibility() throws {
        let token = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUIAccessibility-\(token)")
        let suite = "com.morph.Quipu.UITests.\(token)"
        let app = XCUIApplication()
        app.launchEnvironment["QUIPU_UI_TEST_ROOT"] = root.path
        app.launchEnvironment["QUIPU_UI_TEST_DEFAULTS"] = suite
        app.launchArguments += ["-interfaceLanguage", "en"]
        defer {
            app.terminate()
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        app.launch()
        let newRecording = app.buttons["newRecording"]
        XCTAssertTrue(newRecording.waitForExistence(timeout: 15))
        newRecording.click()
        XCTAssertTrue(app.buttons["startRecording"].waitForExistence(timeout: 5))
        // The modal disables the window behind it; containers in that background are not
        // interactive controls. Audit descriptions on the active controls only.
        try app.performAccessibilityAudit(for: .sufficientElementDescription) { issue in
            guard let element = issue.element else { return false }
            return !element.isEnabled || element.elementType == .group || element.elementType == .outline
        }
    }

    @MainActor
    func testStartsAndStopsWithSyntheticCapture() throws {
        let token = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUIRecord-\(token)")
        let suite = "com.morph.Quipu.UITests.\(token)"
        let app = XCUIApplication()
        app.launchEnvironment["QUIPU_UI_TEST_ROOT"] = root.path
        app.launchEnvironment["QUIPU_UI_TEST_DEFAULTS"] = suite
        app.launchArguments += ["-interfaceLanguage", "en", "-liveTranscriptionProvider", ""]
        defer {
            app.terminate()
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        app.launch()
        let newRecording = app.buttons["newRecording"]
        XCTAssertTrue(newRecording.waitForExistence(timeout: 15))
        newRecording.click()
        let title = app.textFields["recordingTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.click()
        title.typeText("SyntheticRecording")
        app.checkBoxes["recordingConsent"].click()
        app.buttons["startRecording"].click()
        let stop = app.buttons["stopRecording"]
        XCTAssertTrue(stop.waitForExistence(timeout: 15))
        stop.click()
        XCTAssertTrue(app.buttons["processRecording"].waitForExistence(timeout: 15))
        let sessions = root.appendingPathComponent("sessions")
        let folders = try FileManager.default.contentsOfDirectory(at: sessions, includingPropertiesForKeys: nil)
        let folder = try XCTUnwrap(folders.first { UUID(uuidString: $0.lastPathComponent) != nil })
        let data = try Data(contentsOf: folder.appendingPathComponent("metadata.json"))
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(saved["title"] as? String, "SyntheticRecording")
        XCTAssertEqual(saved["status"] as? String, "readyToProcess")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("microphone.m4a").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("system-audio.m4a").path))
    }

    @MainActor
    func testProcessesSingleSyntheticTrackWithTestProvider() throws {
        let token = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUIProcess-\(token)")
        let suite = "com.morph.Quipu.UITests.\(token)"
        let id = UUID().uuidString
        let folder = root.appendingPathComponent("sessions").appendingPathComponent(id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        do {
            let file = try AVAudioFile(forWriting: folder.appendingPathComponent("sample.wav"), settings: format.settings)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600))
            buffer.frameLength = 1600
            try file.write(from: buffer)
        }
        let metadata: [String: Any] = [
            "id": id, "title": "Synthetic audio", "startedAt": "2026-01-01T12:00:00Z",
            "duration": 0.1, "participants": [], "status": "readyToProcess", "systemAudioFileName": "sample.wav",
            "recordingOptions": ["transcriptionProvider": "whisperLocal", "liveTranscriptFinalization": "useLive", "transcriptionLanguage": "en", "keepAudioAfterProcessing": true]
        ]
        try JSONSerialization.data(withJSONObject: metadata).write(to: folder.appendingPathComponent("metadata.json"))
        let app = XCUIApplication()
        app.launchEnvironment["QUIPU_UI_TEST_ROOT"] = root.path
        app.launchEnvironment["QUIPU_UI_TEST_DEFAULTS"] = suite
        app.launchArguments += ["-interfaceLanguage", "en"]
        defer {
            app.terminate()
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        app.launch()
        let process = app.buttons["processRecording"]
        XCTAssertTrue(process.waitForExistence(timeout: 15))
        process.click()
        let source = app.radioButtons["System audio only"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertEqual(source.value as? Int, 1)
        app.buttons["confirmProcessAudio"].click()
        XCTAssertTrue(app.staticTexts["No reports yet"].waitForExistence(timeout: 15))
        let transcript = try Data(contentsOf: folder.appendingPathComponent("transcript.json"))
        XCTAssertTrue(String(decoding: transcript, as: UTF8.self).contains("Transcripción simulada"))
    }

    @MainActor
    func testInterruptedRecordingShowsRecoveryFailure() throws {
        let token = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUIRecovery-\(token)")
        let suite = "com.morph.Quipu.UITests.\(token)"
        let id = UUID().uuidString
        let folder = root.appendingPathComponent("sessions").appendingPathComponent(id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let metadata: [String: Any] = [
            "id": id, "title": "Interrupted test meeting", "startedAt": "2026-01-01T12:00:00Z",
            "duration": 10, "participants": [], "status": "recording"
        ]
        try JSONSerialization.data(withJSONObject: metadata).write(to: folder.appendingPathComponent("metadata.json"))
        let app = XCUIApplication()
        app.launchEnvironment["QUIPU_UI_TEST_ROOT"] = root.path
        app.launchEnvironment["QUIPU_UI_TEST_DEFAULTS"] = suite
        app.launchArguments += ["-interfaceLanguage", "en"]
        defer {
            app.terminate()
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        app.launch()
        let meeting = app.staticTexts["Interrupted test meeting"].firstMatch
        XCTAssertTrue(meeting.waitForExistence(timeout: 15))
        meeting.click()
        let recoveryMessage = app.staticTexts.matching(NSPredicate(format: "value CONTAINS %@", "Recording was interrupted and no recoverable audio file was found."))
        XCTAssertTrue(recoveryMessage.firstMatch.waitForExistence(timeout: 10))
        let data = try Data(contentsOf: folder.appendingPathComponent("metadata.json"))
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(saved["status"] as? String, "failed")
    }

    @MainActor
    func testRecordingSetupRequiresConsentAndRemembersGuideDismissal() throws {
        let token = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUITests-\(token)")
        let suite = "com.morph.Quipu.UITests.\(token)"
        let app = XCUIApplication()
        app.launchEnvironment["QUIPU_UI_TEST_ROOT"] = root.path
        app.launchEnvironment["QUIPU_UI_TEST_DEFAULTS"] = suite
        app.launchArguments += ["-interfaceLanguage", "en"]
        defer {
            app.terminate()
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        app.launch()

        let newRecording = app.buttons["newRecording"]
        XCTAssertTrue(newRecording.waitForExistence(timeout: 15))
        newRecording.click()
        let guide = app.staticTexts["firstRecordingGuide"]
        XCTAssertTrue(guide.waitForExistence(timeout: 5))
        let start = app.buttons["startRecording"]
        XCTAssertTrue(start.exists)
        XCTAssertFalse(start.isEnabled)
        let consent = app.checkBoxes["recordingConsent"]
        XCTAssertTrue(consent.exists)
        consent.click()
        XCTAssertTrue(start.isEnabled)
        app.buttons["openRecordingSettings"].click()
        let analysisSettings = app.buttons["settingsSection.generativeAI"]
        XCTAssertTrue(analysisSettings.waitForExistence(timeout: 5))
        analysisSettings.click()
        XCTAssertTrue(app.staticTexts["Report engine"].waitForExistence(timeout: 5))
        app.buttons["settingsSection.permissions"].click()
        XCTAssertTrue(app.staticTexts["Capture permissions"].waitForExistence(timeout: 5))
        app.typeKey("w", modifierFlags: .command)
        app.buttons["dismissRecordingGuide"].click()
        XCTAssertFalse(guide.exists)
        app.buttons["cancelRecording"].click()

        newRecording.click()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertFalse(start.isEnabled)
        XCTAssertFalse(guide.exists)
        app.buttons["cancelRecording"].click()
    }
}
