import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/song_model.dart';

class MusicService {
  final YoutubeExplode _yt = YoutubeExplode();
  static const String _offlineKey = 'offline_songs_v1';

  Future<List<SongModel>> searchSongs(String query) async {
    String effectiveQuery = query.trim();

    if (effectiveQuery.contains('open.spotify.com/track/')) {
      final resolved = await _resolveSpotifyTrack(effectiveQuery);
      if (resolved != null) {
        effectiveQuery = resolved;
      }
    }

    final searchResults = await _yt.search.search(effectiveQuery);
    return searchResults.take(20).map((video) {
      return SongModel(
        id: video.id.value,
        title: video.title,
        artist: video.author,
        thumbnailUrl: video.thumbnails.highResUrl,
        durationSeconds: video.duration?.inSeconds ?? 0,
      );
    }).toList();
  }

  Future<String?> _resolveSpotifyTrack(String url) async {
    try {
      final cleanUrl = url.split('?').first;
      final res = await http.get(Uri.parse(cleanUrl), headers: {
        'User-Agent': 'Mozilla/5.0 (compatible; Googlebot/2.1)',
      });
      if (res.statusCode == 200) {
        final titleMatch = RegExp(r'<meta property="og:title" content="([^"]+)"')
            .firstMatch(res.body);
        final descMatch =
            RegExp(r'<meta property="og:description" content="([^"]+)"')
                .firstMatch(res.body);
        final track = titleMatch?.group(1) ?? '';
        final artist = descMatch?.group(1)?.split('·').first.trim() ?? '';
        if (track.isNotEmpty) return '$track $artist audio';
      }
    } catch (_) {}
    return null;
  }

  Future<String> getStreamUrl(String videoId) async {
    final manifest = await _yt.videos.streams.getManifest(videoId);
    final audioStream = manifest.audioOnly.withHighestBitrate();
    return audioStream.url.toString();
  }

  Future<SongModel> downloadSong(
    SongModel song, {
    void Function(double progress)? onProgress,
  }) async {
    final manifest = await _yt.videos.streams.getManifest(song.id);
    final streamInfo = manifest.audioOnly.withHighestBitrate();
    final stream = _yt.videos.streams.get(streamInfo);

    final dir = await getApplicationDocumentsDirectory();
    final musicDir = Directory('${dir.path}/offline_music');
    if (!await musicDir.exists()) {
      await musicDir.create(recursive: true);
    }

    final ext = streamInfo.container.name;
    final filePath = '${musicDir.path}/${song.id}.$ext';
    final file = File(filePath);
    final output = file.openWrite();

    final totalBytes = streamInfo.size.totalBytes;
    int receivedBytes = 0;

    await for (final chunk in stream) {
      receivedBytes += chunk.length;
      output.add(chunk);
      if (totalBytes > 0 && onProgress != null) {
        onProgress(receivedBytes / totalBytes);
      }
    }

    await output.flush();
    await output.close();

    final offlineSong = song.copyWith(localPath: filePath);
    await _saveOfflineMetadata(offlineSong);
    return offlineSong;
  }

  Future<void> _saveOfflineMetadata(SongModel song) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await getOfflineSongs();
    list.removeWhere((item) => item.id == song.id);
    list.insert(0, song);
    await prefs.setString(
      _offlineKey,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  }

  Future<List<SongModel>> getOfflineSongs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_offlineKey);
    if (raw == null) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    final songs = decoded.map((e) => SongModel.fromJson(e)).toList();
    return songs
        .where((s) => s.localPath != null && File(s.localPath!).existsSync())
        .toList();
  }

  Future<void> deleteOfflineSong(SongModel song) async {
    if (song.localPath != null) {
      final file = File(song.localPath!);
      if (await file.exists()) await file.delete();
    }
    final prefs = await SharedPreferences.getInstance();
    final list = await getOfflineSongs();
    list.removeWhere((item) => item.id == song.id);
    await prefs.setString(
      _offlineKey,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  }
}