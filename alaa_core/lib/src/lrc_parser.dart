/// Parser for the LRC lyric format.
///
/// LRC is a de-facto standard, not a real one, so real-world files vary. This
/// parser is deliberately forgiving: it skips what it can't read rather than
/// throwing, because one malformed line must never cost you a whole song's
/// lyrics.
///
/// Handles:
///   `[mm:ss.xx] text`          hundredths (the common form)
///   `[mm:ss.xxx] text`         milliseconds
///   `[mm:ss:xx] text`          colon separator variant
///   `[00:12.00][01:30.50] t`   several timestamps sharing one line
///   `[ar:Artist]`              metadata tags
///   `[offset:+250]`            global shift, milliseconds
///   `\r\n` endings and a UTF-8 BOM
library;

/// One timed lyric line.
class LyricLine implements Comparable<LyricLine> {
  const LyricLine(this.time, this.text);

  /// When this line becomes active.
  final Duration time;

  /// The line text. Empty means an instrumental gap — kept deliberately, since
  /// it carries timing information that blanking it would destroy.
  final String text;

  bool get isGap => text.isEmpty;

  @override
  int compareTo(LyricLine other) => time.compareTo(other.time);

  @override
  bool operator ==(Object other) =>
      other is LyricLine && other.time == time && other.text == text;

  @override
  int get hashCode => Object.hash(time, text);

  @override
  String toString() => '[${formatLrcTime(time)}]$text';
}

/// A parsed `.lrc` file.
class LrcDocument {
  const LrcDocument({
    required this.lines,
    this.metadata = const {},
    this.offset = Duration.zero,
  });

  /// Timed lines, sorted by [LyricLine.time].
  final List<LyricLine> lines;

  /// Non-timestamp tags, lowercased keys: `ar`, `ti`, `al`, `by`, `length`…
  final Map<String, String> metadata;

  /// The `[offset:]` value actually applied to [lines].
  final Duration offset;

  /// True when the file has real timings. A `.lrc` that turned out to be a flat
  /// `.txt` is valid but unsynced, and the UI should present it differently.
  bool get isSynced => lines.isNotEmpty;

  /// The active line at [position], or null before the first line.
  LyricLine? lineAt(Duration position) {
    if (lines.isEmpty) return null;
    if (position < lines.first.time) return null;
    // Binary search: the last line whose time is <= position.
    var low = 0;
    var high = lines.length - 1;
    var found = 0;
    while (low <= high) {
      final mid = low + ((high - low) >> 1);
      if (lines[mid].time <= position) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return lines[found];
  }

  /// Formats a [Duration] as `[mm:ss.xx]`.
  static String format(Duration d) => formatLrcTime(d);
}

/// Formats [d] as `mm:ss.xx`, the form LRC files expect on write-back.
String formatLrcTime(Duration d) {
  final totalSeconds = d.inSeconds;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  final hundredths = (d.inMilliseconds % 1000) ~/ 10;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}.'
      '${hundredths.toString().padLeft(2, '0')}';
}

/// `[mm:ss.xx]`, `[mm:ss.xxx]` or `[mm:ss:xx]`.
final RegExp _timestamp = RegExp(r'\[(\d{1,4}):([0-5]?\d)(?:[.:](\d{1,3}))?\]');

/// `[ar:Value]` — alphabetic key, so it can't collide with a timestamp.
final RegExp _metaTag = RegExp(r'^\[([a-zA-Z]+)\s*:\s*([^\]]*)\]\s*$');

/// The `[offset:]` *value* on its own — the surrounding brackets are part of
/// the enclosing tag, so this is matched against the captured value, not the
/// whole line.
final RegExp _offsetValue = RegExp(r'^\s*([+-]?\d+)\s*$');

/// Parses [raw] LRC text.
///
/// Never throws. Returns a document with empty [LrcDocument.lines] if nothing
/// usable was found.
LrcDocument parseLrc(String raw) {
  // Strip a UTF-8 BOM, which several taggers leave behind and which would
  // otherwise poison the first line.
  final text = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;

  final offsetMs = _findOffset(text);
  final lines = <LyricLine>[];
  final metadata = <String, String>{};

  for (final rawLine in text.split(RegExp(r'\r\n|\r|\n'))) {
    // Collect every leading timestamp group. One line can carry several when a
    // song repeats a chorus: [00:12.00][01:30.50]Same words.
    final times = <Duration>[];
    var rest = rawLine;
    while (true) {
      final match = _timestamp.firstMatch(rest);
      if (match == null) break;
      times.add(_toDuration(match));
      rest = rest.substring(match.end);
    }

    if (times.isNotEmpty) {
      final lyric = rest.trim();
      for (final t in times) {
        lines.add(LyricLine(t + Duration(milliseconds: offsetMs), lyric));
      }
      continue;
    }

    final meta = _metaTag.firstMatch(rawLine);
    if (meta != null) {
      final key = meta.group(1)!.toLowerCase();
      // offset is already applied to every timestamp; don't keep it as metadata.
      if (key == 'offset') continue;
      metadata[key] = meta.group(2)!.trim();
    }
    // Anything else — prose, blank lines — is not LRC. Ignore it.
  }

  lines.sort();
  return LrcDocument(lines: lines, metadata: metadata,
      offset: Duration(milliseconds: offsetMs));
}

/// Scans the whole file for `[offset:N]` before parsing, because it can appear
/// anywhere and must apply to every timestamp.
int _findOffset(String text) {
  for (final line in text.split(RegExp(r'\r\n|\r|\n'))) {
    final meta = _metaTag.firstMatch(line);
    if (meta == null) continue;
    if (meta.group(1)!.toLowerCase() != 'offset') continue;
    final value = _offsetValue.firstMatch(meta.group(2)!);
    if (value != null) return int.parse(value.group(1)!);
  }
  return 0;
}

Duration _toDuration(RegExpMatch match) {
  final minutes = int.parse(match.group(1)!);
  final seconds = int.parse(match.group(2)!);
  final fraction = match.group(3);
  var millis = 0;
  if (fraction != null && fraction.isNotEmpty) {
    // `.xx` is hundredths by convention, `.xxx` milliseconds.
    millis = fraction.length <= 2
        ? int.parse(fraction.padRight(2, '0')) * 10
        : int.parse(fraction.padRight(3, '0'));
  }
  return Duration(minutes: minutes, seconds: seconds, milliseconds: millis);
}

/// Renders lines back to LRC text, including metadata tags and `[offset:]`.
///
/// Used to write a normalised `.lrc` back beside the audio so any other player
/// benefits from what we fetched.
String renderLrc(LrcDocument doc, {Map<String, String>? metadata}) {
  final buffer = StringBuffer();
  final tags = <String, String>{...metadata ?? const {}, ...doc.metadata};
  // Well-known keys first, in the order LRC files conventionally list them.
  const order = ['ar', 'ti', 'al', 'by', 'length'];
  for (final key in order) {
    final value = tags.remove(key);
    if (value != null && value.isNotEmpty) buffer.writeln('[$key:$value]');
  }
  for (final entry in tags.entries) {
    buffer.writeln('[${entry.key}:${entry.value}]');
  }
  if (doc.offset != Duration.zero) {
    buffer.writeln('[offset:${doc.offset.inMilliseconds}]');
  }
  for (final line in doc.lines) {
    buffer.writeln('[${formatLrcTime(line.time)}]${line.text}');
  }
  return buffer.toString();
}