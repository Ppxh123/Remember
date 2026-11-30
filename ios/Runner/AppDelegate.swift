import Flutter
import Photos
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let vault = DeviceVault()
  private let backupDestination = BackupDestination()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    vault.register(messenger)
    backupDestination.register(messenger)
    FlutterMethodChannel(
      name: "io.github.ppxh123.remember/share_card",
      binaryMessenger: messenger
    ).setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "activity_closed", message: nil, details: nil))
        return
      }
      guard call.method == "share" || call.method == "save" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let png = (call.arguments as? FlutterStandardTypedData)?.data, !png.isEmpty else {
        result(FlutterError(code: "invalid_image", message: nil, details: nil))
        return
      }
      if call.method == "share" {
        self.presentShareCard(png, result: result)
      } else {
        self.saveShareCard(png, result: result)
      }
    }

    let storage = FlutterMethodChannel(
      name: "io.github.ppxh123.remember/storage",
      binaryMessenger: messenger
    )
    storage.setMethodCallHandler { call, result in
      guard call.method == "prepareLocalDirectory" else {
        result(FlutterMethodNotImplemented)
        return
      }

      do {
        let files = FileManager.default
        let support = try files.url(
          for: .applicationSupportDirectory,
          in: .userDomainMask,
          appropriateFor: nil,
          create: true
        )
        var directory = support.appendingPathComponent("Remember", isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try directory.setResourceValues(attributes)
        result(directory.path)
      } catch {
        result(FlutterError(code: "local_storage_unavailable", message: nil, details: nil))
      }
    }

    let deviceCalendar = FlutterMethodChannel(
      name: "io.github.ppxh123.remember/device_calendar",
      binaryMessenger: messenger
    )
    deviceCalendar.setMethodCallHandler { call, result in
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = .autoupdatingCurrent
      if call.method == "instantAt" {
        guard let parts = call.arguments as? [Int], parts.count == 5,
          let instant = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4]))
        else {
          result(FlutterError(code: "invalid_time", message: nil, details: nil))
          return
        }
        result(Int64((instant.timeIntervalSince1970 * 1000).rounded()))
        return
      }
      guard call.method == "dayAt" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let milliseconds = call.arguments as? NSNumber else {
        result(FlutterError(code: "invalid_instant", message: nil, details: nil))
        return
      }

      let instant = Date(timeIntervalSince1970: milliseconds.doubleValue / 1000)
      let date = calendar.dateComponents([.year, .month, .day], from: instant)
      guard let year = date.year, let month = date.month, let day = date.day,
        let interval = calendar.dateInterval(of: .day, for: instant)
      else {
        result(FlutterError(code: "calendar_unavailable", message: nil, details: nil))
        return
      }
      let nextStart = Int64((interval.end.timeIntervalSince1970 * 1000).rounded())
      result([Int64(year), Int64(month), Int64(day), nextStart])
    }

    FlutterEventChannel(
      name: "io.github.ppxh123.remember/clock_changes",
      binaryMessenger: messenger
    ).setStreamHandler(ClockChanges())
  }

  private func presentShareCard(_ png: Data, result: @escaping FlutterResult) {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    guard var presenter = window?.rootViewController else {
      result(FlutterError(code: "share_unavailable", message: nil, details: nil))
      return
    }
    while let next = presenter.presentedViewController { presenter = next }
    let location = FileManager.default.temporaryDirectory
      .appendingPathComponent("Remember-\(UUID().uuidString).png")
    do {
      try png.write(to: location, options: .atomic)
      let share = UIActivityViewController(activityItems: [location], applicationActivities: nil)
      share.popoverPresentationController?.sourceView = presenter.view
      share.popoverPresentationController?.sourceRect = CGRect(
        x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1
      )
      share.completionWithItemsHandler = { _, _, _, error in
        try? FileManager.default.removeItem(at: location)
        if error != nil {
          result(FlutterError(code: "share_unavailable", message: nil, details: nil))
        } else {
          result(nil)
        }
      }
      presenter.present(share, animated: true)
    } catch {
      result(FlutterError(code: "image_write_failed", message: nil, details: nil))
    }
  }

  private func saveShareCard(_ png: Data, result: @escaping FlutterResult) {
    func save() {
      PHPhotoLibrary.shared().performChanges {
        let request = PHAssetCreationRequest.forAsset()
        let options = PHAssetResourceCreationOptions()
        options.originalFilename = "Remember-\(UUID().uuidString).png"
        request.addResource(with: .photo, data: png, options: options)
      } completionHandler: { success, _ in
        DispatchQueue.main.async {
          if success {
            result(nil)
          } else {
            result(FlutterError(code: "image_write_failed", message: nil, details: nil))
          }
        }
      }
    }
    if #available(iOS 14.0, *) {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        DispatchQueue.main.async {
          if status == .authorized || status == .limited {
            save()
          } else {
            result(FlutterError(code: "photos_denied", message: nil, details: nil))
          }
        }
      }
    } else {
      save()
    }
  }
}

private final class ClockChanges: NSObject, FlutterStreamHandler {
  private var observers: [NSObjectProtocol] = []

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    removeObservers()
    let names: [Notification.Name] = [
      .NSSystemTimeZoneDidChange,
      UIApplication.significantTimeChangeNotification,
    ]
    observers = names.map { name in
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
        events(nil)
      }
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    removeObservers()
    return nil
  }

  private func removeObservers() {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
    observers.removeAll()
  }

  deinit {
    removeObservers()
  }
}
