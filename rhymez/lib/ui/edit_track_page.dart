/// Editing a track: its name, its artists, its album and its cover.
///
/// The edit is written into the file itself, so it stays with the song.
library;

import 'package:alaa_core/alaa_core.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../library/library_controller.dart';
import '../library/library_models.dart';
import 'artwork_image.dart';
import 'rhymez_theme.dart';

class EditTrackPage extends StatefulWidget {
  const EditTrackPage({super.key, required this.library, required this.track});

  final LibraryController library;
  final LibraryTrack track;

  @override
  State<EditTrackPage> createState() => _EditTrackPageState();
}

class _EditTrackPageState extends State<EditTrackPage> {
  late final TextEditingController _title = TextEditingController(
    text: widget.track.title ?? '',
  );
  late final TextEditingController _artist = TextEditingController(
    text: widget.track.artist ?? '',
  );
  late final TextEditingController _album = TextEditingController(
    text: widget.track.album ?? '',
  );
  late final TextEditingController _year = TextEditingController(
    text: widget.track.year?.toString() ?? '',
  );

  List<int>? _artwork;
  bool _removed = false;
  bool _saving = false;
  bool _searching = false;
  bool _trimming = false;
  List<ArtworkResult> _results = const [];
  String? _searchMessage;

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    _year.dispose();
    super.dispose();
  }

  String get _currentArtworkPath =>
      widget.library.resolve(widget.track.artworkPath) ?? '';

  Future<void> _search() async {
    if (_searching) return;
    setState(() {
      _searching = true;
      _results = const [];
      _searchMessage = null;
    });
    try {
      if (_artist.text.trim().isEmpty &&
          _title.text.trim().isEmpty &&
          _album.text.trim().isEmpty) {
        setState(
          () => _searchMessage = 'Enter a song name or artist to search.',
        );
        return;
      }
      final outcome = await widget.library.importService.artworkClient.search(
        artist: _artist.text.trim(),
        title: _title.text.trim(),
        album: _album.text.trim(),
        country:
            WidgetsBinding.instance.platformDispatcher.locale.countryCode ??
            'US',
      );
      if (!mounted) return;
      setState(() {
        _results = outcome.results;
        _searchMessage = switch (outcome.failure) {
          ArtworkSearchFailure.connection =>
            'Could not connect. Check your connection and try again.',
          ArtworkSearchFailure.rateLimited =>
            'Artwork search is busy. Wait a minute and try again.',
          ArtworkSearchFailure.service ||
          ArtworkSearchFailure.invalidResponse =>
            'Artwork search is unavailable. Please try again later.',
          null =>
            outcome.results.isEmpty
                ? 'No covers found. Edit the song name or artist below and try again.'
                : null,
        };
      });
    } catch (_) {
      if (mounted) {
        setState(() => _searchMessage = 'Could not search. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _choose(ArtworkResult result) async {
    final bytes = await widget.library.importService.artworkClient.download(
      result.artworkUrl,
    );
    if (!mounted) return;
    if (bytes == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('That cover did not load')));
      return;
    }
    setState(() {
      _artwork = bytes;
      _removed = false;
    });
  }

  Future<void> _chooseFromPhotos() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _artwork = bytes;
      _removed = false;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final artwork = _removed ? const <int>[] : _artwork;
    final saved = await widget.library.editTrack(
      track: widget.track,
      title: _title.text,
      artist: _artist.text,
      album: _album.text,
      year: int.tryParse(_year.text.trim()),
      artwork: artwork,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not save that edit')));
      return;
    }
    Navigator.of(context).pop(true);
  }

  /// Asks for the part of the song to keep, and cuts it.
  Future<void> _openTrim() async {
    final duration = widget.track.duration;
    if (duration == null || duration <= Duration.zero) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The length of this song is not known yet'),
        ),
      );
      return;
    }

    final cut = await showDialog<({Duration start, Duration end})>(
      context: context,
      builder: (dialogContext) => _TrimDialog(duration: duration),
    );
    if (cut == null || !mounted) return;

    setState(() => _trimming = true);
    final result = await widget.library.trimTrack(
      track: widget.track,
      start: cut.start,
      end: cut.end,
    );
    if (!mounted) return;
    setState(() => _trimming = false);
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not cut this song')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Saved the cut as a new song')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit details'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 40),
        children: [
          Center(
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                _artwork != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.memory(
                          Uint8List.fromList(_artwork!),
                          width: 168,
                          height: 168,
                          fit: BoxFit.cover,
                        ),
                      )
                    : ArtworkImage(
                        path: _currentArtworkPath,
                        size: 168,
                        radius: 18,
                      ),
                IconButton.filled(
                  tooltip: 'Choose a photo',
                  onPressed: _chooseFromPhotos,
                  icon: const Icon(Icons.photo_library_outlined),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              'Cover',
              style: TextStyle(color: RhymezTheme.muted, fontSize: 13),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _searching ? null : _search,
                icon: const Icon(Icons.travel_explore),
                label: const Text('Search online'),
              ),
              if (track.hasArtwork)
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _artwork = null;
                    _removed = true;
                  }),
                  icon: const Icon(Icons.hide_image_outlined),
                  label: const Text('Remove cover'),
                ),
            ],
          ),
          if (_searching) ...[
            const SizedBox(height: 16),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_searchMessage != null) ...[
            const SizedBox(height: 16),
            Text(_searchMessage!, textAlign: TextAlign.center),
          ],
          if (_results.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text(
              'Found online',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 108,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _results.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final result = _results[index];
                  return GestureDetector(
                    onTap: () => _choose(result),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        result.artworkUrl,
                        width: 108,
                        height: 108,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 108,
                          height: 108,
                          color: RhymezTheme.surface,
                          child: const Icon(Icons.music_note),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 28),
          _Field(label: 'Name', controller: _title),
          const SizedBox(height: 18),
          _Field(
            label: 'Artist',
            controller: _artist,
            hint: 'Separate several artists with commas',
          ),
          const SizedBox(height: 18),
          _Field(label: 'Album', controller: _album),
          const SizedBox(height: 18),
          _Field(
            label: 'Year',
            controller: _year,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 28),
          const Text(
            'Cut',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Keep only the part of the song you want. The cut is saved as a new song next to the original, which stays as it is.',
            style: TextStyle(color: RhymezTheme.muted, height: 1.5),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _trimming ? null : _openTrim,
            icon: const Icon(Icons.content_cut),
            label: const Text('Cut this song'),
          ),
          if (_trimming) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text(
              'Cutting…',
              style: TextStyle(color: RhymezTheme.muted, fontSize: 13),
            ),
          ],
          const SizedBox(height: 28),
          if (_saving) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}

