import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:spotify/core/ai/ai_music_service.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/domain/entities/song_entity.dart';
import 'package:spotify/domain/repositories/catalog_repository.dart';
import 'package:spotify/presentation/catalog/music_catalog_views.dart';
import 'package:spotify/presentation/song_player/bloc/song_player_cubit.dart';
import 'package:spotify/service_locator.dart';
import 'package:spotify/shared/widgets/music_ui.dart';

/// AI Mood Studio: Vibe & Memory Search + Smart BPM Energy Curve DJ Mix.
class AiStudioPage extends StatefulWidget {
  const AiStudioPage({super.key});

  @override
  State<AiStudioPage> createState() => _AiStudioPageState();
}

class _AiStudioPageState extends State<AiStudioPage> {
  final TextEditingController _promptCtrl = TextEditingController();
  VibeProfile? _vibe;
  List<SongEntity> _tracks = const [];
  bool _loading = false;
  String? _error;

  static const _presets = [
    'Mưa đêm ngồi code một mình',
    'Tập Gym bùng nổ năng lượng',
    'Cà phê sáng Acoustic nhẹ nhàng',
    'Lái xe đêm cao tốc Neon',
    'Chữa lành tâm trạng buồn',
  ];

  @override
  void initState() {
    super.initState();
    _promptCtrl.text = _presets.first;
    unawaited(_composeMix(_presets.first));
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _composeMix(String prompt) async {
    final text = prompt.trim();
    if (text.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    final vibe = await AiRadioDjController.analyzeVibe(text);
    if (!mounted) return;

    if (!sl.isRegistered<CatalogRepository>()) {
      setState(() {
        _loading = false;
        _vibe = vibe;
        _error = 'Catalog repository is unavailable.';
      });
      return;
    }

    final repo = sl<CatalogRepository>();
    final results = await Future.wait([
      repo.load(CatalogQuery(
          source: SongSource.jamendo,
          kind: CatalogKind.songs,
          term: vibe.searchQuery)),
      repo.load(const CatalogQuery(
          source: SongSource.supabase, kind: CatalogKind.songs)),
    ]);

    final raw = <SongEntity>[];
    String? err;
    for (final res in results) {
      res.fold(
        (l) => err ??= l,
        (page) => raw.addAll(page.songs.where((s) => s.available)),
      );
    }

    final mixed = AiRadioDjController.smartMixByBpm(raw.take(12).toList());
    if (!mounted) return;
    setState(() {
      _loading = false;
      _vibe = vibe;
      _tracks = mixed;
      _error = mixed.isEmpty ? (err ?? 'Không tìm thấy bài hát phù hợp.') : null;
    });
  }

  Future<void> _playWithAiDj() async {
    if (_tracks.isEmpty || !sl.isRegistered<SongPlayerCubit>()) return;
    await AiRadioDjController.instance.startSetWithTracks(
      _tracks,
      customMoodLabel: _vibe?.title,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final accent =
        _vibe != null ? Color(_vibe!.accentColorValue) : c.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome_rounded, size: 20),
            SizedBox(width: 8),
            Text('AI Mood Studio'),
          ],
        ),
      ),
      body: ListView(
        padding: Ui.page(context),
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOut,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.28),
                  c.surfaceContainerHighest.withValues(alpha: 0.6),
                ],
              ),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mô tả tâm trạng hoặc bối cảnh của bạn',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'AI sẽ phân tích ngữ cảnh, thiết kế đường cong BPM và tự động mix một set nhạc dành riêng cho bạn.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _promptCtrl,
                        textInputAction: TextInputAction.search,
                        onSubmitted: _composeMix,
                        decoration: InputDecoration(
                          hintText:
                              'Ví dụ: Mưa rơi ngoài cửa sổ, ngồi code lúc 2h sáng...',
                          prefixIcon: const Icon(Icons.psychology_rounded),
                          filled: true,
                          fillColor: c.surface.withValues(alpha: 0.85),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed:
                          _loading ? null : () => _composeMix(_promptCtrl.text),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: const Text('Tạo Mix AI'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in _presets)
                      ActionChip(
                        label: Text(p, style: const TextStyle(fontSize: 12)),
                        onPressed: _loading
                            ? null
                            : () {
                                _promptCtrl.text = p;
                                unawaited(_composeMix(p));
                              },
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (_vibe != null) _VibeSummaryCard(vibe: _vibe!, accent: accent),
            if (_tracks.isNotEmpty) ...[
              const SizedBox(height: 16),
              _BpmCurveCard(tracks: _tracks, accent: accent),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Smart DJ Mix (${_tracks.length} bài • Warm-up → Peak → Cool-down)',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _playWithAiDj,
                    icon: const Icon(Icons.radio_rounded, size: 18),
                    label: const Text('Phát Set + AI DJ'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final song in _tracks)
                MusicSongRow(
                  song: song,
                  queue: _tracks,
                  additionalActions: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${AiRadioDjController.analyzeChorus(song).estimatedBpm} BPM',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
            ] else if (_error != null)
              MusicEmptyState(
                title: 'Chưa tạo được Mix',
                message: _error!,
                icon: Icons.music_off_rounded,
                action: 'Thử lại',
                onAction: () => _composeMix(_promptCtrl.text),
              ),
          ],
        ],
      ),
    );
  }
}

