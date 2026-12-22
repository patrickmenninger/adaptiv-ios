import Foundation
import Testing

@testable import AdaptivKit

func fixture(_ name: String) throws -> Data {
    let url = try #require(
        Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

/// A recorded answer with some values changed in memory, for the cases the seed data does not have.
func edited(_ name: String, _ change: (inout [String: Any]) -> Void) throws -> Data {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
    change(&object)
    return try JSONSerialization.data(withJSONObject: object)
}

/// Changes the object under `key`.
func edit(_ object: inout [String: Any], _ key: String, _ change: (inout [String: Any]) -> Void) {
    guard var child = object[key] as? [String: Any] else {
        Issue.record("No object at \(key)")
        return
    }
    change(&child)
    object[key] = child
}

/// Changes every object in the list under `key`.
func editEach(_ object: inout [String: Any], _ key: String, _ change: (inout [String: Any]) -> Void) {
    guard var list = object[key] as? [[String: Any]] else {
        Issue.record("No list at \(key)")
        return
    }
    for index in list.indices { change(&list[index]) }
    object[key] = list
}

func decodeHome(_ data: Data) throws -> HomeViewData {
    try JSONDecoder().decode(HomeViewData.self, from: data)
}

func decodeSettings(_ data: Data) throws -> SettingsViewData {
    try JSONDecoder().decode(SettingsViewData.self, from: data)
}

func decodeFixture<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    try JSONDecoder().decode(type, from: fixture(name))
}

func decoded<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    try JSONDecoder().decode(type, from: data)
}

/// Changes the first object of the list under `key`.
func editFirst(_ object: inout [String: Any], _ key: String, _ change: (inout [String: Any]) -> Void) {
    guard var list = object[key] as? [[String: Any]], !list.isEmpty else {
        Issue.record("No list at \(key)")
        return
    }
    change(&list[0])
    object[key] = list
}
