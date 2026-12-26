import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

abstract class OrderSoundService {
  bool get enabled;
  set enabled(bool value);

  Future<void> playNewOrderAlert({bool force = false});

  Future<void> playStatusUpdateAlert();

  Uint8List buildNewOrderChimeWav();

  Uint8List buildStatusUpdateChimeWav();
}

class AudioOrderSoundService implements OrderSoundService {
  AudioOrderSoundService();

  AudioPlayer? _player;
  Uint8List? _newOrderWavCache;
  Uint8List? _statusUpdateWavCache;

  @override
  bool enabled = true;

  AudioPlayer _getPlayer() {
    return _player ??= AudioPlayer();
  }

  @override
  Future<void> playNewOrderAlert({bool force = false}) async {
    if (!enabled && !force) return;

    try {
      await HapticFeedback.heavyImpact();
    } catch (_) {}

    try {
      final wav = _newOrderWavCache ??= buildNewOrderChimeWav();
      final player = _getPlayer();
      await player.stop();
      await player.play(BytesSource(wav), volume: 1.0);
    } catch (_) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }
  }

  @override
  Future<void> playStatusUpdateAlert() async {
    if (!enabled) return;

    try {
      await HapticFeedback.lightImpact();
    } catch (_) {}

    try {
      final wav = _statusUpdateWavCache ??= buildStatusUpdateChimeWav();
      final player = _getPlayer();
      await player.stop();
      await player.play(BytesSource(wav), volume: 0.85);
    } catch (_) {
      try {
        await SystemSound.play(SystemSoundType.click);
      } catch (_) {}
    }
  }

  @override
  Uint8List buildNewOrderChimeWav() {
    // Campainha ascendente de 3 notas (A5 -> C#6 -> E6), estilo delivery
    return _synthesizeChimeWav(
      notes: const [
        (frequency: 880.0, startSec: 0.00, durationSec: 0.24),
        (frequency: 1108.73, startSec: 0.14, durationSec: 0.26),
        (frequency: 1318.51, startSec: 0.28, durationSec: 0.45),
      ],
      totalDurationSec: 0.78,
    );
  }

  @override
  Uint8List buildStatusUpdateChimeWav() {
    // Toque suave de 2 notas (G5 -> C6) para atualização de status
    return _synthesizeChimeWav(
      notes: const [
        (frequency: 783.99, startSec: 0.00, durationSec: 0.18),
        (frequency: 1046.50, startSec: 0.12, durationSec: 0.28),
      ],
      totalDurationSec: 0.44,
    );
  }

  Uint8List _synthesizeChimeWav({
    required List<({double frequency, double startSec, double durationSec})>
        notes,
    required double totalDurationSec,
  }) {
    const sampleRate = 22050;
    final totalSamples = (sampleRate * totalDurationSec).round();
    final dataSize = totalSamples * 2; // 16-bit mono PCM
    final buffer = ByteData(44 + dataSize);

    // RIFF WAV header
    void writeAscii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        buffer.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM header size
    buffer.setUint16(20, 1, Endian.little); // PCM format
    buffer.setUint16(22, 1, Endian.little); // Mono
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
    buffer.setUint16(32, 2, Endian.little); // Block align
    buffer.setUint16(34, 16, Endian.little); // Bits per sample
    writeAscii(36, 'data');
    buffer.setUint32(40, dataSize, Endian.little);

    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      var sample = 0.0;

      for (final note in notes) {
        final localT = t - note.startSec;
        if (localT >= 0 && localT <= note.durationSec) {
          final attack = localT < 0.01 ? localT / 0.01 : 1.0;
          final decay = math.exp(-5.5 * (localT / note.durationSec));
          final env = attack * decay;
          final fundamental = math.sin(2 * math.pi * note.frequency * localT);
          final harmonic =
              0.28 * math.sin(2 * math.pi * (note.frequency * 2) * localT);
          sample += (fundamental + harmonic) * env * 0.42;
        }
      }

      final clamped = sample.clamp(-1.0, 1.0);
      buffer.setInt16(44 + (i * 2), (clamped * 32767).round(), Endian.little);
    }

    return buffer.buffer.asUint8List();
  }
}
