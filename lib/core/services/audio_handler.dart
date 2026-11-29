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
    _subs.add(_player.playbackEventStream.listen((_) => _broadcastState()));
    _subs.add(_player.playingStream.listen((_) => _broadcastState()));
    _subs.add(_player.processingStateStream.listen((state) {
      _broadcastState();
      if (state == ProcessingState.completed) {
        onTrackCompleted?.call();
      }
    }));
    // Update MediaItem duration as soon as ExoPlayer reads real length so Lock Screen seekbar works!
    _subs.add(_player.durationStream.listen((dur) {
      final current = mediaItem.value;
      if (dur != null && dur > Duration.zero && current != null && current.duration != dur) {
        mediaItem.add(current.copyWith(duration: dur));
      }
    }));
  }

  Future<void> _initSession() async {
    if (kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _subs.add(session.becomingNoisyEventStream.listen((_) => pause()));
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
    } catch (_) {}
  }

  void updateNotificationConfig({required bool showMediaControls}) {
    _mediaControlsEnabled = showMediaControls;
    _broadcastState();
  }

  Future<void> stopCurrentImmediate() async {
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> loadAndPlay({
    required Track track,
    required Uri streamUri,
    required Map<String, String> headers,
    bool isLocalFile = false,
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
    _broadcastState();

    final source = isLocalFile
        ? AudioSource.file(streamUri.toFilePath())
        : AudioSource.uri(streamUri, headers: headers);

    await _player.setAudioSource(source);
    await _player.play();
    _broadcastState();
  }

  @override
  Future<void> play() async {
    await _player.play();
    _broadcastState();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _broadcastState();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _broadcastState();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _broadcastState();
  }

  @override
  Future<void> skipToNext() async => onSkipNext?.call();

  @override
  Future<void> skipToPrevious() async => onSkipPrevious?.call();

  void _broadcastState() {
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
                MediaAction.play,
                MediaAction.pause,
                MediaAction.playPause,
                MediaAction.stop,
                MediaAction.seek,
                MediaAction.seekForward,
                MediaAction.seekBackward,
                MediaAction.skipToNext,
                MediaAction.skipToPrevious,
              }
            : const {MediaAction.play, MediaAction.pause, MediaAction.playPause},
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
        queueIndex: _player.currentIndex ?? 0,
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
