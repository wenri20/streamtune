import 'dart:convert';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song_model.dart';
import 'music_service.dart';

class StreamAudioHandler extends BaseAudioHandler with SeekHandler {
  final MusicService musicService;
  final AndroidEqualizer equalizer = AndroidEqualizer();
  final AndroidLoudnessEnhancer loudnessEnhancer = AndroidLoudnessEnhancer();

  late final AudioPlayer player = AudioPlayer(
    audioPipeline: AudioPipeline(
      androidAudioEffects: [equalizer, loudnessEnhancer],
    ),
  );

  SongModel? currentSong;
  double currentLoudnessDb = 0.0;
  String activePreset = 'Flat';

  StreamAudioHandler(this.musicService) {
    _init();
  }

  Future<void> _init() async {
    player.playbackEventStream.map(_transformEvent).pipe(playbackState);
    await _restoreEqualizerState();
  }

  Future<void> playSong(SongModel song) async {
    currentSong = song;

    final item = MediaItem(
      id: song.id,
      title: song.title,
      artist: song.artist,
      duration: Duration(seconds: song.durationSeconds),
      artUri: song.thumbnailUrl.isNotEmpty ? Uri.parse(song.thumbnailUrl) : null,
    );
    mediaItem.add(item);

    if (song.localPath != null && File(song.localPath!).existsSync()) {
      await player.setAudioSource(
        AudioSource.file(song.localPath!, tag: item),
      );
    } else {
      final streamUrl = await musicService.getStreamUrl(song.id);
      await player.setAudioSource(
        AudioSource.uri(Uri.parse(streamUrl), tag: item),
      );
    }

    await player.play();
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }

  Future<void> setEqEnabled(bool enabled) async {
    await equalizer.setEnabled(enabled);
    await _saveEqualizerState();
  }

  Future<void> setBandGain(int index, double gain) async {
    final params = await equalizer.parameters;
    if (index >= 0 && index < params.bands.length) {
      await params.bands[index].setGain(gain);
      activePreset = 'Custom';
      await _saveEqualizerState();
    }
  }

  Future<void> setLoudnessGain(double db) async {
    currentLoudnessDb = db;
    await loudnessEnhancer.setEnabled(db > 0.0);
    await loudnessEnhancer.setTargetGain(db / 10.0);
    await _saveEqualizerState();
  }

  Future<void> applyPreset(String presetName) async {
    final params = await equalizer.parameters;
    final bands = params.bands;
    if (bands.isEmpty) return;

    const Map<String, List<double>> presets = {
      'Flat': [0.0, 0.0, 0.0, 0.0, 0.0],
      'Bass Boost': [7.5, 5.0, 0.0, 1.0, 2.0],
      'Pop': [-1.5, 3.0, 5.0, 3.5, -1.0],
      'Rock': [5.5, 3.0, -1.5, 3.5, 6.0],
      'Jazz': [4.0, 2.0, -2.0, 2.5, 4.5],
      'Vocal': [-2.0, -1.0, 5.5, 4.5, 1.5],
      'Treble Boost': [0.0, 0.0, 1.5, 5.5, 8.0],
    };

    final gains = presets[presetName] ?? presets['Flat']!;
    await equalizer.setEnabled(true);

    for (int i = 0; i < bands.length; i++) {
      final target = i < gains.length ? gains[i] : 0.0;
      final clamped = target.clamp(params.minDecibels, params.maxDecibels);
      await bands[i].setGain(clamped);
    }

    activePreset = presetName;
    await _saveEqualizerState();
  }

  Future<void> _saveEqualizerState() async {
    final prefs = await SharedPreferences.getInstance();
    final params = await equalizer.parameters;
    final gains = params.bands.map((b) => b.gain).toList();
    await prefs.setString(
      'eq_state_v1',
      jsonEncode({
        'enabled': equalizer.enabled,
        'preset': activePreset,
        'loudness': currentLoudnessDb,
        'gains': gains,
      }),
    );
  }

  Future<void> _restoreEqualizerState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('eq_state_v1');
      if (raw == null) return;
      final data = jsonDecode(raw);
      await equalizer.setEnabled(data['enabled'] ?? false);
      activePreset = data['preset'] ?? 'Flat';
      final gains = (data['gains'] as List<dynamic>).cast<double>();
      final params = await equalizer.parameters;
      for (int i = 0; i < params.bands.length && i < gains.length; i++) {
        await params.bands[i].setGain(gains[i]);
      }
      await setLoudnessGain((data['loudness'] ?? 0.0).toDouble());
    } catch (_) {}
  }

  PlaybackState _transformEvent(PlaybackEvent event) {
    return PlaybackState(
      controls: [
        if (player.playing) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[player.processingState]!,
      playing: player.playing,
      updatePosition: player.position,
      bufferedPosition: player.bufferedPosition,
      speed: player.speed,
    );
  }
}