import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

// DATA - the alarm: a two-tone siren and vibration. The sound is made by the code below, so there is no sound file to
// ship and nothing to download. The player already in the app (video_player) also plays plain sound files. It stops by
// itself after a while.
abstract class AlarmSound {
  bool get isPlaying;
  Future<void> start();
  Future<void> stop();
}

class SirenSound implements AlarmSound {
  static const longest = Duration(seconds: 30);

  VideoPlayerController? _player;
  Timer? _vibrate;
  Timer? _limit;
  int _run = 0; // a stop while the player is still being prepared must win
  bool _playing = false;

  @override
  bool get isPlaying => _playing;

  // The player really moving forward (used by the tests).
  Future<Duration?> position() async => await _player?.position;

  @override
  Future<void> start() async {
    await stop();
    final mine = ++_run;
    _playing = true;
    HapticFeedback.vibrate();
    _vibrate = Timer.periodic(const Duration(milliseconds: 1500), (_) => HapticFeedback.vibrate());
    _limit = Timer(longest, stop);
    try {
      final file = File('${Directory.systemTemp.path}/aerosentry-siren.wav');
      await file.writeAsBytes(siren(), flush: true);
      final player = VideoPlayerController.file(file);
      await player.initialize();
      if (mine != _run) {
        await player.dispose();
        return;
      }
      _player = player;
      await player.setLooping(true);
      await player.setVolume(1);
      await player.play();
    } catch (_) {} // no sound on this device: the pop-up and the vibration still work
  }

  @override
  Future<void> stop() async {
    _run++;
    _playing = false;
    _vibrate?.cancel();
    _limit?.cancel();
    final player = _player;
    _player = null;
    await player?.dispose();
  }

  // One second of siren as a WAV file: 0.25 s high, 0.25 s low, twice.
  static Uint8List siren({int rate = 22050}) {
    final data = ByteData(44 + rate * 2);
    void text(int at, String value) {
      for (var i = 0; i < value.length; i++) {
        data.setUint8(at + i, value.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    data.setUint32(4, 36 + rate * 2, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // one channel
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little); // 16 bits
    text(36, 'data');
    data.setUint32(40, rate * 2, Endian.little);
    var phase = 0.0;
    for (var i = 0; i < rate; i++) {
      final frequency = (i ~/ (rate ~/ 4)) % 2 == 0 ? 960 : 720;
      phase += 2 * pi * frequency / rate;
      data.setInt16(44 + i * 2, (sin(phase) * 26000).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
