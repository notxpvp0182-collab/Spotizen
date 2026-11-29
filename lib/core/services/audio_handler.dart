import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../models/media_models.dart';

class SpitizenAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player = AudioPlayer();
  VoidCallback? onSkipNext;
  VoidCallback? onSkipPrevious;
  VoidCallback? onTrackCompleted;

  bool _mediaControlsEnabled = true;
  final List<StreamSubscription<dynamic>> _subs = [];

  AudioPlayer get player => _player;

  SpitizenAudioHandler() {
    _initSession();
    _subs.add(_player.playbackEventStream.listen(_broadcastState));
    _subs.add(_player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        onTrackCompleted?.call();
      }
    }));
  }

  Future<void> _initSession() async {
    if (kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _subs.add(session.becomingNoisyEventStream.listen((_) {
        pause();
      }));
      _subs.add(session.interruptionEventStream.listen((event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(0.35);
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              pause();
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(1.0);
            case AudioInterruptionType.pause:
              play();
            case AudioInterruptionType.unknown:
              break;
          }
        }
      }));
    } catch (_) {
      // Safe degradation on desktop / test environments
    }
  }

  void updateNotificationConfig({required bool showMediaControls}) {
    _mediaControlsEnabled = showMediaControls;
    _broadcastState(_player.playbackEvent);
  }

  Future<void> loadAndPlay({
    required Track track,
    required Uri streamUri,
    required Map<String, String> headers,
  }) async {
    mediaItem.add(
      MediaItem(
        id: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration > Duration.zero ? track.duration : null,
        artUri: (track.artworkUrl != null && track.artworkUrl!.isNotEmpty)
            ? Uri.tryParse(track.artworkUrl!)
            : null,
      ),
    );
    await _player.setAudioSource(
      AudioSource.uri(streamUri, headers: headers),
    );
    await _player.play();
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async => onSkipNext?.call();

  @override
  Future<void> skipToPrevious() async => onSkipPrevious?.call();

  void _broadcastState(PlaybackEvent event) {
    final playing = _player.playing;
    final controls = _mediaControlsEnabled
        ? <MediaControl>[
            MediaControl.skipToPrevious,
            playing ? MediaControl.pause : MediaControl.play,
            MediaControl.skipToNext,
          ]
        : <MediaControl>[
            playing ? MediaControl.pause : MediaControl.play,
          ];

    playbackState.add(
      playbackState.value.copyWith(
        controls: controls,
        systemActions: _mediaControlsEnabled
            ? const {
                MediaAction.seek,
                MediaAction.seekForward,
                MediaAction.seekBackward,
                MediaAction.skipToNext,
                MediaAction.skipToPrevious,
              }
            : const {MediaAction.playPause},
        androidCompactActionIndices: _mediaControlsEnabled ? const [0, 1, 2] : const [0],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[_player.processingState]!,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: event.currentIndex,
      ),
    );
  }

  Future<void> disposeHandler() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _player.dispose();
  }
}
