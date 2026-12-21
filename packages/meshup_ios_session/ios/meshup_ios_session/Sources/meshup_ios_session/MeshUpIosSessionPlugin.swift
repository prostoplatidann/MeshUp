import Flutter
import Foundation

public final class MeshUpIosSessionPlugin: NSObject, FlutterPlugin {
  private let vault: SessionVault
  private let queue = DispatchQueue(label: "ru.meshup.ios-session.io")
  private init(bundleID: String) {
    vault = SessionVault(service: bundleID + ".meshup.diary-session")
    super.init()
  }
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "ru.meshup/ios-session",
                                       binaryMessenger: registrar.messenger())
    guard let identifier = Bundle.main.bundleIdentifier, !identifier.isEmpty else { return }
    registrar.addMethodCallDelegate(MeshUpIosSessionPlugin(bundleID: identifier), channel: channel)
  }
  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    queue.async {
      let value: Any?
      do {
        switch call.method {
        case "write":
          guard let args = call.arguments as? [String: Any],
                let payload = args["payload"] as? String else { throw SessionVault.Failure.invalidPayload }
          try self.vault.write(payload)
          value = true
        case "read":
          value = try self.vault.read()
        case "erase":
          try self.vault.erase()
          value = true
        default:
          value = FlutterMethodNotImplemented
        }
      } catch {
        // Do not leak payload, class names or account data to logs/diagnostics.
        value = FlutterError(code: "session_store_unavailable",
                             message: "Не удалось выполнить операцию с хранилищем iOS.", details: nil)
      }
      DispatchQueue.main.async { result(value) }
    }
  }
}