class _VibeSummaryCard extends StatelessWidget {
  final VibeProfile vibe;
  final Color accent;

  const _VibeSummaryCard({required this.vibe, required this.accent});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  vibe.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              Chip(
                avatar: const Icon(Icons.speed_rounded, size: 16),
                label: Text('${vibe.minBpm}–${vibe.maxBpm} BPM'),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                avatar: const Icon(Icons.bolt_rounded, size: 16),
                label: Text('Energy ${vibe.energyPercent}%'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            vibe.explanationVi,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            vibe.explanationEn,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
          ),
        ],
      ),
    );
  }
}

class _BpmCurveCard extends StatelessWidget {
  final List<SongEntity> tracks;
  final Color accent;

  const _BpmCurveCard({required this.tracks, required this.accent});

  @override
  Widget build(BuildContext context) {
    final bpms = tracks
        .map((s) => AiRadioDjController.analyzeChorus(s).estimatedBpm)
        .toList();
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Text(
                'AI BPM Energy Curve',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const Spacer(),
              Text(
                '${bpms.first} → ${bpms.reduce(math.max)} → ${bpms.last} BPM',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 84,
            width: double.infinity,
            child: CustomPaint(
              painter: _BpmCurvePainter(bpms: bpms, color: accent),
            ),
          ),
        ],
      ),
    );
  }
}

class _BpmCurvePainter extends CustomPainter {
  final List<int> bpms;
  final Color color;

  _BpmCurvePainter({required this.bpms, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (bpms.isEmpty) return;
    final minV = bpms.reduce(math.min).toDouble() - 8;
    final maxV = bpms.reduce(math.max).toDouble() + 8;
    final span = math.max(1.0, maxV - minV);

    final points = <Offset>[];
    for (var i = 0; i < bpms.length; i++) {
      final x = bpms.length == 1
          ? size.width / 2
          : (i / (bpms.length - 1)) * (size.width - 16) + 8;
      final norm = (bpms[i] - minV) / span;
      final y = size.height - 12 - norm * (size.height - 24);
      points.add(Offset(x, y));
    }

    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final prev = points[i - 1];
      final curr = points[i];
      final midX = (prev.dx + curr.dx) / 2;
      line.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
    }

    final fill = Path.from(line)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.32),
            color.withValues(alpha: 0.02),
          ],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    final dotPaint = Paint()..color = color;
    for (final p in points) {
      canvas.drawCircle(p, 4, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BpmCurvePainter oldDelegate) =>
      oldDelegate.bpms != bpms || oldDelegate.color != color;
}
