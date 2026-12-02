import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'models/song_model.dart';
import 'screens/equalizer_sheet.dart';
import 'services/audio_handler.dart';
import 'services/music_service.dart';

late StreamAudioHandler _audioHandler;
final MusicService _musicService = MusicService();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _audioHandler = await AudioService.init(
    builder: () => StreamAudioHandler(_musicService),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.streamtune.audio',
      androidNotificationChannelName: 'StreamTune Playback',
      androidNotificationOngoing: true,
    ),
  );
  runApp(const StreamTuneApp());
}

class StreamTuneApp extends StatelessWidget {
  const StreamTuneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'StreamTune',
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1015),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.tealAccent,
          brightness: Brightness.dark,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  int _tabIndex = 0;
  bool _isSearching = false;
  List<SongModel> _onlineResults = [];
  List<SongModel> _offlineSongs = [];
  final Map<String, double> _downloadProgress = {};

  @override
  void initState() {
    super.initState();
    _loadOfflineSongs();
  }

  Future<void> _loadOfflineSongs() async {
    final songs = await _musicService.getOfflineSongs();
    setState(() => _offlineSongs = songs);
  }

  Future<void> _doSearch() async {
    final query = _searchCtrl.text.trim();
    if (query.isEmpty) return;
    setState(() => _isSearching = true);
    try {
      final results = await _musicService.searchSongs(query);
      setState(() => _onlineResults = results);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mencari lagu: $e')),
        );
      }
    } finally {
      setState(() => _isSearching = false);
    }
  }

  Future<void> _download(SongModel song) async {
    if (_downloadProgress.containsKey(song.id)) return;
    setState(() => _downloadProgress[song.id] = 0.01);

    try {
      await _musicService.downloadSong(
        song,
        onProgress: (p) => setState(() => _downloadProgress[song.id] = p),
      );
      await _loadOfflineSongs();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tersimpan offline: ${song.title}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal download: $e')),
        );
      }
    } finally {
      setState(() => _downloadProgress.remove(song.id));
    }
  }

  void _openEqualizer() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EqualizerSheet(audioHandler: _audioHandler),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeList = _tabIndex == 0 ? _onlineResults : _offlineSongs;

    return Scaffold(
      appBar: AppBar(
        title: const Text('StreamTune', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Equalizer',
            icon: const Icon(Icons.graphic_eq_rounded, color: Colors.tealAccent),
            onPressed: _openEqualizer,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_tabIndex == 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _doSearch(),
                decoration: InputDecoration(
                  hintText: 'Cari lagu atau paste link Spotify...',
                  filled: true,
                  fillColor: const Color(0xFF181D26),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: _doSearch,
                  ),
                ),
              ),
            ),
          if (_isSearching) const LinearProgressIndicator(color: Colors.tealAccent),
          Expanded(
            child: activeList.isEmpty
                ? Center(
                    child: Text(
                      _tabIndex == 0
                          ? 'Cari lagu YouTube atau paste link Spotify di atas'
                          : 'Belum ada lagu offline yang di-download',
                      style: const TextStyle(color: Colors.white54),
                    ),
                  )
                : ListView.builder(
                    itemCount: activeList.length,
                    itemBuilder: (context, idx) {
                      final song = activeList[idx];
                      final progress = _downloadProgress[song.id];
                      final isDownloaded = _offlineSongs.any((s) => s.id == song.id);

                      return ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: song.thumbnailUrl.isNotEmpty
                              ? Image.network(
                                  song.thumbnailUrl,
                                  width: 50,
                                  height: 50,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.music_note, size: 40),
                                )
                              : const Icon(Icons.music_note, size: 40),
                        ),
                        title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => _audioHandler.playSong(song),
                        trailing: _tabIndex == 0
                            ? progress != null
                                ? SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      value: progress,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : IconButton(
                                    icon: Icon(
                                      isDownloaded
                                          ? Icons.download_done_rounded
                                          : Icons.download_rounded,
                                      color: isDownloaded ? Colors.tealAccent : null,
                                    ),
                                    onPressed: () => _download(song),
                                  )
                            : IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                onPressed: () async {
                                  await _musicService.deleteOfflineSong(song);
                                  await _loadOfflineSongs();
                                },
                              ),
                      );
                    },
                  ),
          ),
          StreamBuilder<MediaItem?>(
            stream: _audioHandler.mediaItem,
            builder: (context, mediaSnap) {
              final media = mediaSnap.data;
              if (media == null) return const SizedBox.shrink();

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: const Color(0xFF181D26),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                media.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                media.artist ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: Colors.white60),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.tune_rounded, color: Colors.tealAccent),
                          onPressed: _openEqualizer,
                        ),
                        StreamBuilder<PlaybackState>(
                          stream: _audioHandler.playbackState,
                          builder: (context, stateSnap) {
                            final playing = stateSnap.data?.playing ?? false;
                            return IconButton(
                              iconSize: 34,
                              icon: Icon(
                                playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                                color: Colors.tealAccent,
                              ),
                              onPressed: () =>
                                  playing ? _audioHandler.pause() : _audioHandler.play(),
                            );
                          },
                        ),
                      ],
                    ),
                    StreamBuilder<Duration>(
                      stream: _audioHandler.player.positionStream,
                      builder: (context, posSnap) {
                        final pos = posSnap.data ?? Duration.zero;
                        final total = _audioHandler.player.duration ?? Duration.zero;
                        return SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                            trackHeight: 2,
                          ),
                          child: Slider(
                            activeColor: Colors.tealAccent,
                            min: 0,
                            max: total.inMilliseconds > 0
                                ? total.inMilliseconds.toDouble()
                                : 1.0,
                            value: pos.inMilliseconds
                                .clamp(0, total.inMilliseconds > 0 ? total.inMilliseconds : 1)
                                .toDouble(),
                            onChanged: (val) =>
                                _audioHandler.seek(Duration(milliseconds: val.toInt())),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) {
          setState(() => _tabIndex = idx);
          if (idx == 1) _loadOfflineSongs();
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.explore), label: 'Jelajah'),
          NavigationDestination(icon: Icon(Icons.offline_pin), label: 'Offline'),
        ],
      ),
    );
  }
}