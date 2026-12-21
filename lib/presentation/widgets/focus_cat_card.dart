import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/activity_controller.dart';
import '../controllers/focus_controller.dart';
import '../screens/focus_mode_screen.dart';
import 'cat_mascot_widget.dart';

/// Tarjeta de la pantalla principal con el gato del Modo estudio.
/// Solo aparece mientras el modo está activo (o justo al terminar).
class FocusCatCard extends StatelessWidget {
  const FocusCatCard({super.key, this.openOnTap = true});

  final bool openOnTap;

  static String formatDuration(Duration value) {
    final int hours = value.inHours;
    final String minutes = (value.inMinutes % 60).toString().padLeft(2, '0');
    final String seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final FocusController focus = context.watch<FocusController>();
    if (!focus.isActive && !focus.justFinished) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final ActivityController activity = context.read<ActivityController>();
    final String catName = activity.myCatName;
    final bool finished = !focus.isActive;
    final FocusCatState state = focus.catState;

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            focus.clearFinished();
            if (!openOnTap) return;
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const FocusModeScreen()),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 96,
                  height: 96,
                  child: AnimatedFocusCat(
                    state: finished ? FocusCatState.playing : state,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        finished
                            ? '¡Miau! Terminaste tu sesión 🎉'
                            : 'Modo estudio activo',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        finished
                            ? '$catName está orgulloso de ti.'
                            : '$catName: ${state.label} ${state.emoji}',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onTertiaryContainer,
                        ),
                      ),
                      if (!finished) ...<Widget>[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: focus.progress,
                            minHeight: 6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Quedan ${formatDuration(focus.remaining)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gato con una animación distinta para cada estado.
class AnimatedFocusCat extends StatefulWidget {
  const AnimatedFocusCat({super.key, required this.state});

  final FocusCatState state;

  @override
  State<AnimatedFocusCat> createState() => _AnimatedFocusCatState();
}

class _AnimatedFocusCatState extends State<AnimatedFocusCat>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ActivityController activity = context.watch<ActivityController>();
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final double t = _controller.value * 2 * math.pi;
        double dy = 0;
        double angle = 0;
        double scale = 1;
        Offset propOffset = Offset.zero;
        switch (widget.state) {
          case FocusCatState.studying:
            dy = math.sin(t) * 2;
          case FocusCatState.eating:
            dy = math.sin(t * 3).abs() * 5;
          case FocusCatState.playing:
            angle = math.sin(t) * 0.18;
            propOffset = Offset(math.sin(t) * 14, -math.sin(t * 2).abs() * 10);
          case FocusCatState.sleeping:
            scale = 1 + math.sin(t / 2) * 0.03;
            propOffset = Offset(0, -((_controller.value * 12) % 12));
        }
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[
            Transform.translate(
              offset: Offset(0, dy),
              child: Transform.rotate(
                angle: angle,
                child: Transform.scale(
                  scale: scale,
                  child: CustomPaint(
                    size: const Size(84, 84),
                    painter: CatMascotPainter(
                      style: activity.myCatStyle,
                      isDark: theme.brightness == Brightness.dark,
                      happy: widget.state != FocusCatState.sleeping,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: widget.state == FocusCatState.sleeping ? null : 0,
              top: widget.state == FocusCatState.sleeping ? 0 : null,
              child: Transform.translate(
                offset: propOffset,
                child: Text(
                  widget.state.emoji,
                  style: const TextStyle(fontSize: 22),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
