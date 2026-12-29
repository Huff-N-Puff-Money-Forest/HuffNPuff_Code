import 'dart:async';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../native_shell/bgm_arbiter.dart';

/// Procedural PCM WAV synthesizer + low-latency SFX & cozy forest BGM player.
/// Works 100% offline with zero external audio assets and degrades safely in tests.
class AudioService {
  AudioService._();
  static final AudioService instance = AudioService._();

  bool sfxEnabled = true;
  bool musicEnabled = true;
  bool hapticEnabled = true;

  bool _initialized = false;
  bool _bgmPlaying = false;
  bool _musicListenerAttached = false;
  final Map<String, Uint8List> _sfxBank = {};
  Uint8List? _bgmBytes;
  final List<AudioPlayer> _pool = [];
  AudioPlayer? _bgmPlayer;
  int _poolIdx = 0;
  final Map<String, int> _lastPlayMs = {};

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      _buildSfxBank();
      for (int i = 0; i < 6; i++) {
        final p = AudioPlayer(playerId: 'sfx_$i');
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setPlayerMode(PlayerMode.lowLatency);
        _pool.add(p);
      }
      _bgmPlayer = AudioPlayer(playerId: 'bgm_forest');
      await _bgmPlayer!.setReleaseMode(ReleaseMode.loop);
      await _bgmPlayer!.setVolume(0.22);
    } catch (_) {
      // Safe no-op in headless/widget-test environments without native audio plugins.
      _pool.clear();
      _bgmPlayer = null;
    }
    _attachMusicService();
  }

  void _attachMusicService() {
    if (!_musicListenerAttached) {
      BgmArbiter.shared.activeState.addListener(_onMusicShouldPlayChanged);
      _musicListenerAttached = true;
    }
    _syncBgmWithMusicService(BgmArbiter.shared.activeState.value);
  }

  void _onMusicShouldPlayChanged() {
    _syncBgmWithMusicService(BgmArbiter.shared.activeState.value);
  }

  void _syncBgmWithMusicService(bool shouldPlay) {
    if (shouldPlay && musicEnabled) {
      unawaited(startBgm());
    } else {
      unawaited(stopBgm());
    }
  }

  Future<void> dispose() async {
    if (_musicListenerAttached) {
      BgmArbiter.shared.activeState.removeListener(_onMusicShouldPlayChanged);
      _musicListenerAttached = false;
    }
    await stopBgm();
  }

  void updateSettings({
    required bool sfx,
    required bool music,
    required bool haptic,
  }) {
    sfxEnabled = sfx;
    musicEnabled = music;
    hapticEnabled = haptic;
    BgmArbiter.shared.setUserPreference(musicEnabled);
    _syncBgmWithMusicService(BgmArbiter.shared.activeState.value);
  }

  Future<void> startBgm() async {
    if (!musicEnabled ||
        !BgmArbiter.shared.activeState.value ||
        _bgmPlaying ||
        _bgmPlayer == null ||
        _bgmBytes == null) {
      return;
    }
    try {
      _bgmPlaying = true;
      await _bgmPlayer!.play(BytesSource(_bgmBytes!, mimeType: 'audio/wav'));
    } catch (_) {
      _bgmPlaying = false;
    }
  }

  Future<void> stopBgm() async {
    if (!_bgmPlaying || _bgmPlayer == null) return;
    try {
      _bgmPlaying = false;
      await _bgmPlayer!.stop();
    } catch (_) {}
  }

  void play(String key, {double volume = 0.65, int minGapMs = 45}) {
    if (!sfxEnabled || _pool.isEmpty) return;
    final bytes = _sfxBank[key];
    if (bytes == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final last = _lastPlayMs[key] ?? 0;
    if (nowMs - last < minGapMs) return;
    _lastPlayMs[key] = nowMs;

    try {
      final p = _pool[_poolIdx % _pool.length];
      _poolIdx++;
      p.setVolume(volume.clamp(0.0, 1.0));
      p.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (_) {}
  }

  void hapticLight() {
    if (!hapticEnabled) return;
    try {
      HapticFeedback.lightImpact();
    } catch (_) {}
  }

  void hapticMedium() {
    if (!hapticEnabled) return;
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  void hapticHeavy() {
    if (!hapticEnabled) return;
    try {
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  void tap() {
    play('tap', volume: 0.45, minGapMs: 35);
    hapticLight();
  }

  void coin() => play('coin', volume: 0.42, minGapMs: 55);
  void puff() => play('puff', volume: 0.30, minGapMs: 70);
  void hit() => play('hit', volume: 0.32, minGapMs: 50);
  void crit() => play('crit', volume: 0.50, minGapMs: 65);
  void hurt() {
    play('hurt', volume: 0.58, minGapMs: 120);
    hapticMedium();
  }

  void levelUp() {
    play('levelup', volume: 0.65, minGapMs: 150);
    hapticMedium();
  }

  void wave() {
    play('wave', volume: 0.60, minGapMs: 180);
    hapticLight();
  }

  void chest() {
    play('chest', volume: 0.68, minGapMs: 150);
    hapticMedium();
  }

  void dash() {
    play('dash', volume: 0.48, minGapMs: 120);
    hapticLight();
  }

  void boom() {
    play('boom', volume: 0.62, minGapMs: 100);
    hapticHeavy();
  }

  void bossWarn() {
    play('boss_warn', volume: 0.68, minGapMs: 250);
    hapticHeavy();
  }

  void rankUp() {
    play('rankup', volume: 0.72, minGapMs: 250);
    hapticHeavy();
  }

  void _buildSfxBank() {
    _sfxBank['tap'] = _synthNotes([
      _Tone(660, 0.045, wave: _Wave.triangle, vol: 0.42),
    ]);
    _sfxBank['coin'] = _synthNotes([
      _Tone(987.77, 0.055, wave: _Wave.triangle, vol: 0.40),
      _Tone(1318.5, 0.085, start: 0.045, wave: _Wave.sine, vol: 0.38),
    ]);
    _sfxBank['puff'] = _synthNotes([
      _Tone(520, 0.055, endFreq: 860, wave: _Wave.sine, vol: 0.28),
    ]);
    _sfxBank['hit'] = _synthNotes([
      _Tone(240, 0.05, endFreq: 130, wave: _Wave.saw, vol: 0.34),
    ]);
    _sfxBank['crit'] = _synthNotes([
      _Tone(440, 0.06, endFreq: 880, wave: _Wave.triangle, vol: 0.45),
      _Tone(1174, 0.09, start: 0.03, wave: _Wave.sine, vol: 0.36),
    ]);
    _sfxBank['hurt'] = _synthNotes([
      _Tone(170, 0.16, endFreq: 75, wave: _Wave.saw, vol: 0.52),
    ]);
    _sfxBank['dash'] = _synthNotes([
      _Tone(320, 0.11, endFreq: 760, wave: _Wave.sine, vol: 0.36),
    ]);
    _sfxBank['boom'] = _synthNotes([
      _Tone(135, 0.26, endFreq: 42, wave: _Wave.noise, vol: 0.60),
      _Tone(110, 0.24, endFreq: 48, wave: _Wave.saw, vol: 0.42),
    ]);
    _sfxBank['boss_warn'] = _synthNotes([
      _Tone(220, 0.16, endFreq: 165, wave: _Wave.saw, vol: 0.45),
      _Tone(165, 0.22, start: 0.14, endFreq: 110, wave: _Wave.saw, vol: 0.48),
    ]);
    _sfxBank['levelup'] = _synthNotes([
      _Tone(523.25, 0.08, wave: _Wave.triangle, vol: 0.46),
      _Tone(659.25, 0.08, start: 0.07, wave: _Wave.triangle, vol: 0.46),
      _Tone(783.99, 0.10, start: 0.14, wave: _Wave.triangle, vol: 0.48),
      _Tone(1046.5, 0.18, start: 0.22, wave: _Wave.sine, vol: 0.50),
    ]);
    _sfxBank['wave'] = _synthNotes([
      _Tone(440, 0.10, wave: _Wave.triangle, vol: 0.42),
      _Tone(554.37, 0.10, start: 0.09, wave: _Wave.triangle, vol: 0.42),
      _Tone(659.25, 0.18, start: 0.18, wave: _Wave.sine, vol: 0.46),
    ]);
    _sfxBank['chest'] = _synthNotes([
      _Tone(587.33, 0.07, wave: _Wave.triangle, vol: 0.44),
      _Tone(880.0, 0.08, start: 0.06, wave: _Wave.triangle, vol: 0.48),
      _Tone(1174.66, 0.16, start: 0.13, wave: _Wave.sine, vol: 0.50),
    ]);
    _sfxBank['rankup'] = _synthNotes([
      _Tone(392.0, 0.11, wave: _Wave.triangle, vol: 0.44),
      _Tone(523.25, 0.11, start: 0.10, wave: _Wave.triangle, vol: 0.48),
      _Tone(659.25, 0.12, start: 0.20, wave: _Wave.triangle, vol: 0.50),
      _Tone(783.99, 0.14, start: 0.30, wave: _Wave.triangle, vol: 0.52),
      _Tone(1046.5, 0.36, start: 0.42, wave: _Wave.sine, vol: 0.55),
    ]);

    // Cozy 8-second looping enchanted forest harp/flute arpeggio.
    _bgmBytes = _buildForestBgm();
  }

  Uint8List _buildForestBgm() {
    const sampleRate = 16000;
    const totalSec = 8.0;
    final notes = <_Tone>[];
    // Warm D-major / pentatonic woodland progression (D - A - Bm - G)
    const chords = [
      [293.66, 369.99, 440.00, 587.33], // D
      [220.00, 277.18, 329.63, 440.00], // A
      [246.94, 293.66, 369.99, 493.88], // Bm
      [196.00, 246.94, 293.66, 392.00], // G
    ];
    for (int bar = 0; bar < 4; bar++) {
      final t0 = bar * 2.0;
      final c = chords[bar];
      // Soft bass pad
      notes.add(_Tone(c[0] * 0.5, 1.85, start: t0, wave: _Wave.sine, vol: 0.16));
      // Plucked harp notes
      for (int step = 0; step < 8; step++) {
        final freq = c[step % 4] * (step >= 4 ? 1.0 : 1.0);
        notes.add(
          _Tone(
            freq,
            0.36,
            start: t0 + step * 0.25,
            wave: _Wave.triangle,
            vol: step % 2 == 0 ? 0.15 : 0.10,
          ),
        );
      }
    }
    return _synthNotes(notes, sampleRate: sampleRate, fixedDuration: totalSec);
  }

  Uint8List _synthNotes(
    List<_Tone> tones, {
    int sampleRate = 22050,
    double? fixedDuration,
  }) {
    double maxEnd = 0.05;
    for (final t in tones) {
      maxEnd = math.max(maxEnd, t.start + t.dur + 0.02);
    }
    final duration = fixedDuration ?? maxEnd;
    final sampleCount = (duration * sampleRate).ceil();
    final mix = Float64List(sampleCount);
    final rng = math.Random(42);

    for (final tone in tones) {
      final startIdx = (tone.start * sampleRate).floor().clamp(0, sampleCount);
      final len = (tone.dur * sampleRate).floor();
      final endIdx = math.min(sampleCount, startIdx + len);
      double phase = 0;
      for (int i = startIdx; i < endIdx; i++) {
        final localT = (i - startIdx) / len;
        final freq = tone.endFreq == null
            ? tone.freq
            : tone.freq + (tone.endFreq! - tone.freq) * localT;
        phase += 2 * math.pi * freq / sampleRate;
        double s;
        switch (tone.wave) {
          case _Wave.sine:
            s = math.sin(phase);
            break;
          case _Wave.triangle:
            s = 2 / math.pi * math.asin(math.sin(phase));
            break;
          case _Wave.saw:
            s = ((phase / math.pi) % 2.0) - 1.0;
            break;
          case _Wave.noise:
            s = rng.nextDouble() * 2.0 - 1.0;
            break;
        }
        // Smooth attack & exponential decay envelope
        final attack = math.min(1.0, localT * 14.0);
        final decay = math.pow(1.0 - localT, 1.8).toDouble();
        mix[i] += s * tone.vol * attack * decay;
      }
    }

    // Encode 16-bit mono PCM WAV
    final dataLen = sampleCount * 2;
    final bytes = ByteData(44 + dataLen);
    void writeAscii(int offset, String str) {
      for (int i = 0; i < str.length; i++) {
        bytes.setUint8(offset + i, str.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    bytes.setUint32(4, 36 + dataLen, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little); // PCM
    bytes.setUint16(22, 1, Endian.little); // Mono
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    bytes.setUint32(40, dataLen, Endian.little);

    for (int i = 0; i < sampleCount; i++) {
      final v = (mix[i].clamp(-0.98, 0.98) * 32767).round();
      bytes.setInt16(44 + i * 2, v, Endian.little);
    }
    return bytes.buffer.asUint8List();
  }
}

enum _Wave { sine, triangle, saw, noise }

class _Tone {
  final double freq;
  final double? endFreq;
  final double dur;
  final double start;
  final _Wave wave;
  final double vol;

  const _Tone(
    this.freq,
    this.dur, {
    this.endFreq,
    this.start = 0,
    this.wave = _Wave.sine,
    this.vol = 0.4,
  });
}
