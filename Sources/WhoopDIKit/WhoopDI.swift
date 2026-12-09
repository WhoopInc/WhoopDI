import Foundation
public final class WhoopDI: DependencyRegister {
    nonisolated(unsafe) public private(set) static var appContainer = Container()

    /// Setup WhoopDI with the supplied options.
    /// This should only be called once when your application launches (and before WhoopDI is used).
    /// By default all options are disabled if you do not call this method.
    public static func setup(modules: [DependencyModule],
                             options: WhoopDIOptionProvider = defaultWhoopDIOptions(),
                             fatalErrorHandler: @escaping FatalErrorHandler = defaultFatalErrorHandler()) {
        appContainer = Container(modules: modules, options: options, fatalErrorHandler: fatalErrorHandler)
    }

    /// The container the static methods of WhoopDI resolve against. This is the container bound by
    /// `withContainer` when called within its scope, otherwise the `appContainer`.
    private static var rootContainer: Container {
        ContainerContext.scopedContainer?.container ?? appContainer
    }

    /// Runs the operation with the supplied container standing in for the `appContainer`.
    ///
    /// Within the operation, the static `inject` methods (and `WhoopDIValidator`) resolve against the supplied
    /// container. Code running outside of the operation is unaffected, so this can be used to give each test
    /// its own container when tests run concurrently.
    ///
    /// The scope is not visible to work which leaves the calling context, such as dispatch queue callbacks.
    /// `setup` and `removeAllDependencies` always act on the `appContainer`, even when called within the operation.
    ///
    /// - Parameters:
    ///   - container: The container to resolve dependencies from within the operation.
    ///   - operation: The operation to run.
    /// - Returns: The result of the operation.
    public static func withContainer<T>(_ container: Container,
                                        operation: () throws -> T) rethrows -> T {
        try ContainerContext.$scopedContainer.withValue(SendableContainerWrapper(container), operation: operation)
    }

    /// Runs the asynchronous operation with the supplied container standing in for the `appContainer`.
    ///
    /// This behaves the same as the synchronous variant. The scope is also visible to child tasks and to
    /// unstructured tasks (`Task { }`) created within the operation, but not to detached tasks.
    ///
    /// The operation runs on the actor of the caller. Compilers older than Swift 6.4 take that actor as
    /// an `isolation` parameter, which defaults to the isolation of the caller.
    ///
    /// - Parameters:
    ///   - container: The container to resolve dependencies from within the operation.
    ///   - operation: The operation to run.
    /// - Returns: The result of the operation.
    #if compiler(>=6.4)
    nonisolated(nonsending)
    public static func withContainer<T>(_ container: Container,
                                        operation: nonisolated(nonsending) () async throws -> T) async rethrows -> T {
        try await ContainerContext.$scopedContainer.withValue(SendableContainerWrapper(container),
                                                              operation: operation)
    }
    #else
    public static func withContainer<T>(_ container: Container,
                                        isolation: isolated (any Actor)? = #isolation,
                                        operation: () async throws -> T) async rethrows -> T {
        try await ContainerContext.$scopedContainer.withValue(SendableContainerWrapper(container),
                                                              operation: operation,
                                                              isolation: isolation)
    }
    #endif
    
    /// Injects a dependency into your code.
    ///
    /// The injected dependency will have all of it's sub-dependencies provided by the object graph defined in WhoopDI.
    /// Typically this should be called from your top level UI object (ViewController, etc). Intermediate components should rely upon constructor injection (i.e providing dependencies via the constructor)
    public static func inject<T>(_ name: String? = nil, _ params: Any? = nil) -> T {
        rootContainer.inject(name, params)
    }
    
    /// Injects a dependency into your code, overlaying local dependencies on top of the object graph.
    ///
    /// The injected dependency will have all of it's sub-dependencies provided by the object graph defined in WhoopDI.
    /// Typically this should be called from your top level UI object (ViewController, etc). Intermediate components should rely
    /// upon constructor injection (i.e providing dependencies via the constructor).
    ///
    /// This variant allows you to provide a local module definition which can be used to supply local dependencies to the object graph prior to injection.
    ///
    /// Example:
    /// ```swift
    /// let localDependency = MyLocalDependency()
    /// let myObject: MyObject = WhoopDI.inject { module in
    ///     module.factory { localDependency as LocalDependency }
    /// }
    /// ```
    /// 
    /// - Parameters:
    ///   - name: An optional name for the dependency. This can help disambiguate between dependencies of the same type.
    ///   - params: Optional parameters which will be provided to dependencies which require them (i.e dependencies using defintiions such as
    ///   (factoryWithParams, etc).
    ///   - localDefinition: A local module definition which can be used to supply local dependencies to the object graph prior to injection.
    /// - Returns: The requested dependency.
    public static func inject<T>(_ name: String? = nil,
                                 params: Any? = nil,
                                 _ localDefinition: (DependencyModule) -> Void) -> T {
        rootContainer.inject(name, params: params, localDefinition)
    }
    
    /// Used internally by the DependencyModule get to loop up a sub-dependency in the object graph.
    internal static func get<T>(_ name: String? = nil,
                                _ params: Any? = nil) throws -> T {
        try rootContainer.get(name, params)
    }

    /// Used internally via the `WhoopDIValidator` to verify all definitions in the object graph have definitions for their sub-dependencies  (i.e this verifies the object graph is complete).
    internal static func validate(paramsDict: ServiceDictionary<Any>, onFailure: (Error) -> Void) {
        rootContainer.validate(paramsDict: paramsDict, onFailure: onFailure)
    }
    
    public static func removeAllDependencies() {
        appContainer = Container()
    }
}
