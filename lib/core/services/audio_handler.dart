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
    _subs.add(_player.playingStream.listen((_) => _broadcastState(_player.playbackEvent)));
    _subs.add(_player.durationStream.listen((dur) {
      final current = mediaItem.value;
      if (dur != null && dur > Duration.zero && current != null && current.duration != dur) {
        try {
          mediaItem.add(current.copyWith(duration: dur));
        } catch (_) {}
      }
    }));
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
      _subs.add(session.becomingNoisyEventStream.listen((_) => pause()));
      _subs.add(session.interruptionEventStream.listen((event) {
        if (event.begin) {
          if (event.type == AudioInterruptionType.duck) {
            _player.setVolume(0.35);
          } else {
            pause();
          }
        } else {
          if (event.type == AudioInterruptionType.duck) {
            _player.setVolume(1.0);
          } else if (event.type == AudioInterruptionType.pause) {
            play();
          }
        }
      }));
    } catch (_) {}
  }

  void updateNotificationConfig({required bool showMediaControls}) {
    _mediaControlsEnabled = showMediaControls;
    _broadcastState(_player.playbackEvent);
  }

  Future<void> loadAndPlay({
    required Track track,
    required Uri streamUri,
    required Map<String, String> headers,
    bool isLocalFile = false,
  }) async {
    try {
      final item = MediaItem(
        id: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration > Duration.zero ? track.duration : null,
        artUri: (track.artworkUrl != null && track.artworkUrl!.startsWith('http'))
            ? Uri.tryParse(track.artworkUrl!)
            : null,
      );
      mediaItem.add(item);
      queue.add([item]);
    } catch (_) {}

    final AudioSource source = isLocalFile || streamUri.scheme == 'file'
        ? AudioSource.file(streamUri.toFilePath())
        : AudioSource.uri(
            streamUri,
            headers: headers.isEmpty ? null : headers,
          );

    await _player.setAudioSource(source, preload: true);
    unawaited(_player.play().catchError((_) {}));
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
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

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

    try {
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
              : const {
                  MediaAction.play,
                  MediaAction.pause,
                  MediaAction.playPause,
                },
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
          queueIndex: 0,
        ),
      );
    } catch (_) {}
  }

  Future<void> disposeHandler() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _player.dispose();
  }
}
