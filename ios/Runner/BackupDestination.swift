import Flutter
import UIKit

final class BackupDestination: NSObject, UIDocumentPickerDelegate {
  private var pending: FlutterResult?

  func register(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "io.github.ppxh123.remember/backup", binaryMessenger: messenger)
      .setMethodCallHandler { [self] call, result in
        switch call.method {
        case "cacheDirectory":
          result(FileManager.default.temporaryDirectory.path)
        case "save":
          save(call.arguments as? String, result: result)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }

  private func save(_ path: String?, result: @escaping FlutterResult) {
    guard pending == nil, let path, let root = foregroundViewController() else {
      result(FlutterError(code: "save_unavailable", message: nil, details: nil))
      return
    }
    let file = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
    guard file.path.hasPrefix(temporary.path + "/"), file.pathExtension == "remember",
      FileManager.default.fileExists(atPath: file.path)
    else {
      result(FlutterError(code: "save_unavailable", message: nil, details: nil))
      return
    }

    let picker: UIDocumentPickerViewController
    if #available(iOS 14, *) {
      picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
    } else {
      picker = UIDocumentPickerViewController(url: file, in: .exportToService)
    }
    pending = result
    picker.delegate = self
    root.present(picker, animated: true)
  }

  private func foregroundViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    var current = scene?.windows.first { $0.isKeyWindow }?.rootViewController
    while let presented = current?.presentedViewController { current = presented }
    return current
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    finish(!urls.isEmpty)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(false)
  }

  private func finish(_ saved: Bool) {
    let result = pending
    pending = nil
    result?(saved)
  }
}
