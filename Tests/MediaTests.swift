import XCTest
import AVFoundation
import ImageIO
@testable import Loom

final class MediaTests: XCTestCase {
    func testVideo() async throws {
        let movie = try await StudioExport.make(.preset(1),.movie) { _ in }
        let asset = AVURLAsset(url:movie)
        let duration = try await asset.load(.duration)
        XCTAssertEqual(duration.seconds,6,accuracy:0.05)
        let tracks = try await asset.loadTracks(withMediaType:.video)
        let size = try await XCTUnwrap(tracks.first).load(.naturalSize)
        XCTAssertEqual(size,CGSize(width:1080,height:1920))
    }
    func testWallpaper() async throws {
        let url = try await StudioExport.make(.preset(2),.wallpaper) { _ in }
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL,nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source,0,nil))
        XCTAssertEqual(image.width,1800)
        XCTAssertEqual(image.height,3840)
    }
}
