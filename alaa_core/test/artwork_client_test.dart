import 'package:alaa_core/alaa_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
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
      expect(
        await client.lookup(artist: 'Nobody', title: 'Nothing'),
        isNull,
      );
    });

    test('returns null when the service rate limits', () async {
      final client = ArtworkClient(
        client: MockClient((_) async => http.Response('slow down', 429)),
      );
      expect(
        await client.lookup(artist: 'Motive', title: 'Ya Salem'),
        isNull,
      );
    });

    test('returns null when the network fails', () async {
      final client = ArtworkClient(
        client: MockClient((_) async => throw Exception('offline')),
      );
      expect(
        await client.lookup(artist: 'Motive', title: 'Ya Salem'),
        isNull,
      );
    });

    test('upscale rewrites the size in the url', () {
      expect(
        ArtworkClient.upscale('https://x/100x100bb.jpg'),
        'https://x/600x600bb.jpg',
      );
    });
  });
}
