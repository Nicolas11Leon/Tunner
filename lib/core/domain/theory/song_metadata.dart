class SongMetadata {
  final String title;
  final String composer;
  final String lyricist;
  final String copyright;
  final double initialTempo;

  const SongMetadata({
    this.title = 'Untitled',
    this.composer = 'Unknown',
    this.lyricist = '',
    this.copyright = '',
    this.initialTempo = 120.0,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'composer': composer,
        'lyricist': lyricist,
        'copyright': copyright,
        'initialTempo': initialTempo,
      };

  factory SongMetadata.fromJson(Map<String, dynamic> json) {
    return SongMetadata(
      title: json['title'] as String? ?? 'Untitled',
      composer: json['composer'] as String? ?? 'Unknown',
      lyricist: json['lyricist'] as String? ?? '',
      copyright: json['copyright'] as String? ?? '',
      initialTempo: (json['initialTempo'] as num?)?.toDouble() ?? 120.0,
    );
  }
}
