import 'package:alaa_core/alaa_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  group('LyricsClient', () {
    test('prefers timed lyrics from lrclib', () async {
      final client = LyricsClient(
        client: MockClient((request) async {
          expect(request.url.toString(), startsWith('https://lrclib.net/api/get'));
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
          return http.Response('plain words', 200);
        }),
      );

      final result = await client.lookup(artist: 'A', title: 'B');
      expect(result, isNotNull);
      expect(result!.source, LyricsSource.lyricsOvh);
      expect(result.synced, isFalse);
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
  });
}
