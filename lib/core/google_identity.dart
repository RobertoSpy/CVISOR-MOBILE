import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

Future<void>? _initialized;

Future<String> nativeGoogleIdToken(String serverClientId) async {
  const iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
  if (defaultTargetPlatform == TargetPlatform.iOS && iosClientId.isEmpty) {
    throw StateError('Google nu este configurat în această versiune iOS.');
  }
  _initialized ??= GoogleSignIn.instance
      .initialize(
        clientId:
            defaultTargetPlatform == TargetPlatform.iOS &&
                iosClientId.isNotEmpty
            ? iosClientId
            : null,
        serverClientId: serverClientId,
      )
      .catchError((Object error) {
        _initialized = null;
        throw error;
      });
  await _initialized;
  final account = await GoogleSignIn.instance.authenticate();
  final token = account.authentication.idToken;
  if (token == null || token.isEmpty) {
    throw StateError('Google nu a returnat un token de identitate.');
  }
  return token;
}

Future<void> forgetGoogleAccount() async {
  if (kIsWeb || _initialized == null) return;
  try {
    await GoogleSignIn.instance.signOut();
  } catch (_) {
    /* The CVISOR logout still completes. */
  }
}
