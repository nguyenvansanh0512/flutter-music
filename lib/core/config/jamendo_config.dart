import 'package:flutter/foundation.dart';

class JamendoConfig {
  static const devDirect =
      !kReleaseMode && bool.fromEnvironment('JAMENDO_DEV_DIRECT');
  static const clientId =
      kReleaseMode ? '' : String.fromEnvironment('JAMENDO_CLIENT_ID');
}
