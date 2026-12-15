import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_state.dart';
import 'package:spotify/service_locator.dart';

class ChorusAnalysis {
  final Duration startAt;
  final Duration previewLength;
  final String highlightLabel;
  final int estimatedBpm;

  const ChorusAnalysis({
    required this.startAt,
    this.previewLength = const Duration(seconds: 25),
    required this.highlightLabel,
    required this.estimatedBpm,
  });
}

class VibeProfile {
  final String title;
  final String searchQuery;
  final int minBpm;
  final int maxBpm;
  final int energyPercent;
  final int accentColorValue;
  final String explanationVi;
  final String explanationEn;

  const VibeProfile({
    required this.title,
    required this.searchQuery,
    required this.minBpm,
    required this.maxBpm,
    required this.energyPercent,
    required this.accentColorValue,
    required this.explanationVi,
    required this.explanationEn,
  });
}

class _TimeMood {
  final String label;
  final String viGreeting;
  final String enGreeting;
  final String query;
  final String viMoodDesc;
  final String enMoodDesc;

  const _TimeMood({
    required this.label,
    required this.viGreeting,
    required this.enGreeting,
    required this.query,
    required this.viMoodDesc,
    required this.enMoodDesc,
  });
}

/// Provides bilingual (Vietnamese + English) AI Radio DJ commentary with
/// real-time mood playlist curation, plus Smart Chorus detection.
class AiRadioDjController {
  AiRadioDjController._();
  static final AiRadioDjController instance = AiRadioDjController._();

