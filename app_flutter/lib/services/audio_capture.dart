import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import 'call_audio_accessibility.dart';

/// Mikrofondan 16 kHz / mono / 16-bit ham PCM akışı üretir.
///
/// Çağrının dijital telephony hattı değil, cihaz mikrofonu analiz edilir.
/// Android'de kullanıcı etkinleştirdiği CallAudioAccessibilityService,
/// telefon görüşmesi sırasında bu mikrofon akışının paylaşılmasına yardımcı olur.
/// Karşı tarafın hoparlörden duyulması için görüşmeyi hoparlöre almak gerekebilir.
/// Bu nedenle yankı engelleme (echo cancel) ve gürültü bastırma KAPALI
/// tutulur: açık olsaydı işletim sistemi hoparlörden gelen karşı taraf sesini
/// "yankı" sayıp bastırır ve analiz edilecek sinyal kaybolurdu.
class AudioCapture {
  final AudioRecorder _recorder = AudioRecorder();
  final CallAudioAccessibility _callAudio = CallAudioAccessibility();
  StreamSubscription<Uint8List>? _sub;
  bool _running = false;
  bool _nativeAndroid = false;

  bool get isRunning => _running;

  Future<bool> hasPermission() => _recorder.hasPermission();

  Future<void> start(void Function(Uint8List bytes) onData,
      {void Function(Object error)? onError}) async {
    if (_running) return;
    if (!await _recorder.hasPermission()) {
      throw StateError('Mikrofon izni verilmedi');
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      _nativeAndroid = true;
      _sub = _callAudio.audioStream.listen(
        onData,
        onError: (Object e) => onError?.call(e),
        cancelOnError: false,
      );
      try {
        await _callAudio.startCapture();
      } catch (_) {
        await _sub?.cancel();
        _sub = null;
        _nativeAndroid = false;
        rethrow;
      }
      _running = true;
      return;
    }

    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        echoCancel: false,
        noiseSuppress: false,
        autoGain: false,
        androidConfig: AndroidRecordConfig(
          // voiceCommunication AEC uygular ve hoparlör sesini siler; mic kullanılmalı.
          audioSource: AndroidAudioSource.mic,
        ),
        iosConfig: IosRecordConfig(categoryOptions: [
          IosAudioCategoryOption.defaultToSpeaker,
          IosAudioCategoryOption.allowBluetooth,
        ]),
      ),
    );

    _running = true;
    _sub = stream.listen(
      onData,
      onError: (Object e) => onError?.call(e),
      cancelOnError: false,
    );
  }

  Future<void> stop() async {
    _running = false;
    final nativeAndroid = _nativeAndroid;
    _nativeAndroid = false;
    if (nativeAndroid) {
      try {
        await _callAudio.stopCapture();
      } catch (_) {}
    }
    await _sub?.cancel();
    _sub = null;
    if (await _recorder.isRecording()) {
      await _recorder.stop();
    }
  }

  Future<void> dispose() async {
    await stop();
    await _recorder.dispose();
  }
}
