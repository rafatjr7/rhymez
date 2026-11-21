/// Writing tags back into an audio file.
///
/// An edit that only lives in the app's database is lost the moment the file
/// is read again, and it does not travel with the song anywhere else. So the
/// edit is written into the file itself, and the index follows.
library;

import 'dart:typed_data';

import 'package:audiotags/audiotags.dart';

/// Writes the tags of one audio file.
class TagWriter {
  /// Writes the new tags into [path].
  ///
  /// The fields that are not being changed are kept as they are. [artwork] is
  /// the cover to store: null keeps the cover the file has, an empty list
  /// takes it away.
  Future<bool> write({
    required String path,
    String? title,
    String? artist,
    String? album,
    int? year,
    List<int>? artwork,
  }) async {
    try {
      final existing = await AudioTags.read(path);

      final pictures = artwork == null
          ? existing?.pictures ?? const <Picture>[]
          : artwork.isEmpty
          ? const <Picture>[]
          : [
              Picture(
                pictureType: PictureType.coverFront,
                mimeType: _mimeTypeOf(artwork),
                bytes: Uint8List.fromList(artwork),
              ),
            ];

      final tag = Tag(
        title: title,
        trackArtist: artist,
        album: album,
        albumArtist: existing?.albumArtist,
        year: year ?? existing?.year,
        genre: existing?.genre,
        trackNumber: existing?.trackNumber,
        trackTotal: existing?.trackTotal,
        discNumber: existing?.discNumber,
        discTotal: existing?.discTotal,
        pictures: pictures,
      );

      await AudioTags.write(path, tag);
      return true;
    } catch (_) {
      return false;
    }
  }

  static MimeType _mimeTypeOf(List<int> bytes) {
    final isPng =
        bytes.length > 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    return isPng ? MimeType.png : MimeType.jpeg;
  }
}
