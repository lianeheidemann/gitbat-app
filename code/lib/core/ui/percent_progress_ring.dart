import 'package:flutter/material.dart';

/// Círculo de progresso com a porcentagem no meio, para as telas em que a
/// conversão é a única coisa acontecendo. [value] vai de 0 a 1.
class PercentProgressRing extends StatelessWidget {
  const PercentProgressRing({super.key, required this.value});

  final double value;

  static const _size = 120.0;

  @override
  Widget build(BuildContext context) {
    final percent = (value * 100).clamp(0, 100).round();
    return SizedBox(
      width: _size,
      height: _size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: _size,
            height: _size,
            child: CircularProgressIndicator(
              // Sem progresso ainda, roda indefinido em vez de fingir 0%.
              value: value > 0.01 ? value : null,
              strokeWidth: 8,
            ),
          ),
          Text(
            '$percent%',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
