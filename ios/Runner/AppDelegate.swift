import Flutter
import UIKit
import UserNotifications
import AVFoundation

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // Register plugin callback for flutter_foreground_task
    SwiftFlutterForegroundTaskPlugin.setPluginRegistrantCallback(registerPlugins)
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }
    if let controller = window?.rootViewController as? FlutterViewController {
      let gainChannel = FlutterMethodChannel(name: "audio_gain", binaryMessenger: controller.binaryMessenger)
      gainChannel.setMethodCallHandler { call, result in
        if call.method == "setInputGain" {
          if let args = call.arguments as? [String: Any], let gain = args["gain"] as? Double {
            let session = AVAudioSession.sharedInstance()
            if session.isInputGainSettable {
              do {
                try session.setInputGain(Float(gain))
                result(true)
              } catch {
                result(FlutterError(code: "GAIN_ERROR", message: "Failed to set input gain", details: error.localizedDescription))
              }
            } else {
              result(FlutterError(code: "UNSUPPORTED", message: "Input gain not settable", details: nil))
            }
          } else {
            result(FlutterError(code: "BAD_ARGS", message: "Missing gain", details: nil))
          }
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

// Allow foreground task plugin to register plugins within background context
func registerPlugins(registry: FlutterPluginRegistry) {
  GeneratedPluginRegistrant.register(with: registry)
}