class _TrimDialog extends StatefulWidget {
  const _TrimDialog({required this.duration});

  final Duration duration;

  @override
  State<_TrimDialog> createState() => _TrimDialogState();
}

class _TrimDialogState extends State<_TrimDialog> {
  late double _start = 0;
  late double _end = widget.duration.inMilliseconds / 1000;

  String _format(double seconds) {
    final total = seconds.round();
    final minutes = total ~/ 60;
    final rest = (total % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.duration.inMilliseconds / 1000;
    final latestStart = _end - 1 < total ? _end - 1 : total;
    final earliestEnd = _start + 1 > total ? total : _start + 1;
    return AlertDialog(
      title: const Text('Cut this song'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'From ${_format(_start)} to ${_format(_end)} (${_format(_end - _start)})',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 18),
          Text('Start', style: TextStyle(color: RhymezTheme.muted)),
          Slider(
            value: _start.clamp(0, latestStart),
            max: total,
            onChanged: (value) => setState(() => _start = value),
          ),
          Text('End', style: TextStyle(color: RhymezTheme.muted)),
          Slider(
            value: _end.clamp(earliestEnd, total),
            max: total,
            onChanged: (value) => setState(() => _end = value),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (
            start: Duration(milliseconds: (_start * 1000).round()),
            end: Duration(milliseconds: (_end * 1000).round()),
          )),
          child: const Text('Cut'),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: controller,
        keyboardType: keyboardType,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: hint),
      ),
    ],
  );
}
