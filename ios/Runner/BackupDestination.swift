import Flutter
import UIKit
import UniformTypeIdentifiers

final class BackupDestination: NSObject, UIDocumentPickerDelegate {
  private var pending: FlutterResult?
  private var importTarget: URL?

  func register(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "io.github.ppxh123.remember/backup", binaryMessenger: messenger)
      .setMethodCallHandler { [self] call, result in
        switch call.method {
        case "cacheDirectory":
          result(FileManager.default.temporaryDirectory.path)
        case "save":
          save(call.arguments as? String, result: result)
        case "open":
          open(call.arguments as? String, result: result)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }

  private func open(_ path: String?, result: @escaping FlutterResult) {
    guard pending == nil, let path, let root = foregroundViewController() else {
      result(FlutterError(code: "open_unavailable", message: nil, details: nil))
      return
    }
    let file = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
    guard file.path.hasPrefix(temporary.path + "/"), file.pathExtension == "remember",
      !FileManager.default.fileExists(atPath: file.path)
    else {
      result(FlutterError(code: "open_unavailable", message: nil, details: nil))
      return
    }
    let picker: UIDocumentPickerViewController
    if #available(iOS 14, *) {
      picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data])
    } else {
      picker = UIDocumentPickerViewController(documentTypes: ["public.data"], in: .open)
    }
    pending = result
    importTarget = file
    picker.delegate = self
    root.present(picker, animated: true)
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
    guard let destination = importTarget else {
      finish(!urls.isEmpty)
      return
    }
    guard let source = urls.first else {
      finish(nil)
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let scoped = source.startAccessingSecurityScopedResource()
      defer { if scoped { source.stopAccessingSecurityScopedResource() } }
      let coordinator = NSFileCoordinator()
      var coordinatorError: NSError?
      var copyError: Error?
      coordinator.coordinate(readingItemAt: source, options: [], error: &coordinatorError) { url in
        do {
          try FileManager.default.copyItem(at: url, to: destination)
        } catch {
          copyError = error
        }
      }
      let failed = coordinatorError != nil || copyError != nil
      DispatchQueue.main.async {
        if failed {
          self.finish(FlutterError(code: "open_failed", message: nil, details: nil))
        } else {
          self.finish(source.lastPathComponent)
        }
      }
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(importTarget == nil ? false : nil)
  }

  private func finish(_ value: Any?) {
    let result = pending
    pending = nil
    importTarget = nil
    result?(value)
  }
}
