import XCTest
@testable import SpecimoScreens
@testable import SpecimoSnapshot

final class TreeTransportTests: XCTestCase {
  private func roundTrip(_ data: Data) -> Data? {
    let chunks = encodeTreeChunks(data)
    return decodeTreeChunks(chunks.enumerated().map { (index: $0.offset, count: chunks.count, value: $0.element) })
  }

  func testEncodeThenDecodeReturnsTheData() {
    for size in [1, 375, 374, 376, 400_000] {
      let data = Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31) })
      XCTAssertEqual(roundTrip(data), data, "\(size) bytes")
      XCTAssertTrue(encodeTreeChunks(data).allSatisfy { $0.count <= 500 && !$0.contains("+") && !$0.contains("/") && !$0.contains("=") })
    }
    XCTAssertEqual(encodeTreeChunks(Data(count: 375)).count, 1, "375 bytes are exactly 500 characters")
    XCTAssertEqual(encodeTreeChunks(Data(count: 376)).count, 2)
  }

  func testAnIncompleteOrDamagedTreeIsNoTree() {
    let chunks = encodeTreeChunks(Data((0..<1_300).map { UInt8(truncatingIfNeeded: $0) }))
    XCTAssertEqual(chunks.count, 4)
    let all = chunks.enumerated().map { (index: $0.offset, count: chunks.count, value: $0.element) }
    XCTAssertNil(decodeTreeChunks(Array(all.dropLast())), "a chunk is missing")
    XCTAssertNil(decodeTreeChunks(all + [(index: 0, count: 5, value: chunks[0])]), "two reports mixed")
    var damaged = all; damaged[1].value = "not base64 !!"
    XCTAssertNil(decodeTreeChunks(damaged))
    XCTAssertNil(decodeTreeChunks([]))
    XCTAssertNotNil(decodeTreeChunks(all + [all[2]]), "the same piece listed twice")
    var other = all[2]; other.value = String(other.value.reversed())
    XCTAssertNil(decodeTreeChunks(all + [other]), "the same index with other content")
    var shuffled = all; shuffled.swapAt(0, 3)
    XCTAssertNotNil(decodeTreeChunks(shuffled), "the order the elements are found in does not matter")
  }

  func testPiecesWrittenByTheReactNativeHelperDecodeToTheSameTree() throws {
    let doc = fixture("fixtures-tree-chunks")
    let chunks = doc["chunks"] as! [String]
    let data = try XCTUnwrap(decodeTreeChunks(chunks.enumerated().map { (index: $0.offset, count: chunks.count, value: $0.element) }))
    XCTAssertEqual(canon(try JSONSerialization.jsonObject(with: data)), canon(doc["tree"]!))
    // and the Swift encoder cuts the same text the same way
    XCTAssertEqual(encodeTreeChunks(data), chunks)
  }

  func testElementIdentifiersAreParsed() {
    XCTAssertEqual(treeChunkIndex(of: "specimo-tree-3-12")?.index, 3)
    XCTAssertEqual(treeChunkIndex(of: "specimo-tree-3-12")?.count, 12)
    XCTAssertNil(treeChunkIndex(of: "specimo-tree-none"))
    XCTAssertNil(treeChunkIndex(of: "specimo-tree-12-3"), "an index beyond the count")
    XCTAssertNil(treeChunkIndex(of: "buy@button:primary"))
    XCTAssertEqual(treeChunkIdentifier(index: 3, count: 12), "specimo-tree-3-12")
  }
}
