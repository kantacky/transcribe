import Foundation
import Testing

@testable import Core

@Suite struct TranscriptionErrorTests {
    @Test(
        arguments: [
            TranscriptionError.couldNotDownloadModel,
            .failedToSetupRecognitionStream,
            .invalidAudioDataType,
            .localeNotSupported,
            .noInternetForModelDownload,
            .audioFilePathNotFound,
        ]
    )
    func errorDescriptionMatchesDescriptionString(_ error: TranscriptionError) {
        #expect(!error.descriptionString.isEmpty)
        #expect(error.errorDescription == error.descriptionString)
        #expect(error.localizedDescription == error.descriptionString)
    }
}
