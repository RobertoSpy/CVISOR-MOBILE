/// Native builds: the app is installed, so the web page's "install the app" banner never applies.
bool pwaInstalled() => true;

/// Native builds: the browser's notification permission does not exist ('native').
String notificationPermission() => 'native';
