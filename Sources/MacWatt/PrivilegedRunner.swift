import Foundation
import Security
import Darwin

enum PrivilegedResult {
    case success(String)
    case cancelled
    case unavailable(String)
    case failed(String)
}

/// Runs a shell command as root through Authorization Services. The first
/// command asks for an administrator password; later commands reuse the
/// cached right for as long as macOS keeps it valid.
final class PrivilegedRunner {
    static let shared = PrivilegedRunner()

    private typealias ExecuteFunction =
        @convention(c) (
            OpaquePointer,
            UnsafePointer<CChar>,
            UInt32,
            UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?,
            UnsafeMutablePointer<UnsafeMutablePointer<FILE>?>?
        ) -> OSStatus

    private static let executeFunction: ExecuteFunction? = {
        guard
            let handle = dlopen(
                "/System/Library/Frameworks/Security.framework/Security", RTLD_NOW),
            let symbol = dlsym(handle, "AuthorizationExecuteWithPrivileges")
        else { return nil }
        return unsafeBitCast(symbol, to: ExecuteFunction.self)
    }()

    /// `AuthorizationExecuteWithPrivileges` only reports whether the tool
    /// could be started, so the command prints this marker when it succeeds.
    private static let successMarker = "MACWATT_OK"

    private var authorization: AuthorizationRef?
    private let lock = NSLock()

    func run(_ command: String) -> PrivilegedResult {
        lock.lock()
        defer { lock.unlock() }

        guard let execute = Self.executeFunction else {
            return .unavailable("AuthorizationExecuteWithPrivileges unavailable")
        }
        guard let authorization = authorizationRef() else {
            return .unavailable("could not create authorization")
        }

        let authorizationStatus = authorize(authorization)
        if authorizationStatus == errAuthorizationCanceled {
            return .cancelled
        }
        guard authorizationStatus == errAuthorizationSuccess else {
            return .unavailable("authorization failed: \(authorizationStatus)")
        }

        var arguments: [UnsafeMutablePointer<CChar>?] = [
            strdup("-c"),
            strdup("\(command) && echo \(Self.successMarker)"),
            nil,
        ]
        defer {
            for argument in arguments where argument != nil {
                free(argument)
            }
        }

        var pipe: UnsafeMutablePointer<FILE>?
        let status = "/bin/sh".withCString { path in
            arguments.withUnsafeMutableBufferPointer { buffer in
                execute(authorization, path, 0, buffer.baseAddress, &pipe)
            }
        }
        guard status == errAuthorizationSuccess else {
            return .unavailable("execute failed: \(status)")
        }

        var output = ""
        if let pipe {
            var buffer = [CChar](repeating: 0, count: 1024)
            while buffer.withUnsafeMutableBufferPointer({ fgets($0.baseAddress, 1024, pipe) }) != nil {
                output += String(cString: buffer)
            }
            fclose(pipe)
        }

        return output.contains(Self.successMarker) ? .success(output) : .failed(output)
    }

    private func authorizationRef() -> AuthorizationRef? {
        if let authorization { return authorization }

        var ref: AuthorizationRef?
        guard AuthorizationCreate(nil, nil, [], &ref) == errAuthorizationSuccess else {
            return nil
        }
        authorization = ref
        return ref
    }

    private func authorize(_ authorization: AuthorizationRef) -> OSStatus {
        let flags: AuthorizationFlags = [.interactionAllowed, .extendRights, .preAuthorize]
        return kAuthorizationRightExecute.withCString { name in
            var item = AuthorizationItem(name: name, valueLength: 0, value: nil, flags: 0)
            return withUnsafeMutablePointer(to: &item) { itemPointer in
                var rights = AuthorizationRights(count: 1, items: itemPointer)
                return AuthorizationCopyRights(authorization, &rights, nil, flags, nil)
            }
        }
    }
}
