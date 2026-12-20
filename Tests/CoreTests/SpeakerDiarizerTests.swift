import Foundation
import Testing

@testable import Core

@Suite struct SpeakerDiarizerNormalizeTests {
    @Test func returnsEmptyForEmptyInput() {
        #expect(SpeakerDiarizer.normalize([]).isEmpty)
    }

    @Test func numbersSpeakersInOrderOfFirstAppearance() {
        let segments = SpeakerDiarizer.normalize([
            (id: "S2", start: 0, end: 1),
            (id: "S0", start: 1, end: 2),
            (id: "S2", start: 2, end: 3),
            (id: "S1", start: 3, end: 4),
        ])

        #expect(
            segments == [
                SpeakerSegment(speakerNumber: 1, startTime: 0, endTime: 1),
                SpeakerSegment(speakerNumber: 2, startTime: 1, endTime: 2),
                SpeakerSegment(speakerNumber: 1, startTime: 2, endTime: 3),
                SpeakerSegment(speakerNumber: 3, startTime: 3, endTime: 4),
            ]
        )
    }

    @Test func sortsSegmentsByStartTimeBeforeNumbering() {
        let segments = SpeakerDiarizer.normalize([
            (id: "B", start: 5, end: 6),
            (id: "A", start: 0.5, end: 2),
            (id: "B", start: 2, end: 4),
        ])

        #expect(
            segments == [
                SpeakerSegment(speakerNumber: 1, startTime: 0.5, endTime: 2),
                SpeakerSegment(speakerNumber: 2, startTime: 2, endTime: 4),
                SpeakerSegment(speakerNumber: 2, startTime: 5, endTime: 6),
            ]
        )
    }

    @Test func preservesTimesOfEachSegment() {
        let segments = SpeakerDiarizer.normalize([
            (id: "X", start: 1.25, end: 3.75)
        ])

        #expect(segments == [SpeakerSegment(speakerNumber: 1, startTime: 1.25, endTime: 3.75)])
    }
}
