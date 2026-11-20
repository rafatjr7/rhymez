import 'package:alaa_core/alaa_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  group('youtubeVideoId', () {
    test('reads a watch link', () {
      expect(
        youtubeVideoId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
    });

    test('reads a short link', () {
      expect(youtubeVideoId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    });

    test('reads a shorts link', () {
      expect(
        youtubeVideoId('https://youtube.com/shorts/dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
    });

    test('reads an embed link', () {
      expect(
        youtubeVideoId('https://www.youtube.com/embed/dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
    });

    test('rejects something that is not a youtube link', () {
      expect(youtubeVideoId('https://example.com/watch?v=dQw4w9WgXcQ'), isNull);
      expect(youtubeVideoId('not a url'), isNull);
      expect(youtubeVideoId(''), isNull);
    });

    test('rejects an id of the wrong length', () {
      expect(
        youtubeVideoId('https://www.youtube.com/watch?v=short'),
        isNull,
      );
    });
  });

  group('YouTubeMetadataClient', () {
    test('reads title, channel and thumbnail', () async {
      final client = YouTubeMetadataClient(
        client: MockClient((request) async {
          expect(request.url.queryParameters['format'], 'json');
          return http.Response('''
            {"title":"Motive - Ya Salem (Official Video)",
             "author_name":"Motive",
             "thumbnail_url":"https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg"}''', 200);
        }),
      );

      final metadata = await client.lookup(
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      );
      expect(metadata, isNotNull);
      expect(metadata!.title, 'Motive - Ya Salem (Official Video)');
      expect(metadata.author, 'Motive');
      expect(metadata.thumbnailUrl, contains('maxresdefault'));
      expect(metadata.videoId, 'dQw4w9WgXcQ');
    });

    test('returns null for a link that is not youtube', () async {
      final client = YouTubeMetadataClient(
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      expect(await client.lookup('https://example.com'), isNull);
    });

    test('returns null when the lookup fails', () async {
      final client = YouTubeMetadataClient(
        client: MockClient((_) async => throw Exception('offline')),
      );
      expect(
        await client.lookup('https://youtu.be/dQw4w9WgXcQ'),
        isNull,
      );
    });
  });

  group('a youtube title becomes a track name', () {
    test('splits artist and title and drops the video noise', () {
      final guess = parseFilename('Motive - Ya Salem (Official Video) [HD].mp3');
      expect(guess.artist, 'Motive');
      expect(guess.title, 'Ya Salem');
    });

    test('drops the channel suffix', () {
      final guess = parseFilename('MotiveVEVO - Ya Salem.mp3');
      expect(guess.artist, 'Motive');
    });
  });
}
