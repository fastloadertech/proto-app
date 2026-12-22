import Flutter
import Photos
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var activityShareChannel: FlutterMethodChannel?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    activityShareChannel = FlutterMethodChannel(
      name: "com.proto.proto/activity_share",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    activityShareChannel?.setMethodCallHandler { [weak self] call, result in
      self?.handleActivityShare(call, result: result)
    }
  }

  private func handleActivityShare(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard ["save", "share", "copy", "instagramStory"].contains(call.method) else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let args = call.arguments as? [String: Any],
      let typed = args["bytes"] as? FlutterStandardTypedData,
      !typed.data.isEmpty else {
      result(FlutterError(code: "INVALID_IMAGE", message: "PNG data is missing.", details: nil))
      return
    }
    let png = typed.data
    switch call.method {
    case "save":
      let name = (args["name"] as? String) ?? "Proto_activity.png"
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        guard status == .authorized || status == .limited else {
          result(FlutterError(code: "PHOTO_DENIED", message: "Allow Proto to add photos.", details: nil))
          return
        }
        PHPhotoLibrary.shared().performChanges({
          let request = PHAssetCreationRequest.forAsset()
          let options = PHAssetResourceCreationOptions()
          options.originalFilename = name
          request.addResource(with: .photo, data: png, options: options)
        }) { success, error in
          if success { result("saved") }
          else { result(FlutterError(code: "EXPORT_FAILED",
            message: error?.localizedDescription ?? "Could not save image.", details: nil)) }
        }
      }
    case "share":
      do {
        let url = FileManager.default.temporaryDirectory
          .appendingPathComponent(UUID().uuidString + ".png")
        try png.write(to: url, options: .atomic)
        DispatchQueue.main.async {
          guard let presenter = self.topPresenter() else {
            result(FlutterError(code: "UNAVAILABLE", message: "Share sheet is unavailable.", details: nil))
            return
          }
          let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
          sheet.popoverPresentationController?.sourceView = presenter.view
          sheet.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: url)
          }
          presenter.present(sheet, animated: true)
          result("opened")
        }
      } catch {
        result(FlutterError(code: "EXPORT_FAILED", message: error.localizedDescription, details: nil))
      }
    case "copy":
      DispatchQueue.main.async {
        UIPasteboard.general.setData(png, forPasteboardType: "public.png")
        result("copied")
      }
    case "instagramStory":
      guard let appId = args["appId"] as? String,
        appId.range(of: "^[0-9]+$", options: .regularExpression) != nil,
        let url = URL(string: "instagram-stories://share?source_application=\(appId)") else {
        result(FlutterError(code: "CONFIG_REQUIRED",
          message: "A Meta App ID is required for Instagram Stories.", details: nil))
        return
      }
      DispatchQueue.main.async {
        guard UIApplication.shared.canOpenURL(url) else {
          result(FlutterError(code: "INSTAGRAM_UNAVAILABLE",
            message: "Instagram Stories is unavailable.", details: nil))
          return
        }
        var item: [String: Any] = [
          "com.instagram.sharedSticker.stickerImage": png,
          "com.instagram.sharedSticker.backgroundTopColor": "#10110F",
          "com.instagram.sharedSticker.backgroundBottomColor": "#10110F",
        ]
        if let background = args["backgroundBytes"] as? FlutterStandardTypedData {
          item["com.instagram.sharedSticker.backgroundImage"] = background.data
        }
        UIPasteboard.general.setItems([item], options: [
          .expirationDate: Date().addingTimeInterval(300)
        ])
        UIApplication.shared.open(url, options: [:]) { opened in
          if opened { result("handoff_opened") }
          else { result(FlutterError(code: "INSTAGRAM_UNAVAILABLE",
            message: "Instagram Stories did not open.", details: nil)) }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func topPresenter() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var presenter = window?.rootViewController
    while let presented = presenter?.presentedViewController { presenter = presented }
    return presenter
  }
}
