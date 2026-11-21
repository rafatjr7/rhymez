import 'dart:convert';
import 'package:alaa_core/alaa_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  group('manual artwork search', () {
    test('uses the requested storefront and caches repeated results', () async {
      var calls = 0;
      final client = ArtworkClient(
        client: MockClient((request) async {
          calls++;
          expect(request.url.queryParameters['country'], 'TR');
          return http.Response(
            '{"results":[{"artworkUrl100":"https://example.com/100x100bb.jpg"}]}',
            200,
          );
        }),
      );
      for (var i = 0; i < 2; i++) {
        final result = await client.search(
          artist: 'BLOK3',
          title: 'ESCOBAR',
          country: 'TR',
        );
        expect(result.results, hasLength(1));
      }
      expect(calls, 1);
    });

    test(
      'honors rate-limit cooldown across manual and automatic searches',
      () async {
        var calls = 0;
        final client = ArtworkClient(
          client: MockClient((_) async {
            calls++;
            return http.Response('busy', 429, headers: {'retry-after': '120'});
          }),
        );
        await client.lookupAll(artist: 'Artist', title: 'One');
        final result = await client.search(artist: 'Artist', title: 'Two');
        expect(result.failure, ArtworkSearchFailure.rateLimited);
        expect(calls, 1);
      },
    );
    test(
      'simplifies artist lists and noisy titles after an empty result',
      () async {
        final terms = <String>[];
        final client = ArtworkClient(
          client: MockClient((request) async {
            terms.add(request.url.queryParameters['term']!);
            expect(request.url.queryParameters['media'], 'music');
            expect(request.url.queryParameters['country'], 'US');
            expect(request.url.queryParameters['limit'], '25');
            return http.Response(
              jsonEncode({
                'results': terms.length == 1
                    ? <Map<String, String>>[]
                    : [
                        {'artworkUrl100': 'https://example.com/100x100bb.jpg'},
                      ],
              }),
              200,
            );
          }),
        );
        final result = await client.search(
          artist: 'Artist, Guest',
          title: 'Song (Official Video).mp3',
        );
        expect(terms, [
          'Artist, Guest Song (Official Video).mp3',
          'Artist Song',
        ]);
        expect(result.results, hasLength(1));
        expect(result.failure, isNull);
      },
    );

    test('can find a cover by title when the artist tag is wrong', () async {
      final terms = <String>[];
      final client = ArtworkClient(
        client: MockClient((request) async {
          final term = request.url.queryParameters['term'];
          terms.add(term!);
          return http.Response(
            jsonEncode({
              'results': term == 'Song'
                  ? [
                      {'artworkUrl100': 'https://example.com/100x100bb.jpg'},
                    ]
                  : <Map<String, String>>[],
            }),
            200,
          );
        }),
      );
      final result = await client.search(artist: 'Wrong artist', title: 'Song');
      expect(terms, ['Wrong artist Song', 'Song']);
      expect(result.results, hasLength(1));
    });

    test(
      'rate limiting stops fallback requests and is visible to callers',
      () async {
        var calls = 0;
        final client = ArtworkClient(
          client: MockClient((_) async {
            calls++;
            return http.Response('slow down', 429);
          }),
        );
        final result = await client.search(
          artist: 'Artist, Guest',
          title: 'Song',
        );
        expect(result.failure, ArtworkSearchFailure.rateLimited);
        expect(calls, 1);
      },
    );

    test('distinguishes a connection failure from a real no-match', () async {
      final offline = ArtworkClient(
        client: MockClient((_) async => throw Exception('offline')),
      );
      expect(
        (await offline.search(artist: 'Artist', title: 'Song')).failure,
        ArtworkSearchFailure.connection,
      );
      final empty = ArtworkClient(
        client: MockClient((_) async => http.Response('{"results":[]}', 200)),
      );
      final outcome = await empty.search(artist: 'Artist', title: 'Song');
      expect(outcome.results, isEmpty);
      expect(outcome.failure, isNull);
    });

    test(
      'decodes UTF-8 and tolerates invalid optional fields in one hit',
      () async {
        final client = ArtworkClient(
          client: MockClient(
            (_) async => http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'results': [
                    {
                      'artistName': 123,
                      'trackName': 'أغنية',
                      'artworkUrl100': 'https://example.com/100x100bb.jpg',
                    },
                    {
                      'artistName': 'Beyoncé',
                      'artworkUrl100':
                          'https://example.com/other/100x100bb.jpg',
                    },
                  ],
                }),
              ),
              200,
            ),
          ),
        );
        final outcome = await client.search(artist: 'Beyoncé', title: 'أغنية');
        expect(outcome.results, hasLength(2));
        expect(outcome.results.first.trackName, 'أغنية');
        expect(outcome.results.first.artistName, isNull);
        expect(outcome.results.last.artistName, 'Beyoncé');
      },
    );

    test(
      'reports an invalid response and does not make fallback requests',
      () async {
        var calls = 0;
        final client = ArtworkClient(
          client: MockClient((_) async {
            calls++;
            return http.Response('{"error":"unavailable"}', 200);
          }),
        );
        expect(
          (await client.search(artist: 'Artist', title: 'Song')).failure,
          ArtworkSearchFailure.invalidResponse,
        );
        expect(calls, 1);
      },
    );

    test('empty metadata does not send a request', () async {
      final client = ArtworkClient(
        client: MockClient((_) async => throw StateError('Unexpected request')),
      );
      expect((await client.search(artist: ' ', title: '')).results, isEmpty);
    });
  });
  group('ArtworkClient', () {
    test('finds artwork and upscales the url', () async {
      final client = ArtworkClient(
        client: MockClient((request) async {
          expect(request.url.queryParameters['term'], 'Motive Ya Salem');
          expect(request.url.queryParameters['entity'], 'song');
          return http.Response('''
            {"resultCount":1,"results":[{
              "trackName":"Ya Salem",
              "artistName":"Motive",
              "collectionName":"Ahl Calam",
              "artworkUrl100":"https://is1-ssl.mzstatic.com/image/thumb/x/100x100bb.jpg"
            }]}''', 200);
        }),
      );

      final result = await client.lookup(artist: 'Motive', title: 'Ya Salem');
      expect(result, isNotNull);
      expect(result!.artworkUrl, contains('600x600'));
      expect(result.artistName, 'Motive');
      expect(result.albumName, 'Ahl Calam');
    });

    test('returns every hit when asked for all of them', () async {
      final client = ArtworkClient(
        client: MockClient((_) async {
          return http.Response('''
            {"resultCount":2,"results":[
              {"trackName":"Ya Salem","artistName":"Motive","collectionName":"Ahl Calam","artworkUrl100":"https://x/100x100bb.jpg"},
              {"trackName":"Ya Salem","artistName":"Motive","collectionName":"Ahl Calam 2","artworkUrl100":"https://y/100x100bb.jpg"}
            ]}''', 200);
        }),
      );

      final results = await client.lookupAll(
        artist: 'Motive',
        title: 'Ya Salem',
      );
      expect(results, hasLength(2));
      expect(results.first.artworkUrl, contains('600x600'));
      expect(results.last.albumName, 'Ahl Calam 2');
    });

    test('returns an empty list when the service rate limits', () async {
      final client = ArtworkClient(
        client: MockClient((_) async => http.Response('slow down', 429)),
      );
      expect(
        await client.lookupAll(artist: 'Motive', title: 'Ya Salem'),
        isEmpty,
      );
    });

    test('returns null when there is no match', () async {
      final client = ArtworkClient(
        client: MockClient(
          (_) async => http.Response('{"resultCount":0,"results":[]}', 200),
        ),
      );
      expect(await client.lookup(artist: 'Nobody', title: 'Nothing'), isNull);
    });

    test('returns null when the service rate limits', () async {
      final client = ArtworkClient(
        client: MockClient((_) async => http.Response('slow down', 429)),
      );
      expect(await client.lookup(artist: 'Motive', title: 'Ya Salem'), isNull);
    });

    test('returns null when the network fails', () async {
      final client = ArtworkClient(
        client: MockClient((_) async => throw Exception('offline')),
      );
      expect(await client.lookup(artist: 'Motive', title: 'Ya Salem'), isNull);
    });

    test('upscale rewrites the size in the url', () {
      expect(
        ArtworkClient.upscale('https://x/100x100bb.jpg'),
        'https://x/600x600bb.jpg',
      );
    });
  });
}
