import CryptoKit
import Flutter
import LocalAuthentication
import Security
import UIKit

final class DeviceVault {
  private let service = "io.github.ppxh123.remember.vault.v1"
  private var activeKey: SymmetricKey?
  private var session = 0
  private var pending: LAContext?
  private var observers: [NSObjectProtocol] = []
  private var privacyCover: UIView?
  private var redacted = true

  func register(_ messenger: FlutterBinaryMessenger) {
    observeScene()
    FlutterMethodChannel(name: "io.github.ppxh123.remember/vault", binaryMessenger: messenger)
      .setMethodCallHandler { [self] call, result in
        switch call.method {
        case "unlock":
          guard let reason = call.arguments as? String else {
            result(failure("unavailable"))
            return
          }
          unlock(reason: reason, result: result)
        case "lock":
          if call.arguments as? Int == session { activeKey = nil }
          result(nil)
        case "redacted":
          if call.arguments as? Int == session, activeKey == nil {
            redacted = true
            removeCoverWhenActive()
          }
          result(nil)
        case "encrypt", "decrypt":
          guard let arguments = call.arguments as? [String: Any],
            arguments["session"] as? Int == session,
            let key = activeKey,
            let bytes = arguments["bytes"] as? FlutterStandardTypedData
          else {
            result(failure("locked"))
            return
          }
          do {
            let transformed: Data
            if call.method == "encrypt" {
              guard let combined = try AES.GCM.seal(bytes.data, using: key).combined else {
                result(failure("unavailable"))
                return
              }
              transformed = combined
            } else {
              transformed = try AES.GCM.open(AES.GCM.SealedBox(combined: bytes.data), using: key)
            }
            result(FlutterStandardTypedData(bytes: transformed))
          } catch {
            result(failure("unavailable"))
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }

  func lock() { activeKey = nil }

  private func observeScene() {
    guard observers.isEmpty else { return }
    let center = NotificationCenter.default
    observers = [
      center.addObserver(
        forName: UIScene.willDeactivateNotification, object: nil, queue: .main
      ) { [weak self] notification in
        guard let self, !self.redacted,
          let scene = notification.object as? UIWindowScene,
          let window = scene.windows.first(where: { $0.isKeyWindow })
        else { return }
        self.privacyCover?.removeFromSuperview()
        let cover = UIView(frame: window.bounds)
        cover.backgroundColor = .systemBackground
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(cover)
        self.privacyCover = cover
      },
      center.addObserver(
        forName: UIScene.didEnterBackgroundNotification, object: nil, queue: .main
      ) { [weak self] _ in
        self?.lock()
        self?.pending?.invalidate()
        self?.pending = nil
      },
      center.addObserver(
        forName: UIScene.didActivateNotification, object: nil, queue: .main
      ) { [weak self] _ in self?.removeCoverWhenActive() },
    ]
  }

  private func removeCoverWhenActive() {
    guard redacted,
      privacyCover?.window?.windowScene?.activationState == .foregroundActive
    else { return }
    privacyCover?.removeFromSuperview()
    privacyCover = nil
  }

  private func unlock(reason: String, result: @escaping FlutterResult) {
    guard pending == nil else {
      result(failure("unavailable"))
      return
    }
    lock()
    let context = LAContext()
    context.localizedReason = reason
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
      result(failure(error?.code == LAError.passcodeNotSet.rawValue ? "no_device_lock" : "unavailable"))
      return
    }
    pending = context
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let (status, data) = readOrCreateKey(context: context)
      DispatchQueue.main.async { [self] in
        guard pending === context else {
          result(failure("cancelled"))
          return
        }
        pending = nil
        guard status == errSecSuccess, let data, data.count == 32 else {
          let cancelled = status == errSecUserCanceled
          result(failure(cancelled ? "cancelled" : "unavailable"))
          return
        }
        activeKey = SymmetricKey(data: data)
        session += 1
        redacted = false
        result(session)
      }
    }
  }

  private func readOrCreateKey(context: LAContext) -> (OSStatus, Data?) {
    let identity: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: "data-key",
    ]
    var read = identity
    read[kSecReturnData as String] = true
    read[kSecUseAuthenticationContext as String] = context
    var item: CFTypeRef?
    var status = SecItemCopyMatching(read as CFDictionary, &item)
    if status == errSecItemNotFound {
      guard let access = SecAccessControlCreateWithFlags(
        nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil
      ) else { return (errSecParam, nil) }
      var generated = Data(count: 32)
      let randomStatus = generated.withUnsafeMutableBytes { buffer in
        SecRandomCopyBytes(kSecRandomDefault, buffer.count, buffer.baseAddress!)
      }
      guard randomStatus == errSecSuccess else { return (randomStatus, nil) }
      var add = identity
      add[kSecAttrAccessControl as String] = access
      add[kSecValueData as String] = generated
      let added = SecItemAdd(add as CFDictionary, nil)
      guard added == errSecSuccess || added == errSecDuplicateItem else { return (added, nil) }
      status = SecItemCopyMatching(read as CFDictionary, &item)
    }
    return (status, item as? Data)
  }

  private func failure(_ code: String) -> FlutterError {
    FlutterError(code: code, message: nil, details: nil)
  }

  deinit {
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    pending?.invalidate()
  }
}
