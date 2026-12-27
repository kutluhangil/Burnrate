import Darwin
import Foundation

/// Private symbols looked up at run time, so a macOS without them only loses that reading.
enum PrivateSymbol {
    static func load<T>(_ name: String, from library: String? = nil, as _: T.Type) -> T? {
        let handle = library.map { dlopen($0, RTLD_LAZY) } ?? UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let handle, let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: T.self)
    }
}
