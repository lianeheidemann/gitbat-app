import '../../../app/language_controller.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../video_labels.dart';

/// Barra de progresso do vídeo com o trecho selecionado destacado; toca em
/// qualquer ponto para pular a prévia para lá ([onSeek], em segundos), e
/// volta ao início do trecho automaticamente quando a reprodução passa do
/// fim selecionado.
class PreviewTimeline extends StatelessWidget {
  const PreviewTimeline({
    super.key,
    required this.player,
    required this.durationSeconds,
    required this.startSeconds,
    required this.endSeconds,
    required this.onSeek,
  });

  final VideoPlayerController player;

  /// Duração do vídeo inteiro.
  final double durationSeconds;

  /// O trecho selecionado.
  final double startSeconds;
  final double endSeconds;

  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timeline = AnimatedBuilder(
      animation: player,
      builder: (context, _) {
        final duration = durationSeconds <= 0 ? 1.0 : durationSeconds;
        final current = player.value.position.inMilliseconds / 1000.0;
        final start = (startSeconds / duration).clamp(0.0, 1.0);
        final end = (endSeconds / duration).clamp(0.0, 1.0);
        final position = (current / duration).clamp(0.0, 1.0);

        if (player.value.isPlaying && current >= endSeconds) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!context.mounted) return;
            await player.seekTo(
              Duration(milliseconds: (startSeconds * 1000).round()),
            );
          });
        }

        // Cor dos traços e textos: branca no cartão escuro, a do tema no
        // claro.
        final fg = Theme.of(context).brightness == Brightness.dark
            ? Colors.white
            : Theme.of(context).colorScheme.onSurface;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      final ratio = (details.localPosition.dx / width).clamp(
                        0.0,
                        1.0,
                      );
                      onSeek(ratio * duration);
                    },
                    child: SizedBox(
                      height: 24,
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            child: Container(
                              height: 5,
                              decoration: BoxDecoration(
                                color: fg.withValues(alpha: 0.24),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          Positioned(
                            left: width * start,
                            width: width * (end - start),
                            child: Container(
                              height: 7,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          Positioned(
                            left: (width - 3) * position,
                            child: Container(
                              width: 3,
                              height: 16,
                              decoration: BoxDecoration(
                                color: fg,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Positioned(
                            left: (width - 2) * start,
                            child: Container(
                              width: 2,
                              height: 18,
                              color: fg.withValues(alpha: 0.7),
                            ),
                          ),
                          Positioned(
                            left: (width - 2) * end,
                            child: Container(
                              width: 2,
                              height: 18,
                              color: fg.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    formatSeconds(startSeconds),
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.7),
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    tr(
                      'Atual ${formatSeconds(current.clamp(0, duration).toDouble())}',
                      'Now ${formatSeconds(current.clamp(0, duration).toDouble())}',
                    ),
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.54),
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    formatSeconds(endSeconds),
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.7),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(22)),
      child: ColoredBox(
        // Escuro no tema escuro; no claro, a superfície clara do tema.
        color: theme.brightness == Brightness.dark
            ? const Color(0xF0000000)
            : theme.colorScheme.surfaceContainerHighest,
        child: timeline,
      ),
    );
  }
}
