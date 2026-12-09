import Foundation
import Testing
@testable import WhoopDIKit

// These tests never call WhoopDI.setup, so they can run concurrently with each other.
struct WhoopDIScopedContainerTests {
    @Test
    func withContainer_injectResolvesFromScopedContainer() {
        let container = Container { module in
            module.factory { DependencyA() as Dependency }
        }

        let dependency: Dependency = WhoopDI.withContainer(container) {
            WhoopDI.inject()
        }

        #expect(dependency is DependencyA)
    }

    @Test
    func withContainer_localDefinitionOverlaysScopedContainer() {
        let container = Container(modules: [GoodTestModule()])

        let dependency: Dependency = WhoopDI.withContainer(container) {
            WhoopDI.inject("C_Factory") { module in
                module.factory(name: "C_Factory") { DependencyA() as Dependency }
            }
        }

        #expect(dependency is DependencyA)
    }

    @Test
    func withContainer_nestedScopeUsesInnermostContainer() {
        let outer = Container { module in
            module.factory { 1 }
        }
        let inner = Container { module in
            module.factory { 2 }
        }

        WhoopDI.withContainer(outer) {
            let innerValue: Int = WhoopDI.withContainer(inner) { WhoopDI.inject() }
            let outerValue: Int = WhoopDI.inject()

            #expect(innerValue == 2)
            #expect(outerValue == 1)
        }
    }

    @Test
    func withContainer_validatorChecksScopedContainer() {
        var goodErrors: [Error] = []
        let goodContainer = Container { module in
            module.factory { DependencyA() as Dependency }
        }
        WhoopDI.withContainer(goodContainer) {
            WhoopDIValidator().validate { goodErrors.append($0) }
        }

        var badErrors: [Error] = []
        WhoopDI.withContainer(Container(modules: [BadTestModule()])) {
            WhoopDIValidator().validate { badErrors.append($0) }
        }

        #expect(goodErrors.isEmpty)
        #expect(!badErrors.isEmpty)
    }

    @Test
    func withContainer_async_scopeSurvivesSuspensionAndChildTasks() async {
        let container = Container { module in
            module.factory { 7 }
        }

        await WhoopDI.withContainer(container) {
            await Task.yield()
            let afterSuspension: Int = WhoopDI.inject()

            async let child: Int = WhoopDI.inject()
            let unstructured = Task { WhoopDI.inject() as Int }

            #expect(afterSuspension == 7)
            #expect(await child == 7)
            #expect(await unstructured.value == 7)
        }
    }

    @Test
    @MainActor
    func withContainer_async_keepsCallerIsolation() async {
        await WhoopDI.withContainer(Container()) {
            // Suspending selects the async variant and gives the operation a chance to resume elsewhere.
            await Task.yield()
            MainActor.assertIsolated()
        }
    }

    @Test
    func withContainer_concurrentScopesAreIsolated() async {
        await withTaskGroup(of: Void.self) { group in
            for value in 0..<100 {
                group.addTask {
                    let container = Container { module in
                        module.factory { value }
                    }
                    await WhoopDI.withContainer(container) {
                        await Task.yield()
                        let resolved: Int = WhoopDI.inject()
                        #expect(resolved == value)
                    }
                }
            }
        }
    }
}
