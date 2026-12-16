import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.soulpein.openmusic.channel.audio',
    androidNotificationChannelName: 'Music playback',
    androidNotificationOngoing: true,
  );
  runApp(const OpenMusicPlayerApp());
}

class OpenMusicPlayerApp extends StatelessWidget {
  const OpenMusicPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Open Music',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.dark,
      ),
      home: const MusicLibraryScreen(),
    );
  }
}

class MusicLibraryScreen extends StatefulWidget {
  const MusicLibraryScreen({super.key});

  @override
  State<MusicLibraryScreen> createState() => _MusicLibraryScreenState();
}

class _MusicLibraryScreenState extends State<MusicLibraryScreen> {
  final OnAudioQuery _audioQuery = OnAudioQuery();
  final AudioPlayer _player = AudioPlayer();
  final TextEditingController _searchController = TextEditingController();

  List<SongModel> _songs = [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _requestPermissionAndLoad();
  }

  Future<void> _requestPermissionAndLoad() async {
    final permission = Platform.isAndroid
        ? await Permission.audio.request()
        : await Permission.storage.request();

    if (!permission.isGranted) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    final songs = await _audioQuery.querySongs(
      sortType: SongSortType.TITLE,
      orderType: OrderType.ASC_OR_SMALLER,
      uriType: UriType.EXTERNAL,
      ignoreCase: true,
    );

    if (mounted) {
      setState(() {
        _songs = songs.where((song) => song.isMusic == true).toList();
        _loading = false;
      });
    }
  }

  List<SongModel> get _filteredSongs {
    if (_query.isEmpty) return _songs;
    final needle = _query.toLowerCase();
    return _songs.where((song) {
      return song.title.toLowerCase().contains(needle) ||
          (song.artist?.toLowerCase().contains(needle) ?? false);
    }).toList();
  }

  Future<void> _playSong(SongModel song, int index) async {
    final songs = _filteredSongs;
    final playlist = ConcatenatingAudioSource(
      children: songs.map((item) {
        return AudioSource.uri(
          Uri.file(item.data),
          tag: MediaItem(
            id: item.id.toString(),
            title: item.title,
            artist: item.artist ?? 'Unknown artist',
            album: item.album,
            artUri: Uri.parse(
              'content://media/external/audio/media/${item.id}/albumart',
            ),
          ),
        );
      }).toList(),
    );

    await _player.setAudioSource(playlist, initialIndex: index);
    await _player.play();
  }

  Future<void> _togglePlayPause() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredSongs;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Open Music'),
        actions: [
          IconButton(
            tooltip: 'Shuffle',
            onPressed: () {
              _player.setShuffleModeEnabled(!_player.shuffleModeEnabled);
              setState(() {});
            },
            icon: Icon(
              Icons.shuffle,
              color: _player.shuffleModeEnabled
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              controller: _searchController,
              hintText: 'Search music',
              leading: const Icon(Icons.search),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: Text(
                          _query.isEmpty
                              ? 'No music found.\nGrant storage access and place audio files on this device.'
                              : 'No matching tracks',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final song = filtered[index];
                          return ListTile(
                            leading: QueryArtworkWidget(
                              id: song.id,
                              type: ArtworkType.AUDIO,
                              artworkWidth: 48,
                              artworkHeight: 48,
                              artworkBorder: BorderRadius.circular(8),
                              nullArtworkWidget: const CircleAvatar(
                                child: Icon(Icons.music_note),
                              ),
                            ),
                            title: Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              song.artist ?? 'Unknown artist',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _playSong(song, index),
                          );
                        },
                      ),
          ),
          StreamBuilder<SequenceState?>(
            stream: _player.sequenceStateStream,
            builder: (context, snapshot) {
              final item = snapshot.data?.currentSource?.tag as MediaItem?;
              if (item == null) return const SizedBox.shrink();
              return _NowPlaying(
                player: _player,
                item: item,
                onPlayPause: _togglePlayPause,
                onPrevious: _player.hasPrevious
                    ? () => _player.seekToPrevious()
                    : null,
                onNext: _player.hasNext ? () => _player.seekToNext() : null,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({
    required this.player,
    required this.item,
    required this.onPlayPause,
    this.onPrevious,
    this.onNext,
  });

  final AudioPlayer player;
  final MediaItem item;
  final VoidCallback onPlayPause;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PlayerState>(
      stream: player.playerStateStream,
      builder: (context, snapshot) {
        final playing = snapshot.data?.playing ?? false;
        return StreamBuilder<Duration?>(
          stream: player.positionStream,
          builder: (context, positionSnapshot) {
            final position = positionSnapshot.data ?? Duration.zero;
            final duration = player.duration ?? Duration.zero;
            return Card(
              margin: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.music_note),
                    title: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      item.artist ?? 'Unknown artist',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Slider(
                    value: duration.inMilliseconds == 0
                        ? 0
                        : (position.inMilliseconds /
                                duration.inMilliseconds)
                            .clamp(0.0, 1.0)
                            .toDouble(),
                    onChanged: duration.inMilliseconds == 0
                        ? null
                        : (value) {
                            player.seek(
                              Duration(
                                milliseconds:
                                    (duration.inMilliseconds * value).round(),
                              ),
                            );
                          },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: onPrevious,
                        icon: const Icon(Icons.skip_previous),
                      ),
                      IconButton(
                        iconSize: 48,
                        onPressed: onPlayPause,
                        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                      ),
                      IconButton(
                        onPressed: onNext,
                        icon: const Icon(Icons.skip_next),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
