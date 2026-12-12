import 'package:audio_session/audio_session_web.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:just_audio_web/just_audio_web.dart';

// Web unit-test runner does not generate the app's plugin registrant.
void registerAudioPlugins() {
  AudioSessionWeb.registerWith(webPluginRegistrar);
  JustAudioPlugin.registerWith(webPluginRegistrar);
  webPluginRegistrar.registerMessageHandler();
}
