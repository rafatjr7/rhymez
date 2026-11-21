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
          if (_saving) const LinearProgressIndicator(),
        ],
      ),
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
