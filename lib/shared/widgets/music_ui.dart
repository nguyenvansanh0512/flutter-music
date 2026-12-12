import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:spotify/core/theme/app_colors.dart';

abstract final class Ui {
  static const gap = 16.0, radius = 12.0;
  static EdgeInsets page(BuildContext context) =>
      EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 32);
  static Duration motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 160);
}

class MusicWordmark extends StatelessWidget {
  final bool compact;
  const MusicWordmark({super.key, this.compact = false});
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: .14),
                borderRadius: BorderRadius.circular(11)),
            child: Icon(Icons.graphic_eq_rounded,
                color: Theme.of(context).colorScheme.primary, size: 23)),
        if (!compact) ...[
          const SizedBox(width: 10),
          Text('Spotify',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.9))
        ],
      ]);
}

class MusicIconButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;
  const MusicIconButton(
      {super.key,
      required this.label,
      required this.icon,
      this.onPressed,
      this.selected = false});
  @override
  Widget build(BuildContext context) {
    final button = Semantics(
        label: label,
        button: true,
        child: IconButton(
            onPressed: onPressed,
            color: selected ? Theme.of(context).colorScheme.primary : null,
            icon: Icon(icon, semanticLabel: label)));
    return Overlay.maybeOf(context) == null
        ? button
        : Tooltip(message: label, child: button);
  }
}

class MusicButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool secondary, busy;
  const MusicButton(
      {super.key,
      required this.label,
      this.icon,
      this.onPressed,
      this.secondary = false,
      this.busy = false});
  @override
  Widget build(BuildContext context) {
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      if (busy)
        const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2))
      else if (icon != null)
        Icon(icon, size: 18),
      if (icon != null || busy) const SizedBox(width: 8),
      Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis))
    ]);
    return secondary
        ? OutlinedButton(onPressed: busy ? null : onPressed, child: child)
        : FilledButton(onPressed: busy ? null : onPressed, child: child);
  }
}

class HoverSurface extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final EdgeInsets padding;
  const HoverSurface(
      {super.key,
      required this.child,
      this.onTap,
      this.selected = false,
      this.padding = const EdgeInsets.all(12)});
  @override
  State<HoverSurface> createState() => _HoverSurfaceState();
}

class _HoverSurfaceState extends State<HoverSurface> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return MouseRegion(
        cursor:
            widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => hover = true),
        onExit: (_) => setState(() => hover = false),
        child: AnimatedContainer(
            duration: Ui.motion(context),
            decoration: BoxDecoration(
                color: widget.selected
                    ? c.primary.withValues(alpha: .1)
                    : hover
                        ? c.surfaceContainerHighest
                        : c.surface,
                borderRadius: BorderRadius.circular(12)),
            child: Material(
                color: Colors.transparent,
                child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: widget.onTap,
                    focusColor: c.primary.withValues(alpha: .14),
                    child: Padding(
                        padding: widget.padding, child: widget.child)))));
  }
}

class MusicArtwork extends StatelessWidget {
  final String? url;
  final String seed;
  final double? size;
  final bool circle;
  final IconData icon;
  const MusicArtwork(
      {super.key,
      this.url,
      this.seed = 'music',
      this.size,
      this.circle = false,
      this.icon = Icons.album_outlined});
  @override
  Widget build(BuildContext context) {
    final fallback = DecoratedBox(
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
              AppColors.elevated,
              Color.lerp(
                  AppColors.primary,
                  AppColors.darkBackground,
                  .35 +
                      (seed.codeUnits.fold<int>(0, (s, n) => s + n) % 4) *
                          .12)!,
              AppColors.surface
            ])),
        child: CustomPaint(
            painter: RecordPainter(),
            child: Center(
                child: Icon(icon,
                    color: AppColors.text.withValues(alpha: .65),
                    size: size == null ? 36 : math.min(size! * .4, 72)))));
    final content = AspectRatio(
        aspectRatio: 1,
        child: url == null || url!.isEmpty
            ? fallback
            : Image.network(url!,
                fit: BoxFit.cover,
                frameBuilder: (_, child, frame, loaded) =>
                    frame == null && !loaded ? fallback : child,
                errorBuilder: (_, e, s) => fallback));
    return SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
            borderRadius: BorderRadius.circular(circle ? 999 : 12),
            child: content));
  }
}

class RecordPainter extends CustomPainter {
  const RecordPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .7, size.height * .46);
    final radius = size.shortestSide * .6;
    final p = Paint()
      ..color = AppColors.highlight.withValues(alpha: .1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 1; i <= 9; i++) {
      canvas.drawCircle(center, radius * i / 9, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class SourceBadge extends StatelessWidget {
  final String source;
  const SourceBadge(this.source, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(source == 'supabase' ? 'LOCAL CATALOG' : source.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 9,
              letterSpacing: 1.4,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600));
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onSeeAll;
  const SectionHeader(this.title, {super.key, this.subtitle, this.onSeeAll});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 16),
      child: Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: Theme.of(context).textTheme.bodySmall)
          ]
        ])),
        if (onSeeAll != null)
          TextButton(onPressed: onSeeAll, child: const Text('See all'))
      ]));
}

