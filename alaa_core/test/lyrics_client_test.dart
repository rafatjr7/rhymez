import 'dart:async';
import 'dart:convert';

import 'package:alaa_core/alaa_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  group('LyricsClient', () {
    test('prefers timed lyrics from lrclib', () async {
      final client = LyricsClient(
        client: MockClient((request) async {
          expect(
            request.url.toString(),
            startsWith('https://lrclib.net/api/get'),
          );
          expect(request.url.queryParameters['artist_name'], 'Motive');
          expect(request.url.queryParameters['track_name'], 'Ya Salem');
          expect(request.url.queryParameters['duration'], '215');
          return http.Response('''
            {"trackName":"Ya Salem","artistName":"Motive","duration":215.2,
             "plainLyrics":"line one\\nline two",
             "syncedLyrics":"[00:12.00]line one\\n[00:15.00]line two"}''', 200);
        }),
      );

      final result = await client.lookup(
        artist: 'Motive',
        title: 'Ya Salem',
        duration: const Duration(seconds: 215),
      );
      expect(result, isNotNull);
      expect(result!.synced, isTrue);
      expect(result.source, LyricsSource.lrclib);
      expect(result.text, contains('[00:12.00]'));
    });

    test('falls back to plain lyrics from lrclib', () async {
      final client = LyricsClient(
        client: MockClient(
          (_) async => http.Response('{"plainLyrics":"just words"}', 200),
        ),
      );
      final result = await client.lookup(artist: 'A', title: 'B');
      expect(result!.synced, isFalse);
      expect(result.text, 'just words');
    });

    test('falls back to lyrics.ovh when lrclib has nothing', () async {
      final client = LyricsClient(
        client: MockClient((request) async {
          if (request.url.host == 'lrclib.net') {
            return http.Response('not found', 404);
          }
          return http.Response(
            jsonEncode({'lyrics': 'line one\nline two'}),
            200,
          );
        }),
      );

      final result = await client.lookup(artist: 'A', title: 'B');
      expect(result, isNotNull);
      expect(result!.source, LyricsSource.lyricsOvh);
      expect(result.synced, isFalse);
      expect(result.text, 'line one\nline two');
    });

    test('returns null when neither service has the song', () async {
      final client = LyricsClient(
        client: MockClient((_) async => http.Response('not found', 404)),
      );
      expect(await client.lookup(artist: 'A', title: 'B'), isNull);
    });

    test('returns null when the network fails', () async {
      final client = LyricsClient(
        client: MockClient((_) async => throw Exception('offline')),
      );
      expect(await client.lookup(artist: 'A', title: 'B'), isNull);
    });

    test(
      'encodes artist/title segments and decodes Unicode JSON lyrics',
      () async {
        final client = LyricsClient(
          client: MockClient((request) async {
            if (request.url.host == 'lrclib.net') return http.Response('', 404);
            expect(request.url.pathSegments, ['v1', 'AC/DC', 'Song #1?']);
            expect(request.url.query, isEmpty);
            return http.Response.bytes(
              utf8.encode(jsonEncode({'lyrics': '  مرحبا\nالعالم  '})),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        final result = await client.lookup(artist: 'AC/DC', title: 'Song #1?');
        expect(result!.text, 'مرحبا\nالعالم');
      },
    );

    for (final body in ['not json', '[]', '{}', '{"lyrics":123}']) {
      test(
        'does not cache malformed fallback payload $body as lyrics',
        () async {
          final client = LyricsClient(
            client: MockClient(
              (request) async => http.Response(
                request.url.host == 'lrclib.net' ? '' : body,
                request.url.host == 'lrclib.net' ? 404 : 200,
              ),
            ),
          );
          final outcome = await client.lookupWithStatus(
            artist: 'A',
            title: 'B',
          );
          expect(outcome.lyrics, isNull);
          expect(outcome.temporaryFailure, isTrue);
        },
      );
    }

    test('a real no-match is distinct from an outage', () async {
      final client = LyricsClient(
        client: MockClient((_) async => http.Response('', 404)),
      );
      final outcome = await client.lookupWithStatus(artist: 'A', title: 'B');
      expect(outcome.lyrics, isNull);
      expect(outcome.temporaryFailure, isFalse);
    });

    test('preserves rate-limit backoff when the fallback succeeds', () async {
      final client = LyricsClient(
        client: MockClient((request) async {
          if (request.url.host == 'lrclib.net') {
            return http.Response('', 429, headers: {'retry-after': '3600'});
          }
          return http.Response('{"lyrics":"Words"}', 200);
        }),
      );
      final outcome = await client.lookupWithStatus(artist: 'A', title: 'B');
      expect(outcome.lyrics!.text, 'Words');
      expect(outcome.temporaryFailure, isTrue);
      expect(outcome.retryAfter, ['3600']);
    });

    test('network exceptions and timeouts are retryable', () async {
      for (final error in [
        http.ClientException('offline'),
        TimeoutException('slow'),
      ]) {
        final client = LyricsClient(
          client: MockClient((_) async => throw error),
        );
        final outcome = await client.lookupWithStatus(artist: 'A', title: 'B');
        expect(outcome.lyrics, isNull);
        expect(outcome.temporaryFailure, isTrue);
      }
    });

    test(
      'an instrumental record does not get unrelated fallback lyrics',
      () async {
        var calls = 0;
        final client = LyricsClient(
          client: MockClient((_) async {
            calls++;
            return http.Response('{"instrumental":true}', 200);
          }),
        );
        final outcome = await client.lookupWithStatus(artist: 'A', title: 'B');
        expect(outcome.instrumental, isTrue);
        expect(outcome.lyrics, isNull);
        expect(calls, 1);
      },
    );
  });
}
