import 'package:alaa_core/alaa_core.dart';
import 'package:test/test.dart';

void main() {
  group('parseLrc — timestamps', () {
    test('parses the common [mm:ss.xx] form', () {
      final doc = parseLrc('[00:12.34]Hello there');
      expect(doc.isSynced, isTrue);
      expect(doc.lines, hasLength(1));
      expect(doc.lines.first.time, const Duration(seconds: 12, milliseconds: 340));
      expect(doc.lines.first.text, 'Hello there');
    });

    test('treats a 3-digit fraction as milliseconds', () {
      final doc = parseLrc('[00:12.345]Hi');
      expect(doc.lines.first.time.inMilliseconds, 12345);
    });

    test('accepts a colon-separated fraction', () {
      final doc = parseLrc('[01:05:50]Hi');
      expect(doc.lines.first.time, const Duration(minutes: 1, seconds: 5, milliseconds: 500));
    });

    test('accepts a bare [mm:ss] with no fraction', () {
      final doc = parseLrc('[00:30]Hi');
      expect(doc.lines.first.time, const Duration(seconds: 30));
    });

    test('expands one line carrying several timestamps', () {
      final doc = parseLrc('[00:10.00][01:30.50]Same chorus twice');
      expect(doc.lines, hasLength(2));
      expect(doc.lines.first.time, const Duration(seconds: 10));
      expect(doc.lines.last.time, const Duration(minutes: 1, seconds: 30, milliseconds: 500));
      expect(doc.lines.every((l) => l.text == 'Same chorus twice'), isTrue);
    });

    test('sorts out-of-order timestamps', () {
      final doc = parseLrc('[02:00.00]late\n[00:10.00]early\n[01:00.00]middle');
      expect(doc.lines.map((l) => l.text), ['early', 'middle', 'late']);
    });
  });

  group('parseLrc — metadata and offset', () {
    test('reads id3-style metadata tags', () {
      final doc = parseLrc('[ar:Pink Floyd]\n[ti:The Thin Ice]\n[al:The Wall]\n[00:01.00]x');
      expect(doc.metadata['ar'], 'Pink Floyd');
      expect(doc.metadata['ti'], 'The Thin Ice');
      expect(doc.metadata['al'], 'The Wall');
    });

    test('applies [offset:] to every timestamp, wherever it appears', () {
      final doc = parseLrc('[offset:+500]\n[00:10.00]a\n[00:20.00]b');
      expect(doc.lines.first.time, const Duration(seconds: 10, milliseconds: 500));
      expect(doc.lines.last.time, const Duration(seconds: 20, milliseconds: 500));
    });

    test('handles a negative offset', () {
      final doc = parseLrc('[offset:-1000]\n[00:10.00]a');
      expect(doc.lines.first.time, const Duration(seconds: 9));
    });

    test('a metadata tag is never mistaken for a lyric line', () {
      final doc = parseLrc('[by:someone]\n[00:05.00]real line');
      expect(doc.lines, hasLength(1));
      expect(doc.lines.first.text, 'real line');
    });
  });

  group('parseLrc — resilience', () {
    test('keeps an instrumental gap as an empty line', () {
      final doc = parseLrc('[00:10.00]singing\n[00:15.00]\n[00:20.00]resuming');
      expect(doc.lines, hasLength(3));
      expect(doc.lines[1].isGap, isTrue);
      expect(doc.lines[1].time, const Duration(seconds: 15));
    });

    test('survives CRLF endings and a BOM', () {
      final doc = parseLrc('\uFEFF[00:01.00]first\r\n[00:02.00]second');
      expect(doc.lines, hasLength(2));
      expect(doc.lines.first.text, 'first');
    });

    test('ignores prose instead of throwing', () {
      final doc = parseLrc('''
This is not an LRC file at all.
just some plain lyrics someone saved as .lrc

[00:04.00]but this part is timed
''');
      expect(doc.lines, hasLength(1));
      expect(doc.lines.first.text, 'but this part is timed');
    });

    test('returns an unsynced document rather than throwing on junk', () {
      final doc = parseLrc('[nonsense]\n[[[\n999');
      expect(doc.isSynced, isFalse);
      expect(doc.lines, isEmpty);
    });

    test('handles an empty file', () {
      expect(parseLrc('').lines, isEmpty);
    });

    test('skips out-of-range seconds rather than throwing', () {
      // [00:75.00] is malformed; it should not take the file down with it.
      final doc = parseLrc('[00:75.00]bad\n[00:05.00]good');
      expect(doc.lines, hasLength(1));
      expect(doc.lines.first.text, 'good');
    });
  });

  group('lineAt', () {
    final doc = parseLrc('[00:00.00]one\n[00:10.00]two\n[00:20.00]three');

    test('returns null before the first line', () {
      expect(doc.lineAt(const Duration(seconds: -1)), isNull);
    });

    test('returns the first line exactly at its time', () {
      expect(doc.lineAt(Duration.zero)!.text, 'one');
    });

    test('holds the previous line between timestamps', () {
      expect(doc.lineAt(const Duration(seconds: 9, milliseconds: 999))!.text, 'one');
    });

    test('advances on the timestamp', () {
      expect(doc.lineAt(const Duration(seconds: 10))!.text, 'two');
      expect(doc.lineAt(const Duration(seconds: 20))!.text, 'three');
    });

    test('holds the last line past the end', () {
      expect(doc.lineAt(const Duration(hours: 2))!.text, 'three');
    });
  });

  group('formatLrcTime', () {
    test('pads to two digits', () {
      expect(formatLrcTime(const Duration(seconds: 5)), '00:05.00');
    });

    test('rolls over minutes', () {
      expect(formatLrcTime(const Duration(minutes: 3, seconds: 7)), '03:07.00');
    });

    test('handles hours as minutes', () {
      expect(formatLrcTime(const Duration(hours: 1, minutes: 2)), '62:00.00');
    });
  });

  group('renderLrc — round trip', () {
    test('re-parses to the same lines', () {
      final original = parseLrc('[00:00.50]first\n[00:12.25]second');
      final reparsed = parseLrc(renderLrc(original));
      expect(reparsed.lines, original.lines);
    });

    test('preserves metadata', () {
      final original = parseLrc('[ar:Someone]\n[ti:A Song]\n[00:01.00]lyric');
      final reparsed = parseLrc(renderLrc(original));
      expect(reparsed.metadata['ar'], 'Someone');
      expect(reparsed.metadata['ti'], 'A Song');
    });

    test('preserves an instrumental gap', () {
      final original = parseLrc('[00:01.00]a\n[00:05.00]\n[00:09.00]b');
      final reparsed = parseLrc(renderLrc(original));
      expect(reparsed.lines, hasLength(3));
      expect(reparsed.lines[1].isGap, isTrue);
    });
  });
}