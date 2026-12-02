class SongModel {
  final String id;
  final String title;
  final String artist;
  final String thumbnailUrl;
  final int durationSeconds;
  final String? localPath;

  SongModel({
    required this.id,
    required this.title,
    required this.artist,
    required this.thumbnailUrl,
    required this.durationSeconds,
    this.localPath,
  });

  bool get isOffline => localPath != null && localPath!.isNotEmpty;

  SongModel copyWith({String? localPath}) {
    return SongModel(
      id: id,
      title: title,
      artist: artist,
      thumbnailUrl: thumbnailUrl,
      durationSeconds: durationSeconds,
      localPath: localPath ?? this.localPath,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'thumbnailUrl': thumbnailUrl,
        'durationSeconds': durationSeconds,
        'localPath': localPath,
      };

  factory SongModel.fromJson(Map<String, dynamic> json) => SongModel(
        id: json['id'],
        title: json['title'],
        artist: json['artist'],
        thumbnailUrl: json['thumbnailUrl'] ?? '',
        durationSeconds: json['durationSeconds'] ?? 0,
        localPath: json['localPath'],
      );
}