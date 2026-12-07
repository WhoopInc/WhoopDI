import XCTest
@testable import WhoopDIKit

class DependencyDefinitionTests: XCTestCase {
    func test_factory_get_noParams() {
        let definition = FactoryDefinition(name: nil) { _ in "value" }
        XCTAssertEqual("value", try definition.get(params: nil, parent: nil) as! String)
    }
    
    func test_factory_get_throwsOnNil() {
        let expectedError = DependencyError.nilDependency(ServiceKey(Optional<String>.self))
        let definition = FactoryDefinition(name: nil) { _ in nil as String? }
        
        XCTAssertThrowsError(try definition.get(params: nil, parent: nil)) { error in
            XCTAssertEqual(expectedError, error as! DependencyError)
        }
    }
    
    func test_factory_get_withParams() {
        let definition = FactoryDefinition(name: nil) { params in "value with \(params as! String)" }
        XCTAssertEqual("value with a param", try definition.get(params: "a param", parent: nil) as! String)
    }
    
    func test_factory_serviceKey_noName() {
        let definition = FactoryDefinition(name: nil) { _ in "value" }
        XCTAssertEqual(ServiceKey(String.self, name: nil), definition.serviceKey)
    }
    
    func test_factory_serviceKey_withName() {
        let definition = FactoryDefinition(name: "name") { _ in "value" }
        XCTAssertEqual(ServiceKey(String.self, name: "name"), definition.serviceKey)
    }
    
    func test_singleton_get_createdExactlyOnce() {
        var callCount = 0
        let definition = SingletonDefinition(name: nil) { _ -> Int in
            callCount += 1
            return callCount
        }
        
        XCTAssertEqual(1, try definition.get(params: nil, parent: nil) as! Int)
        XCTAssertEqual(1, try definition.get(params: nil, parent: nil) as! Int)
    }
    
    func test_singleton_get_concurrentAccessDuringCreation_doesNotCrash() {
        final class Service {
            let id = UUID()
        }
        final class Round: @unchecked Sendable {
            var definition: SingletonDefinition?
        }

        let threadCount = 8
        let rounds = 20_000
        let round = Round()
        let start = DispatchSemaphore(value: 0)
        let done = DispatchSemaphore(value: 0)

        for _ in 0..<threadCount {
            Thread.detachNewThread {
                for _ in 0..<rounds {
                    start.wait()
                    let service = try? round.definition?.get(params: nil, parent: nil) as? Service
                    _ = service?.id
                    done.signal()
                }
            }
        }

        for _ in 0..<rounds {
            round.definition = SingletonDefinition(name: nil) { _ -> Service in Service() }
            for _ in 0..<threadCount { start.signal() }
            for _ in 0..<threadCount { done.wait() }
        }
    }

    func test_singleton_get_recoversFromThrow() {
        let expectedError = DependencyError.createMissingDependencyError(missingDependency: ServiceKey(String.self),
                                                                         serviceDict: ServiceDictionary())
        var callCount = 0
        let definition = SingletonDefinition(name: nil) { _ -> Int in
            callCount += 1
            if callCount == 1 {
                throw expectedError
            }
            return callCount
        }
        
        XCTAssertThrowsError(try definition.get(params: nil, parent: nil)) { error in
            XCTAssertEqual(expectedError, error as! DependencyError)
        }
        
        XCTAssertEqual(2, try definition.get(params: nil, parent: nil) as! Int)
        XCTAssertEqual(2, try definition.get(params: nil, parent: nil) as! Int)
    }
    
    func test_singleton_get_throwsOnNil() {
        let expectedError = DependencyError.nilDependency(ServiceKey(Optional<String>.self))
        let definition = SingletonDefinition(name: nil) { _ in nil as String? }
        
        XCTAssertThrowsError(try definition.get(params: nil, parent: nil)) { error in
            XCTAssertEqual(expectedError, error as! DependencyError)
        }
    }
    
    func test_singleton_get_withParams() {
        let definition = SingletonDefinition(name: nil) { params in "value with \(params as! String)" }
        XCTAssertEqual("value with a param", try definition.get(params: "a param", parent: nil) as! String)
    }
    
    func test_singleton_serviceKey_noName() {
        let definition = SingletonDefinition(name: nil) { _ in "value" }
        XCTAssertEqual(ServiceKey(String.self, name: nil), definition.serviceKey)
    }
    
    func test_singleton_serviceKey_withName() {
        let definition = SingletonDefinition(name: "name") { _ in "value" }
        XCTAssertEqual(ServiceKey(String.self, name: "name"), definition.serviceKey)
    }
}
