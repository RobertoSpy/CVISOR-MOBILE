import 'dart:js_interop';

@JS('window.matchMedia')
external _MediaQueryList _matchMedia(String query);

extension type _MediaQueryList._(JSObject _) implements JSObject {
  external bool get matches;
}

@JS('navigator.standalone')
external JSBoolean? get _iosStandalone;

/// usePWAState: installed when the page runs as a standalone app (or iOS home-screen web app).
bool pwaInstalled() {
  try {
    return _matchMedia('(display-mode: standalone)').matches || (_iosStandalone?.toDart ?? false);
  } catch (_) {
    return false;
  }
}

@JS('Notification')
external JSObject? get _notificationCtor;

@JS('Notification.permission')
external String get _notificationPermission;

/// The browser's Notification.permission ('default', 'granted', 'denied'), or 'unsupported'.
String notificationPermission() {
  try {
    if (_notificationCtor == null) return 'unsupported';
    return _notificationPermission;
  } catch (_) {
    return 'unsupported';
  }
}
