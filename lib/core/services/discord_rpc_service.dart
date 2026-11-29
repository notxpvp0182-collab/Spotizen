import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import '../models/media_models.dart';

typedef _CreateFileWNative = IntPtr Function(
  Pointer<Utf16> lpFileName,
  Uint32 dwDesiredAccess,
  Uint32 dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  Uint32 dwCreationDisposition,
  Uint32 dwFlagsAndAttributes,
  IntPtr hTemplateFile,
);
typedef _CreateFileWDart = int Function(
  Pointer<Utf16> lpFileName,
  int dwDesiredAccess,
  int dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  int dwCreationDisposition,
  int dwFlagsAndAttributes,
  int hTemplateFile,
);

typedef _WriteFileNative = Int32 Function(
  IntPtr hFile,
  Pointer<Uint8> lpBuffer,
  Uint32 nNumberOfBytesToWrite,
  Pointer<Uint32> lpNumberOfBytesWritten,
  Pointer<Void> lpOverlapped,
);
typedef _WriteFileDart = int Function(
  int hFile,
  Pointer<Uint8> lpBuffer,
  int nNumberOfBytesToWrite,
  Pointer<Uint32> lpNumberOfBytesWritten,
  Pointer<Void> lpOverlapped,
);

typedef _ReadFileNative = Int32 Function(
  IntPtr hFile,
  Pointer<Uint8> lpBuffer,
  Uint32 nNumberOfBytesToRead,
  Pointer<Uint32> lpNumberOfBytesRead,
  Pointer<Void> lpOverlapped,
);
typedef _ReadFileDart = int Function(
  int hFile,
  Pointer<Uint8> lpBuffer,
  int nNumberOfBytesToRead,
  Pointer<Uint32> lpNumberOfBytesRead,
  Pointer<Void> lpOverlapped,
);

typedef _CloseHandleNative = Int32 Function(IntPtr hObject);
typedef _CloseHandleDart = int Function(int hObject);

/// Pure-Dart Windows Discord Desktop IPC client (Named Pipe \\.\pipe\discord-ipc-0..9)
class DiscordRpcService {
  static const int _genericReadWrite = 0xC0000000;
  static const int _openExisting = 3;
  static const int _invalidHandle = -1;

  DynamicLibrary? _kernel32;
  _CreateFileWDart? _createFileW;
  _WriteFileDart? _writeFile;
  _ReadFileDart? _readFile;
  _CloseHandleDart? _closeHandle;

  int _pipeHandle = _invalidHandle;
  String _activeClientId = '';
  int _nonceCounter = 0;

  bool get isSupported => !kIsWeb && Platform.isWindows;
  bool get isConnected => _pipeHandle != _invalidHandle;

  void _loadKernel32() {
    if (_kernel32 != null || !isSupported) return;
    try {
      final lib = DynamicLibrary.open('kernel32.dll');
      _createFileW = lib.lookupFunction<_CreateFileWNative, _CreateFileWDart>('CreateFileW');
      _writeFile = lib.lookupFunction<_WriteFileNative, _WriteFileDart>('WriteFile');
      _readFile = lib.lookupFunction<_ReadFileNative, _ReadFileDart>('ReadFile');
      _closeHandle = lib.lookupFunction<_CloseHandleNative, _CloseHandleDart>('CloseHandle');
      _kernel32 = lib;
    } catch (_) {}
  }

  bool _connect(String clientId) {
    if (!isSupported || clientId.trim().isEmpty) return false;
    _loadKernel32();
    if (_createFileW == null) return false;

    if (_pipeHandle != _invalidHandle && _activeClientId == clientId) {
      return true;
    }
    disconnect();

    for (int i = 0; i < 10; i++) {
      final pipePath = '\\\\.\\pipe\\discord-ipc-$i';
      final namePtr = pipePath.toNativeUtf16();
      try {
        final handle = _createFileW!(
          namePtr,
          _genericReadWrite,
          0,
          nullptr,
          _openExisting,
          0,
          0,
        );
        if (handle != _invalidHandle && handle != 0) {
          _pipeHandle = handle;
          _activeClientId = clientId;
          final ok = _sendFrame(0, {'v': 1, 'client_id': clientId});
          if (ok) {
            _drainResponse();
            return true;
          }
          disconnect();
        }
      } catch (_) {
        disconnect();
      } finally {
        calloc.free(namePtr);
      }
    }
    return false;
  }