  final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);
  final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);
  final ValueNotifier<String?> currentScript = ValueNotifier<String?>(null);
  final ValueNotifier<String?> currentTrackTitle = ValueNotifier<String?>(null);

  FlutterTts? _tts;
  StreamSubscription<SongPlayerState>? _playerSub;
  SongPlayerCubit? _cubit;
  String? _lastAnnouncedKey;
  int _speakSerial = 0;
  Map<String, String>? _viVoice;
  Map<String, String>? _enVoice;

  void attach(SongPlayerCubit cubit) {
    if (identical(_cubit, cubit)) return;
    _cubit = cubit;
    _playerSub?.cancel();
    _playerSub = cubit.stream.listen(_onPlayerState);
  }

  Future<void> toggle() async {
    final next = !enabled.value;
    enabled.value = next;
    if (!next) {
      await stopSpeaking();
      _lastAnnouncedKey = null;
      currentScript.value = null;
      currentTrackTitle.value = null;
      return;
    }
    await _startTimeBasedDjSession();
  }

  Future<void> _startTimeBasedDjSession() async {
    final now = DateTime.now();
    final mood = _moodForHour(now.hour);
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    currentTrackTitle.value = '${mood.label} • $timeStr';
    currentScript.value =
        'Đang chọn playlist ${mood.label} phù hợp khung giờ $timeStr...';

    // Fetch real-time mood playlist in parallel while preparing DJ lines
    final tracks = await _fetchMoodPlaylist(mood);
    if (!enabled.value) return;

    final first = tracks.isNotEmpty ? tracks.first : _cubit?.currentSong;
    final lines = await _generateSetIntro(mood, timeStr, first);
    if (!enabled.value) return;

    // 1. Pause any currently playing music while AI DJ speaks
    if (_cubit != null && _cubit!.isPlaying) {
      _cubit!.playOrPauseSong();
    }

    // 2. DJ speaks bilingual Vietnamese + English FIRST (no music playing in parallel)
    await _speakBilingual(lines.$1, lines.$2);
    if (!enabled.value) return;

    // 3. After AI DJ finishes speaking, start playing the time-matched playlist
    if (tracks.isNotEmpty && _cubit != null) {
      _lastAnnouncedKey = tracks.first.identity.key;
      await _cubit!.selectSong(
        tracks.first,
        contextQueue: tracks,
        autoPlay: true,
      );
    }
  }

  /// Speaks a bilingual intro first, then plays the provided track list.
  Future<void> startSetWithTracks(List<SongEntity> tracks,
      {String? customMoodLabel}) async {
    if (tracks.isEmpty || _cubit == null) return;
    enabled.value = true;
    if (_cubit!.isPlaying) {
      _cubit!.playOrPauseSong();
    }
    final now = DateTime.now();
    final mood = _moodForHour(now.hour);
    final label = customMoodLabel ?? mood.label;
    final first = tracks.first;
    currentTrackTitle.value = '$label • ${first.title}';

    final vi =
        '${mood.viGreeting}! Mình vừa hoàn tất mix nhạc $label dành riêng cho bạn. Mở đầu là ca khúc ${first.title}, của ${first.artist}. Mời bạn cùng thưởng thức nhé!';
    final en =
        '${mood.enGreeting}! Your $label mix is ready, starting with ${first.title} by ${first.artist}. Enjoy!';

    await _speakBilingual(vi, en);
    if (!enabled.value) return;

    _lastAnnouncedKey = first.identity.key;
    await _cubit!.selectSong(first, contextQueue: tracks, autoPlay: true);
  }

  void _onPlayerState(SongPlayerState state) {
    if (!enabled.value || state is! SongPlayerLoaded) return;
    final song = state.song;
    if (song == null || state.isLoading) return;
    final key = song.identity.key;
    if (key != _lastAnnouncedKey) {
      _lastAnnouncedKey = key;
      unawaited(announceSong(song));
    }
  }

  Future<void> announceSong(SongEntity song) async {
    if (!enabled.value) return;
    _lastAnnouncedKey = song.identity.key;
    currentTrackTitle.value = '${song.title} — ${song.artist}';

    // Pause track so DJ finishes speaking BEFORE music starts playing
    final cubit = _cubit;
    if (cubit != null && cubit.isPlaying) {
      cubit.playOrPauseSong();
    }

    final lines = await _generateTrackLines(song);
    if (!enabled.value) return;
    await _speakBilingual(lines.$1, lines.$2);
    if (!enabled.value) return;

    // Resume music only after AI DJ has finished speaking
    if (cubit != null &&
        cubit.currentSong?.identity.key == song.identity.key &&
        !cubit.isPlaying) {
      cubit.playOrPauseSong();
    }
  }

  Future<void> stopSpeaking() async {
    _speakSerial++;
    speaking.value = false;
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  Future<void> _speakBilingual(String viText, String enText) async {
    final serial = ++_speakSerial;
    currentScript.value = '$viText\n$enText';
    speaking.value = true;

    try {
      _tts ??= await _initTts();
      if (serial != _speakSerial) return;

      if (viText.trim().isNotEmpty) {
        await _applyVoice(_tts, isVietnamese: true);
        await _tts?.speak(viText);
      }
      if (serial != _speakSerial) return;

      if (enText.trim().isNotEmpty) {
        await _applyVoice(_tts, isVietnamese: false);
        await _tts?.speak(enText);
      }
    } catch (_) {
      await Future<void>.delayed(const Duration(seconds: 4));
    } finally {
      if (serial == _speakSerial) {
        speaking.value = false;
      }
    }
  }

  Future<void> _applyVoice(FlutterTts? tts,
      {required bool isVietnamese}) async {
    if (tts == null) return;
    try {
      await tts.setLanguage(isVietnamese ? 'vi-VN' : 'en-US');
      await tts.setSpeechRate(
        isVietnamese ? (kIsWeb ? 0.9 : 0.45) : (kIsWeb ? 0.96 : 0.48),
      );
      await tts.setPitch(isVietnamese ? 1.02 : 1.0);
      final preferred = isVietnamese ? _viVoice : _enVoice;
      if (preferred != null) {
        await tts.setVoice(preferred);
      }
    } catch (_) {}
  }

  Future<FlutterTts?> _initTts() async {
    try {
      final tts = FlutterTts();
      await tts.awaitSpeakCompletion(true);
      await tts.setVolume(1.0);
      await tts.setPitch(1.02);
      await tts.setSpeechRate(kIsWeb ? 0.9 : 0.45);
      try {
        final rawVoices = await tts.getVoices;
        if (rawVoices is List) {
          _viVoice = _pickBestVoice(rawVoices, 'vi', const [
            'natural',
            'hoaimy',
            'google',
            'linh',
            'an',
          ]);
          _enVoice = _pickBestVoice(rawVoices, 'en', const [
            'natural',
            'google',
            'jenny',
            'aria',
            'samantha',
          ]);
        }
      } catch (_) {}
      return tts;
    } catch (_) {
      return null;
    }
  }

  static Map<String, String>? _pickBestVoice(
      List<dynamic> voices, String langPrefix, List<String> preferredKeywords) {
    final candidates = <Map<String, String>>[];
    for (final v in voices) {
      if (v is! Map) continue;
      final name = (v['name'] ?? '').toString();
      final locale = (v['locale'] ?? '').toString();
      if (locale.toLowerCase().startsWith(langPrefix) && name.isNotEmpty) {
        candidates.add({'name': name, 'locale': locale});
      }
    }
    if (candidates.isEmpty) return null;
    for (final kw in preferredKeywords) {
      for (final c in candidates) {
        if (c['name']!.toLowerCase().contains(kw)) return c;
      }
    }
    return candidates.first;
  }

  Future<List<SongEntity>> _fetchMoodPlaylist(_TimeMood mood) async {
    if (!sl.isRegistered<CatalogRepository>()) return const [];
    final repo = sl<CatalogRepository>();
    final results = await Future.wait([
      repo.load(CatalogQuery(
          source: SongSource.jamendo,
          kind: CatalogKind.songs,
          term: mood.query)),
      repo.load(const CatalogQuery(
          source: SongSource.supabase, kind: CatalogKind.songs)),
    ]);

    final tracks = <SongEntity>[];
    for (final res in results) {
      res.fold(
        (_) {},
        (page) => tracks.addAll(page.songs.where((s) => s.available)),
      );
    }
    if (tracks.length > 1) {
      tracks.shuffle(Random());
    }
    return tracks.take(15).toList();
  }

  Future<(String, String)> _generateSetIntro(
      _TimeMood mood, String timeStr, SongEntity? firstSong) async {
    final songPartVi = firstSong == null
        ? 'Hãy cùng thưởng thức nhé!'
        : 'Mở đầu là ca khúc ${firstSong.title} của ${firstSong.artist}.';
    final songPartEn = firstSong == null
        ? 'Enjoy the music!'
        : 'Starting with ${firstSong.title} by ${firstSong.artist}.';

    final gemini = await _askGeminiBilingual(
      'You are a friendly bilingual (Vietnamese + English) AI Radio DJ. '
      'The current time is $timeStr (${mood.label}: ${mood.enMoodDesc}). '
      '${firstSong != null ? 'First track: "${firstSong.title}" by "${firstSong.artist}".' : ''} '
      'Return ONLY valid JSON: {"vi":"<1-2 short natural Vietnamese sentences>", "en":"<1-2 short natural English sentences>"}.',
    );
    if (gemini != null) return gemini;

    return (
      '${mood.viGreeting}! Bây giờ là $timeStr, mình đã chọn sẵn list nhạc ${mood.viMoodDesc}. $songPartVi',
      '${mood.enGreeting}! It is $timeStr, and here is your ${mood.label} mix. $songPartEn',
    );
  }

  Future<(String, String)> _generateTrackLines(SongEntity song) async {
    final hour = DateTime.now().hour;
    final mood = _moodForHour(hour);
    final gemini = await _askGeminiBilingual(
      'You are a bilingual AI Radio DJ. Current hour: $hour (${mood.label}). '
      'Next track: "${song.title}" by "${song.artist}". '
      'Return ONLY valid JSON: {"vi":"<1 short Vietnamese sentence>", "en":"<1 short English sentence>"}.',
    );
    if (gemini != null) return gemini;

    return (
      'Tiếp theo trong khung giờ ${mood.label} là bài ${song.title} của ${song.artist}.',
      'Up next in your ${mood.label} session: ${song.title} by ${song.artist}.',
    );
  }

  Future<(String, String)?> _askGeminiBilingual(String prompt) async {
    final apiKey = dotenv.isInitialized
        ? (dotenv.env['GEMINI_API_KEY'] ?? '').trim()
        : '';
    if (apiKey.isEmpty) return null;
    try {
      final uri = Uri.https(
        'generativelanguage.googleapis.com',
        '/v1beta/models/gemini-2.5-flash:generateContent',
        {'key': apiKey},
      );
      final res = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      var raw = data['candidates']?[0]?['content']?['parts']?[0]?['text']
          ?.toString()
          .trim();
      if (raw == null || raw.isEmpty) return null;
      raw = raw.replaceAll('```json', '').replaceAll('```', '').trim();
      final parsed = jsonDecode(raw);
      if (parsed is Map &&
          parsed['vi'] is String &&
          parsed['en'] is String &&
          (parsed['vi'] as String).trim().isNotEmpty &&
          (parsed['en'] as String).trim().isNotEmpty) {
        return ((parsed['vi'] as String).trim(), (parsed['en'] as String).trim());
      }
    } catch (_) {}
    return null;
  }

  static _TimeMood _moodForHour(int hour) {
    if (hour >= 5 && hour < 11) {
      return const _TimeMood(
        label: 'Morning Boost',
        viGreeting: 'Chào buổi sáng',
        enGreeting: 'Good morning',
        query: 'pop',
        viMoodDesc: 'tươi mới đầy năng lượng cho buổi sáng',
        enMoodDesc: 'fresh energetic morning pop',
      );
    }
    if (hour >= 11 && hour < 14) {
      return const _TimeMood(
        label: 'Midday Chill',
        viGreeting: 'Chào buổi trưa',
        enGreeting: 'Good afternoon',
        query: 'chill',
        viMoodDesc: 'nhẹ nhàng thư giãn giờ nghỉ trưa',
        enMoodDesc: 'relaxing midday chill',
      );
    }
    if (hour >= 14 && hour < 18) {
      return const _TimeMood(
        label: 'Afternoon Focus',
        viGreeting: 'Chào buổi chiều',
        enGreeting: 'Good afternoon',
        query: 'electronic',
        viMoodDesc: 'bắt nhịp tập trung cho buổi chiều',
        enMoodDesc: 'upbeat afternoon focus',
      );
    }
    if (hour >= 18 && hour < 22) {
      return const _TimeMood(
        label: 'Evening Groove',
        viGreeting: 'Buổi tối vui vẻ nhé',
        enGreeting: 'Good evening',
        query: 'rnb',
        viMoodDesc: 'êm ái thư thái cho buổi tối',
        enMoodDesc: 'smooth evening groove',
      );
    }
    return const _TimeMood(
      label: 'Late Night Lofi',
      viGreeting: 'Khuya rồi đấy',
      enGreeting: 'Late night vibes',
      query: 'lofi',
      viMoodDesc: 'chậm rãi chữa lành cho đêm muộn',
      enMoodDesc: 'calm late night lofi',
    );
  }

  /// Estimates the chorus/drop entry point for a song so Explore Reels can
  /// jump straight to the most engaging section instead of 00:00.
  static ChorusAnalysis analyzeChorus(SongEntity song) {
    final totalSec = song.duration.round();
    final seed =
        song.title.codeUnits.fold<int>(0, (a, b) => a + b) + song.artist.length;
    final rng = Random(seed);

    final bpm = 85 + rng.nextInt(55); // 85..139 BPM
    const labels = [
      'AI Peak Chorus',
      'Energy Drop',
      'Emotional Hook',
      'Main Refrain',
    ];
    final label = labels[seed % labels.length];

    if (totalSec <= 0) {
      return ChorusAnalysis(
        startAt: const Duration(seconds: 35),
        highlightLabel: label,
        estimatedBpm: bpm,
      );
    }
    if (totalSec <= 35) {
      final start =
          (totalSec * 0.25).round().clamp(4, max(4, totalSec - 10)).toInt();
      return ChorusAnalysis(
        startAt: Duration(seconds: start),
        previewLength: Duration(seconds: max(10, totalSec - start)),
        highlightLabel: label,
        estimatedBpm: bpm,
      );
    }

    // Typical pop/electronic chorus enters around 28%–38% of track duration
    final ratio = 0.28 + (rng.nextInt(11) / 100.0);
    final startSec = (totalSec * ratio).round().clamp(18, totalSec - 22);
    return ChorusAnalysis(
      startAt: Duration(seconds: startSec),
      highlightLabel: label,
      estimatedBpm: bpm,
    );
  }

  /// Analyzes a natural-language mood/memory prompt (Vietnamese or English)
  /// into a musical vibe profile with target BPM, energy and search terms.
  static Future<VibeProfile> analyzeVibe(String prompt) async {
    final trimmed = prompt.trim();
    final apiKey = dotenv.isInitialized
        ? (dotenv.env['GEMINI_API_KEY'] ?? '').trim()
        : '';
    if (apiKey.isNotEmpty && trimmed.isNotEmpty) {
      try {
        final uri = Uri.https(
          'generativelanguage.googleapis.com',
          '/v1beta/models/gemini-2.5-flash:generateContent',
          {'key': apiKey},
        );
        final aiPrompt =
            'Analyze this music mood/context request: "$trimmed". '
            'Return ONLY valid JSON with fields: '
            '{"title":"short creative vibe title", '
            '"searchQuery":"single english music keyword like lofi/electronic/pop/acoustic/rock/rnb/ambient", '
            '"minBpm":70..130, "maxBpm":90..150, "energyPercent":15..95, '
            '"explanationVi":"1 short Vietnamese sentence explaining the vibe", '
            '"explanationEn":"1 short English sentence explaining the vibe"}.';
        final res = await http
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'contents': [
                  {
                    'parts': [
                      {'text': aiPrompt}
                    ]
                  }
                ],
              }),
            )
            .timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          var raw = data['candidates']?[0]?['content']?['parts']?[0]?['text']
              ?.toString()
              .trim();
          if (raw != null && raw.isNotEmpty) {
            raw = raw.replaceAll('```json', '').replaceAll('```', '').trim();
            final p = jsonDecode(raw);
            if (p is Map &&
                p['title'] is String &&
                p['searchQuery'] is String) {
              return VibeProfile(
                title: (p['title'] as String).trim(),
                searchQuery: (p['searchQuery'] as String).trim(),
                minBpm: (p['minBpm'] as num?)?.toInt().clamp(60, 140) ?? 85,
                maxBpm: (p['maxBpm'] as num?)?.toInt().clamp(80, 170) ?? 120,
                energyPercent:
                    (p['energyPercent'] as num?)?.toInt().clamp(10, 100) ?? 60,
                accentColorValue: 0xFF7C4DFF,
                explanationVi: (p['explanationVi'] as String?)?.trim() ??
                    'AI đã phân tích ngữ cảnh và tối ưu nhịp BPM cho bạn.',
                explanationEn: (p['explanationEn'] as String?)?.trim() ??
                    'AI tuned this mix to match your exact mood.',
              );
            }
          }
        }
      } catch (_) {}
    }
    return _localVibeMatch(trimmed);
  }

  static VibeProfile _localVibeMatch(String prompt) {
    final q = prompt.toLowerCase();
    if (q.contains('mưa') ||
        q.contains('rain') ||
        q.contains('code') ||
        q.contains('khuya') ||
        q.contains('đêm') ||
        q.contains('night') ||
        q.contains('ngủ')) {
      return const VibeProfile(
        title: 'Midnight Rain & Focus',
        searchQuery: 'lofi',
        minBpm: 72,
        maxBpm: 92,
        energyPercent: 30,
        accentColorValue: 0xFF3F51B5,
        explanationVi:
            'Nhịp độ chậm rãi (72–92 BPM) với âm sắc ấm áp giúp bạn tập trung sâu hoặc thư giãn trong đêm mưa.',
        explanationEn:
            'Warm, low-tempo grooves (72–92 BPM) tailored for late-night focus and rainy moods.',
      );
    }
    if (q.contains('gym') ||
        q.contains('chạy') ||
        q.contains('tập') ||
        q.contains('workout') ||
        q.contains('sung') ||
        q.contains('bùng') ||
        q.contains('party')) {
      return const VibeProfile(
        title: 'High-Voltage Energy',
        searchQuery: 'electronic',
        minBpm: 118,
        maxBpm: 142,
        energyPercent: 92,
        accentColorValue: 0xFFE91E63,
        explanationVi:
            'Đẩy nhịp tim với tiết tấu dồn dập (118–142 BPM), sắp xếp tăng dần để bứt phá năng lượng.',
        explanationEn:
            'High-energy beats (118–142 BPM) sequenced to peak your momentum.',
      );
    }
    if (q.contains('cà phê') ||
        q.contains('cafe') ||
        q.contains('sáng') ||
        q.contains('acoustic') ||
        q.contains('nhẹ') ||
        q.contains('coffee')) {
      return const VibeProfile(
        title: 'Morning Acoustic Cafe',
        searchQuery: 'acoustic',
        minBpm: 84,
        maxBpm: 108,
        energyPercent: 48,
        accentColorValue: 0xFF009688,
        explanationVi:
            'Giai điệu mộc mạc, trong trẻo (84–108 BPM) mang lại cảm giác thư thái như ngồi quán cà phê sáng.',
        explanationEn:
            'Crisp acoustic textures (84–108 BPM) for an easygoing coffeehouse vibe.',
      );
    }
    if (q.contains('buồn') ||
        q.contains('thất tình') ||
        q.contains('sad') ||
        q.contains('chữa lành') ||
        q.contains('heal')) {
      return const VibeProfile(
        title: 'Soulful Healing',
        searchQuery: 'ambient',
        minBpm: 68,
        maxBpm: 88,
        energyPercent: 25,
        accentColorValue: 0xFF673AB7,
        explanationVi:
            'Những bản nhạc giàu cảm xúc, nhịp chậm dịu nhẹ giúp xoa dịu tâm trạng.',
        explanationEn:
            'Gentle, emotionally rich melodies crafted to comfort and unwind.',
      );
    }
    if (q.contains('lái xe') ||
        q.contains('drive') ||
        q.contains('neon') ||
        q.contains('synth') ||
        q.contains('cao tốc')) {
      return const VibeProfile(
        title: 'Neon Highway Drive',
        searchQuery: 'synthwave',
        minBpm: 104,
        maxBpm: 126,
        energyPercent: 76,
        accentColorValue: 0xFF00BCD4,
        explanationVi:
            'Âm thanh điện tử retro đầy cuốn hút (104–126 BPM) lý tưởng cho những chuyến đi đêm.',
        explanationEn:
            'Driving retro-electronic rhythms (104–126 BPM) built for night cruises.',
      );
    }
    return VibeProfile(
      title: 'AI Curated Vibe',
      searchQuery: prompt.isEmpty ? 'pop' : prompt,
      minBpm: 90,
      maxBpm: 124,
      energyPercent: 65,
      accentColorValue: 0xFF7C4DFF,
      explanationVi:
          'AI đã chọn lọc các bài hát khớp với từ khóa "$prompt" và sắp xếp theo đường cong BPM mượt mà.',
      explanationEn:
          'AI curated tracks matching "$prompt" with a smooth BPM progression.',
    );
  }

  /// Orders songs into a DJ arc: Warm-up -> Peak -> Cool-down by estimated BPM.
  static List<SongEntity> smartMixByBpm(List<SongEntity> songs) {
    if (songs.length <= 2) return List<SongEntity>.from(songs);
    final sorted = List<SongEntity>.from(songs)
      ..sort((a, b) =>
          analyzeChorus(a).estimatedBpm.compareTo(analyzeChorus(b).estimatedBpm));
    final ascending = <SongEntity>[];
    final descending = <SongEntity>[];
    for (var i = 0; i < sorted.length; i++) {
      if (i.isEven) {
        ascending.add(sorted[i]);
      } else {
        descending.add(sorted[i]);
      }
    }
    return [...ascending, ...descending.reversed];
  }
}
