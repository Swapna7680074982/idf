import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, CLLocationManagerDelegate {
  private var locationManager: CLLocationManager?
  private var pendingLocationResult: FlutterResult?
  private var locationTimeoutWorkItem: DispatchWorkItem?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "com.azista.idf/location",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "getCurrentLocation" {
        self?.handleGetCurrentLocation(result: result)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func handleGetCurrentLocation(result: @escaping FlutterResult) {
    if pendingLocationResult != nil {
      result(FlutterError(code: "LOCATION_BUSY", message: "A location request is already in progress.", details: nil))
      return
    }

    if !CLLocationManager.locationServicesEnabled() {
      result(FlutterError(code: "LOCATION_SERVICES_DISABLED", message: "Location services are turned off. Please enable GPS and try again.", details: nil))
      return
    }

    let manager = locationManager ?? CLLocationManager()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
    locationManager = manager

    let status: CLAuthorizationStatus
    if #available(iOS 14.0, *) {
      status = manager.authorizationStatus
    } else {
      status = CLLocationManager.authorizationStatus()
    }

    if status == .denied || status == .restricted {
      result(FlutterError(code: "PERMISSION_DENIED", message: "Location permission was denied. Please enable location access in Settings.", details: nil))
      return
    }

    if (status == .authorizedWhenInUse || status == .authorizedAlways),
       let cached = manager.location,
       Date().timeIntervalSince(cached.timestamp) <= 60.0 {
      result([
        "latitude": cached.coordinate.latitude,
        "longitude": cached.coordinate.longitude,
        "accuracy": cached.horizontalAccuracy,
        "timestamp": Int(cached.timestamp.timeIntervalSince1970 * 1000)
      ])
      return
    }

    pendingLocationResult = result
    scheduleTimeout()

    if status == .notDetermined {
      manager.requestWhenInUseAuthorization()
    } else {
      manager.requestLocation()
    }
  }

  private func scheduleTimeout() {
    locationTimeoutWorkItem?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self = self, let result = self.pendingLocationResult else { return }
      self.pendingLocationResult = nil
      if let fallback = self.locationManager?.location {
        result([
          "latitude": fallback.coordinate.latitude,
          "longitude": fallback.coordinate.longitude,
          "accuracy": fallback.horizontalAccuracy,
          "timestamp": Int(fallback.timestamp.timeIntervalSince1970 * 1000)
        ])
      } else {
        result(FlutterError(code: "LOCATION_TIMEOUT", message: "Could not acquire current GPS fix. Please try again.", details: nil))
      }
    }
    locationTimeoutWorkItem = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 10.0, execute: work)
  }

  private func handleAuthStatus(_ status: CLAuthorizationStatus, manager: CLLocationManager) {
    guard let result = pendingLocationResult else { return }
    if status == .authorizedWhenInUse || status == .authorizedAlways {
      manager.requestLocation()
    } else if status == .denied || status == .restricted {
      locationTimeoutWorkItem?.cancel()
      pendingLocationResult = nil
      result(FlutterError(code: "PERMISSION_DENIED", message: "Location permission was denied. Please enable location access in Settings.", details: nil))
    }
  }

  @available(iOS 14.0, *)
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    handleAuthStatus(manager.authorizationStatus, manager: manager)
  }

  func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
    handleAuthStatus(status, manager: manager)
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let result = pendingLocationResult else { return }
    locationTimeoutWorkItem?.cancel()
    pendingLocationResult = nil
    if let loc = locations.last {
      result([
        "latitude": loc.coordinate.latitude,
        "longitude": loc.coordinate.longitude,
        "accuracy": loc.horizontalAccuracy,
        "timestamp": Int(loc.timestamp.timeIntervalSince1970 * 1000)
      ])
    } else {
      result(FlutterError(code: "LOCATION_UNAVAILABLE", message: "Unable to determine current location.", details: nil))
    }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    guard let result = pendingLocationResult else { return }
    locationTimeoutWorkItem?.cancel()
    pendingLocationResult = nil
    if let fallback = manager.location {
      result([
        "latitude": fallback.coordinate.latitude,
        "longitude": fallback.coordinate.longitude,
        "accuracy": fallback.horizontalAccuracy,
        "timestamp": Int(fallback.timestamp.timeIntervalSince1970 * 1000)
      ])
    } else {
      result(FlutterError(code: "LOCATION_ERROR", message: error.localizedDescription, details: nil))
    }
  }
}