class MusicEmptyState extends StatelessWidget {
  final String title, message;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;
  const MusicEmptyState(
      {super.key,
      required this.title,
      this.message = '',
      this.icon = Icons.library_music_outlined,
      this.action,
      this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      child: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(20)),
                    child: Icon(icon,
                        size: 28,
                        color: Theme.of(context).colorScheme.primary)),
                const SizedBox(height: 16),
                Text(title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                if (message.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(message,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall)
                ],
                if (action != null) ...[
                  const SizedBox(height: 20),
                  MusicButton(
                      label: action!, onPressed: onAction, secondary: true)
                ]
              ]))));
}

class MusicErrorState extends StatelessWidget {
  final String message;
  final VoidCallback retry;
  const MusicErrorState(
      {super.key, required this.message, required this.retry});
  @override
  Widget build(BuildContext context) => MusicEmptyState(
      title: 'A little interruption',
      message: message,
      icon: Icons.wifi_off_rounded,
      action: 'Retry',
      onAction: retry);
}

class LoadingSkeleton extends StatelessWidget {
  final int count;
  const LoadingSkeleton({super.key, this.count = 3});
  @override
  Widget build(BuildContext context) => Semantics(
      label: 'Loading music',
      child: Column(children: [
        for (var i = 0; i < count; i++)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10))),
                const SizedBox(width: 16),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      FractionallySizedBox(
                          widthFactor: .65,
                          child: Container(
                              height: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest)),
                      const SizedBox(height: 10),
                      FractionallySizedBox(
                          widthFactor: .35,
                          child: Container(
                              height: 8,
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest))
                    ]))
              ]))
      ]));
}

class MusicSearchField extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSubmit;
  final String hint;
  const MusicSearchField(
      {super.key,
      required this.controller,
      required this.onSubmit,
      this.hint = 'Songs, artists, albums…'});
  @override
  Widget build(BuildContext context) => TextField(
      controller: controller,
      maxLength: 120,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => onSubmit(),
      decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search_rounded),
          counterText: '',
          suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
            MusicIconButton(
                label: 'Clear search',
                icon: Icons.close,
                onPressed: controller.clear),
            MusicIconButton(
                label: 'Submit search',
                icon: Icons.arrow_forward_rounded,
                onPressed: onSubmit)
          ])));
}

enum MusicCardKind { track, album, artist, genre, playlist }

class MusicCard extends StatelessWidget {
  final String title, subtitle;
  final String? image;
  final MusicCardKind kind;
  final VoidCallback? onTap, onPlay;
  final Widget? menu;
  final Widget? footer;
  const MusicCard(
      {super.key,
      required this.title,
      this.subtitle = '',
      this.image,
      this.kind = MusicCardKind.album,
      this.onTap,
      this.onPlay,
      this.menu,
      this.footer});
  @override
  Widget build(BuildContext context) => HoverSurface(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(children: [
          MusicArtwork(
              url: image,
              seed: title,
              circle: kind == MusicCardKind.artist,
              icon: kind == MusicCardKind.playlist
                  ? Icons.queue_music
                  : kind == MusicCardKind.artist
                      ? Icons.person_outline
                      : Icons.album_outlined),
          if (menu != null)
            Positioned(
                right: 0,
                top: 0,
                child: Material(
                    color: Theme.of(context)
                        .colorScheme
                        .surface
                        .withValues(alpha: .85),
                    borderRadius: BorderRadius.circular(24),
                    child: menu)),
          if (onPlay != null)
            Positioned(
                right: 8,
                bottom: 8,
                child: IconButton.filled(
                    onPressed: onPlay,
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.button,
                        foregroundColor: Colors.white),
                    tooltip: 'Play $title',
                    icon: const Icon(Icons.play_arrow_rounded)))
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 4),
        Text(subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall),
        if (footer != null) footer!,
      ]));
}

class MusicHero extends StatelessWidget {
  final String eyebrow, title, description;
  final Widget? artwork;
  final List<Widget> actions;
  const MusicHero(
      {super.key,
      required this.title,
      this.eyebrow = 'YOUR SOUND, YOUR SPACE',
      this.description = '',
      this.artwork,
      this.actions = const []});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 640;
        final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(eyebrow,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      letterSpacing: 2,
                      fontWeight: FontWeight.w600,
                      color: AppColors.highlight)),
              const SizedBox(height: 16),
              Text(title,
                  style: (wide
                          ? Theme.of(context).textTheme.displayMedium
                          : Theme.of(context).textTheme.headlineLarge)
                      ?.copyWith(color: AppColors.text)),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(description,
                    style: const TextStyle(color: AppColors.grey, height: 1.7))
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 24),
                Wrap(spacing: 12, runSpacing: 12, children: actions)
              ]
            ]);
        return ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Container(
                width: double.infinity,
                padding: EdgeInsets.all(wide ? 36 : 24),
                decoration: const BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                      Color(0xff232035),
                      AppColors.surface,
                      Color(0xff19132B)
                    ])),
                child: wide
                    ? Row(children: [
                        Expanded(flex: 3, child: text),
                        const SizedBox(width: 36),
                        Expanded(
                            flex: 2,
                            child: Center(
                                child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 280),
                                    child: artwork ??
                                        const AspectRatio(
                                            aspectRatio: 1,
                                            child: CustomPaint(
                                                painter: RecordPainter())))))
                      ])
                    : text));
      });
}

Future<T?> musicDialog<T>(BuildContext context, Widget child) =>
    MediaQuery.sizeOf(context).width < 600
        ? showModalBottomSheet<T>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) => Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom),
                child: child))
        : showDialog<T>(context: context, builder: (_) => child);
void musicToast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
