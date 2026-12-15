import 'package:flutter/material.dart';
import 'package:spotify/core/ai/ai_music_service.dart';
import 'package:spotify/shared/widgets/music_ui.dart';

/// Compact toggle button for the player bar / full player.
class AiRadioDjButton extends StatelessWidget {
  const AiRadioDjButton({super.key});

  @override
  Widget build(BuildContext context) {
    final dj = AiRadioDjController.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: dj.enabled,
      builder: (context, on, _) => MusicIconButton(
        label: on ? 'Turn off AI Radio DJ' : 'Turn on AI Radio DJ',
        icon: on ? Icons.radio_rounded : Icons.radio_outlined,
        selected: on,
        onPressed: dj.toggle,
      ),
    );
  }
}

/// Floating/inline banner shown above the mini/desktop player when AI Radio DJ
/// is active. Renders nothing when disabled so default UI stays clean.
class AiRadioDjBanner extends StatelessWidget {
  const AiRadioDjBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final dj = AiRadioDjController.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: dj.enabled,
      builder: (context, on, _) {
        if (!on) return const SizedBox.shrink();
        final c = Theme.of(context).colorScheme;
        return ValueListenableBuilder<bool>(
          valueListenable: dj.speaking,
          builder: (context, speaking, _) => ValueListenableBuilder<String?>(
            valueListenable: dj.currentScript,
            builder: (context, script, _) => Material(
              color: c.primaryContainer.withValues(alpha: 0.92),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: c.primary.withValues(alpha: 0.3)),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      speaking
                          ? Icons.graphic_eq_rounded
                          : Icons.radio_rounded,
                      size: 18,
                      color: c.primary,
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: c.primary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        speaking ? 'AI DJ ON AIR' : 'AI DJ',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: c.onPrimary,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        script ??
                            'AI Radio DJ đang chờ chuyển bài để giới thiệu...',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: c.onPrimaryContainer,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                    if (speaking)
                      IconButton(
                        tooltip: 'Ngừng đọc',
                        iconSize: 18,
                        visualDensity: VisualDensity.compact,
                        onPressed: dj.stopSpeaking,
                        icon: const Icon(Icons.volume_off_rounded),
                      ),
                    IconButton(
                      tooltip: 'Tắt AI Radio DJ',
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      onPressed: dj.toggle,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
