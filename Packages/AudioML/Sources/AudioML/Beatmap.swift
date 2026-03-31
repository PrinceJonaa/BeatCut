// Beatmap.swift
// AudioML
//
// Output type for the AudioML pipeline.
// Corresponds to contracts/proto/beatmap.proto

import Foundation

/// Structured audio analysis result.
public struct Beatmap: Sendable {
    public let projectId: String
    public let bpm: Float
    public let confidence: Float
    public let beats: [Float]
    public let downbeats: [Float]
    public let harmonicScores: [Float]
    public let genre: String
    public let sections: [Section]
    public let lowConfidenceFlag: Bool

    public init(
        projectId: String,
        bpm: Float,
        confidence: Float,
        beats: [Float],
        downbeats: [Float],
        harmonicScores: [Float],
        genre: String,
        sections: [Section],
        lowConfidenceFlag: Bool
    ) {
        self.projectId = projectId
        self.bpm = bpm
        self.confidence = confidence
        self.beats = beats
        self.downbeats = downbeats
        self.harmonicScores = harmonicScores
        self.genre = genre
        self.sections = sections
        self.lowConfidenceFlag = lowConfidenceFlag
    }
}

/// A temporal section of a music track.
public struct Section: Sendable {
    public let startTime: Float
    public let endTime: Float
    public let type: SectionType

    public init(startTime: Float, endTime: Float, type: SectionType) {
        self.startTime = startTime
        self.endTime = endTime
        self.type = type
    }
}

/// Types of musical sections.
public enum SectionType: String, Sendable {
    case intro
    case verse
    case chorus
    case bridge
    case outro
    case drop
    case unknown
}

/// Errors thrown by the AudioML pipeline.
public enum AudioMLError: Error {
    case modelNotFound
    case invalidAudioFormat
    case inferenceTimeout
    case insufficientData
}
