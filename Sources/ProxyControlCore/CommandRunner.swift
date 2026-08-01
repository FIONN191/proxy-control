import Foundation
import Darwin

public struct CommandResult: Equatable, Sendable {
    public var status: Int32
    public var standardOutput: String
    public var standardError: String

    public init(status: Int32, standardOutput: String, standardError: String) {
        self.status = status
        self.standardOutput = standardOutput
        self.standardError = standardError
    }
}

public protocol CommandRunning: Sendable {
    func run(
        executable: String,
        arguments: [String],
        environment: [String: String]?
    ) async throws -> CommandResult
}

public enum CommandRunnerError: Error, LocalizedError, Sendable {
    case timedOut(String)

    public var errorDescription: String? {
        switch self {
        case .timedOut(let executable):
            return "命令读取超时：\(URL(fileURLWithPath: executable).lastPathComponent)"
        }
    }
}

public extension CommandRunning {
    func run(executable: String, arguments: [String]) async throws -> CommandResult {
        try await run(executable: executable, arguments: arguments, environment: nil)
    }
}

public actor ShellCommandRunner: CommandRunning {
    private let timeout: Duration

    public init(timeout: Duration = .seconds(5)) {
        self.timeout = timeout
    }

    public func run(
        executable: String,
        arguments: [String],
        environment: [String: String]? = nil
    ) async throws -> CommandResult {
        let process = Process()
        let outputPipe = Pipe()
        let errorPipe = Pipe()

        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        if let environment {
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        }

        try process.run()

        let timeoutFlag = LockedFlag()
        let outputTask = Task.detached(priority: .utility) {
            outputPipe.fileHandleForReading.readDataToEndOfFile()
        }
        let errorTask = Task.detached(priority: .utility) {
            errorPipe.fileHandleForReading.readDataToEndOfFile()
        }
        let waitTask = Task.detached(priority: .utility) {
            process.waitUntilExit()
        }
        let timeoutTask = Task.detached(priority: .utility) { [timeout] in
            do {
                try await Task.sleep(for: timeout)
            } catch {
                return
            }
            guard process.isRunning else { return }
            timeoutFlag.mark()
            process.terminate()
            try? await Task.sleep(for: .milliseconds(250))
            if process.isRunning {
                Darwin.kill(process.processIdentifier, SIGKILL)
            }
        }

        await waitTask.value
        timeoutTask.cancel()

        let outputData = await outputTask.value
        let errorData = await errorTask.value

        if timeoutFlag.isMarked {
            throw CommandRunnerError.timedOut(executable)
        }

        return CommandResult(
            status: process.terminationStatus,
            standardOutput: String(decoding: outputData, as: UTF8.self),
            standardError: String(decoding: errorData, as: UTF8.self)
        )
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var marked = false

    var isMarked: Bool {
        lock.lock()
        defer { lock.unlock() }
        return marked
    }

    func mark() {
        lock.lock()
        marked = true
        lock.unlock()
    }
}
