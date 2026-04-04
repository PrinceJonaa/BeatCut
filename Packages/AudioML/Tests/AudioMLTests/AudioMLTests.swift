// AudioMLTests.swift
// AudioMLTests

import XCTest
@testable import AudioML

final class AudioMLTests: XCTestCase {

    func testBeatmapCreation() {
        let beatmap = Beatmap(
            projectId: "test-project",
            bpm: 120.0,
            confidence: 0.85,
            beats: [0.0, 0.5, 1.0, 1.5],
            downbeats: [0.0, 1.0],
            harmonicScores: [0.7, 0.8, 0.6, 0.9],
            genre: "pop",
            sections: [
                Section(startTime: 0.0, endTime: 30.0, type: .intro),
                Section(startTime: 30.0, endTime: 90.0, type: .verse)
            ],
            lowConfidenceFlag: false
        )

        XCTAssertEqual(beatmap.bpm, 120.0)
        XCTAssertEqual(beatmap.beats.count, 4)
        XCTAssertEqual(beatmap.sections.count, 2)
        XCTAssertFalse(beatmap.lowConfidenceFlag)
    }

    func testLowConfidenceFlag() {
        let beatmap = Beatmap(
            projectId: "test",
            bpm: 90.0,
            confidence: 0.3,
            beats: [],
            downbeats: [],
            harmonicScores: [],
            genre: "unknown",
            sections: [],
            lowConfidenceFlag: true
        )

        XCTAssertTrue(beatmap.lowConfidenceFlag)
        XCTAssertLessThan(beatmap.confidence, 0.45)
    }
}
