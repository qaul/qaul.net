import 'dart:async';

import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chat_types/flutter_chat_types.dart' as types;
import 'package:flutter_test/flutter_test.dart';
import 'package:qaul_ui/screens/home/tabs/chat/widgets/chat.dart';

class _FakeGlobal extends GlobalAudioplayersPlatformInterface {
  @override
  Future<void> init() async {}

  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAudio extends AudioplayersPlatformInterface {
  final events = StreamController<AudioEvent>.broadcast();
  int durationCalls = 0;

  @override
  Future<void> create(String playerId) async {}
  @override
  Future<void> dispose(String playerId) async {}
  @override
  Future<void> stop(String playerId) async {}
  @override
  Future<void> release(String playerId) async {}
  @override
  Future<int?> getCurrentPosition(String playerId) async => 0;
  @override
  Future<void> setReleaseMode(String playerId, ReleaseMode mode) async {}
  @override
  Stream<AudioEvent> getEventStream(String playerId) => events.stream;
  @override
  Future<void> setSourceUrl(
    String playerId,
    String url, {
    bool? isLocal,
    String? mimeType,
  }) async {
    scheduleMicrotask(() {
      events.add(
        const AudioEvent(
          eventType: AudioEventType.duration,
          duration: Duration(seconds: 12),
        ),
      );
      events.add(
        const AudioEvent(eventType: AudioEventType.prepared, isPrepared: true),
      );
    });
  }

  @override
  Future<int?> getDuration(String playerId) async {
    durationCalls++;
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'audio duration comes from player events without a duration request',
    (tester) async {
      final oldPlatform = AudioplayersPlatformInterface.instance;
      final oldGlobal = GlobalAudioplayersPlatformInterface.instance;
      final fake = _FakeAudio();
      AudioplayersPlatformInterface.instance = fake;
      GlobalAudioplayersPlatformInterface.instance = _FakeGlobal();
      addTearDown(() async {
        AudioplayersPlatformInterface.instance = oldPlatform;
        GlobalAudioplayersPlatformInterface.instance = oldGlobal;
        await fake.events.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AudioMessageWidget(
              messageWidth: 240,
              message: types.AudioMessage(
                id: 'audio',
                author: const types.User(id: 'sender'),
                name: 'audio.m4a',
                uri: '/tmp/audio.m4a',
                size: 10,
                duration: Duration.zero,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('12 Seconds'), findsOneWidget);
      expect(fake.durationCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