  bool _sendFrame(int opcode, Map<String, dynamic> payload) {
    if (_pipeHandle == _invalidHandle || _writeFile == null) return false;
    final jsonBytes = utf8.encode(jsonEncode(payload));
    final packet = Uint8List(8 + jsonBytes.length);
    final bd = ByteData.sublistView(packet);
    bd.setUint32(0, opcode, Endian.little);
    bd.setUint32(4, jsonBytes.length, Endian.little);
    packet.setRange(8, packet.length, jsonBytes);

    final bufPtr = calloc<Uint8>(packet.length);
    final writtenPtr = calloc<Uint32>();
    try {
      bufPtr.asTypedList(packet.length).setAll(0, packet);
      final ok = _writeFile!(_pipeHandle, bufPtr, packet.length, writtenPtr, nullptr);
      return ok != 0;
    } catch (_) {
      return false;
    } finally {
      calloc.free(bufPtr);
      calloc.free(writtenPtr);
    }
  }

  void _drainResponse() {
    if (_pipeHandle == _invalidHandle || _readFile == null) return;
    final bufPtr = calloc<Uint8>(4096);
    final readPtr = calloc<Uint32>();
    try {
      _readFile!(_pipeHandle, bufPtr, 4096, readPtr, nullptr);
    } catch (_) {
    } finally {
      calloc.free(bufPtr);
      calloc.free(readPtr);
    }
  }

  void updateListening({
    required bool enabled,
    required String clientId,
    required Track? track,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) {
    if (!isSupported) return;
    final cleanId = clientId.trim();
    if (!enabled || cleanId.isEmpty || track == null) {
      clearPresence();
      return;
    }

    if (!_connect(cleanId)) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final startSec = ((nowMs - position.inMilliseconds) / 1000).floor();
    final endSec = duration.inMilliseconds > 0
        ? ((nowMs + (duration.inMilliseconds - position.inMilliseconds)) / 1000).floor()
        : null;

    final title = track.title.length > 120 ? '${track.title.substring(0, 117)}...' : track.title;
    final artistLine = isPlaying ? 'by ${track.artist}' : 'Paused • ${track.artist}';
    final state = artistLine.length > 120 ? '${artistLine.substring(0, 117)}...' : artistLine;

    final activity = <String, dynamic>{
      'type': 2, // 2 = Listening (Spotify-style Listening status)
      'status_display_type': 1,
      'details': title.length < 2 ? '$title ' : title,
      'state': state.length < 2 ? '$state ' : state,
      'assets': <String, dynamic>{
        if (track.artworkUrl != null && track.artworkUrl!.startsWith('http'))
          'large_image': track.artworkUrl,
        'large_text': '${track.album} • Spotizen',
      },
      if (isPlaying && endSec != null && endSec > startSec)
        'timestamps': <String, dynamic>{
          'start': startSec,
          'end': endSec,
        },
    };

    final sent = _sendFrame(1, {
      'cmd': 'SET_ACTIVITY',
      'args': {
        'pid': pid,
        'activity': activity,
      },
      'nonce': 'spotizen-${++_nonceCounter}',
    });
    if (!sent) {
      disconnect();
    }
  }

  void clearPresence() {
    if (!isSupported || _pipeHandle == _invalidHandle) return;
    _sendFrame(1, {
      'cmd': 'SET_ACTIVITY',
      'args': {
        'pid': pid,
        'activity': null,
      },
      'nonce': 'spotizen-clear-${++_nonceCounter}',
    });
  }

  void disconnect() {
    if (_pipeHandle != _invalidHandle && _closeHandle != null) {
      try {
        _closeHandle!(_pipeHandle);
      } catch (_) {}
    }
    _pipeHandle = _invalidHandle;
    _activeClientId = '';
  }

  void dispose() {
    clearPresence();
    disconnect();
  }
}
