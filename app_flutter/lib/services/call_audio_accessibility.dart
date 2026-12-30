import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Android-only, user-controlled accessibility setting for call-time mic input.
class CallAudioAccessibility {
  static const MethodChannel _channel =
      MethodChannel('sesin_parmak_izi/call_audio_accessibility');
  static const EventChannel _audioChannel =
      EventChannel('sesin_parmak_izi/call_audio_accessibility/audio');

  Future<bool> isEnabled() async =>
      await _channel.invokeMethod<bool>('isEnabled') ?? false;

  Future<void> openSettings() async {
    await _channel.invokeMethod<void>('openSettings');
  }

  Stream<Uint8List> get audioStream => _audioChannel
      .receiveBroadcastStream()
      .map((dynamic event) => event as Uint8List);

  Future<void> startCapture() async {
    await _channel.invokeMethod<void>('startAudioCapture');
  }

  Future<void> stopCapture() async {
    await _channel.invokeMethod<void>('stopAudioCapture');
  }
}
