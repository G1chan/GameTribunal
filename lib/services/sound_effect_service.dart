import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/services.dart';

/// Flame Audio 기반 효과음 재생 서비스
/// - assets/audio/에 실제 파일이 등록된 경우에만 FlameAudio.play 호출
/// - 파일이 없으면 불필요한 WebAudioError 로그 없이 조용히 시스템 사운드/햅틱 폴백
class SoundEffectService {
  SoundEffectService._();
  static final instance = SoundEffectService._();

  bool _muted = false;
  Set<String>? _bundledAssets;

  bool get isMuted => _muted;

  void toggleMute() => _muted = !_muted;

  Future<void> playGavel() => _playOrFallback('gavel.mp3', volume: 0.75);

  Future<void> playBubblePop() => _playOrFallback('pop.mp3', volume: 0.55);

  Future<void> playStep() => _playOrFallback('step.mp3', volume: 0.35);

  Future<void> playBonk() =>
      _playOrFallback('bonk.mp3', volume: 0.80, heavyHaptic: true);

  Future<void> playThrow() =>
      _playOrFallback('throw.mp3', volume: 0.65, heavyHaptic: false);

  Future<bool> _hasAudioAsset(String fileName) async {
    if (_bundledAssets == null) {
      try {
        final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
        _bundledAssets = manifest.listAssets().toSet();
      } catch (_) {
        _bundledAssets = const <String>{};
      }
    }
    return _bundledAssets!.contains('assets/audio/$fileName');
  }

  Future<void> _playOrFallback(
    String fileName, {
    double volume = 0.6,
    bool heavyHaptic = false,
  }) async {
    if (_muted) return;

    if (await _hasAudioAsset(fileName)) {
      try {
        await FlameAudio.play(fileName, volume: volume);
        return;
      } catch (_) {}
    }

    try {
      await SystemSound.play(SystemSoundType.click);
      if (heavyHaptic) {
        await HapticFeedback.mediumImpact();
      } else {
        await HapticFeedback.lightImpact();
      }
    } catch (_) {}
  }
}