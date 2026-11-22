import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/cat_style.dart';
import '../controllers/activity_controller.dart';

class CatMascotWidget extends StatefulWidget {
  const CatMascotWidget({
    super.key,
    this.hasPendingTasks,
    this.pendingCount,
    this.margin = const EdgeInsets.only(bottom: 20),
    this.docked = false,
    this.showBubble = true,
  });

  final bool? hasPendingTasks;
  final int? pendingCount;
  final EdgeInsets margin;
  final bool docked;
  final bool showBubble;

  @override
  State<CatMascotWidget> createState() => _CatMascotWidgetState();
}

class _CatMascotWidgetState extends State<CatMascotWidget> {
  bool _bubbleVisible = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 7), () {
      if (!mounted) return;
      setState(() => _bubbleVisible = false);
    });
  }

  void _toggleBubble() {
    setState(() => _bubbleVisible = !_bubbleVisible);
    if (_bubbleVisible) _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    final ActivityController controller = context.watch<ActivityController>();
    final int pending =
        widget.pendingCount ?? controller.pendingTasks.length;
    final bool hasPending = widget.hasPendingTasks ?? pending > 0;
    final CatColorStyle style = controller.settings.catColorStyle;
    final bool commentsEnabled = controller.settings.catCommentsEnabled;
    final bool canShowBubble =
        widget.showBubble && commentsEnabled && _bubbleVisible;

    final Widget cat = GestureDetector(
      onTap: widget.showBubble && commentsEnabled ? _toggleBubble : null,
      child: Semantics(
        label: 'Mascota de ApliDeber',
        button: widget.showBubble && commentsEnabled,
        child: SizedBox(
          width: widget.docked ? 62 : 82,
          height: widget.docked ? 62 : 82,
          child: CustomPaint(
            painter: CatMascotPainter(
              style: style,
              isDark: Theme.of(context).brightness == Brightness.dark,
              happy: !hasPending,
            ),
          ),
        ),
      ),
    );

    if (widget.docked) {
      return Padding(
        padding: widget.margin,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            if (canShowBubble)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 212),
                child: _SpeechBubble(
                  pendingCount: pending,
                  hasPending: hasPending,
                  onClose: () => setState(() => _bubbleVisible = false),
                ),
              ),
            cat,
          ],
        ),
      );
    }

    return Padding(
      padding: widget.margin,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          cat,
          const SizedBox(width: 6),
          Expanded(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.centerLeft,
              child: canShowBubble
                  ? _SpeechBubble(
                      pendingCount: pending,
                      hasPending: hasPending,
                      onClose: () => setState(() => _bubbleVisible = false),
                    )
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: widget.showBubble && commentsEnabled
                          ? TextButton.icon(
                              onPressed: _toggleBubble,
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 16,
                              ),
                              label: const Text('¿Qué dice el gato?'),
                            )
                          : const SizedBox.shrink(),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeechBubble extends StatelessWidget {
  const _SpeechBubble({
    required this.pendingCount,
    required this.hasPending,
    required this.onClose,
  });

  final int pendingCount;
  final bool hasPending;
  final VoidCallback onClose;

  String get _message {
    if (!hasPending) {
      return '¡Miau! Todo está al día. Buen trabajo, humano.';
    }
    if (pendingCount == 1) {
      return '¡Miau! Te queda una tarea. Podemos terminarla juntos.';
    }
    if (pendingCount >= 6) {
      return '¡Miau! Hay $pendingCount pendientes. Respira y empieza por la más próxima.';
    }
    return '¡Miau! Tienes $pendingCount tareas pendientes. ¡A estudiar!';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(18),
          topRight: Radius.circular(18),
          bottomRight: Radius.circular(18),
          bottomLeft: Radius.circular(4),
        ),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _message,
                  style: TextStyle(
                    fontSize: 12.2,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasPending
                      ? 'Consejo: divide la tarea en pasos pequeños.'
                      : 'Descansa un poco, te lo ganaste.',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: Icon(
              Icons.close_rounded,
              size: 17,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class CatMascotPainter extends CustomPainter {
  CatMascotPainter({
    required this.style,
    required this.isDark,
    required this.happy,
  });

  final CatColorStyle style;
  final bool isDark;
  final bool happy;

  @override
  void paint(Canvas canvas, Size size) {
    final Color fur = style.fur;
    final Color stripe = style.stripe;
    final Color innerEar = style.innerEar;
    final Color eyeColor = style.eye;
    final bool lightFur = style == CatColorStyle.white;
    final Color lineColor = lightFur
        ? const Color(0xFFB9AD9D)
        : (isDark ? fur.withValues(alpha: 0.7) : stripe);
    final Paint furPaint = Paint()..color = fur;
    final Paint stripePaint = Paint()..color = stripe;
    final Paint innerEarPaint = Paint()..color = innerEar;
    final Paint eyeWhite = Paint()..color = Colors.white;
    final Paint eyePaint = Paint()..color = eyeColor;
    final Paint pupilPaint = Paint()..color = const Color(0xFF191922);
    final Paint blushPaint = Paint()..color = const Color(0xFFFF9FB2);
    final Paint linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final double cx = size.width / 2;
    final Rect body = Rect.fromCenter(
      center: Offset(cx, size.height * 0.72),
      width: size.width * 0.5,
      height: size.height * 0.38,
    );
    canvas.drawOval(body, furPaint);

    final Path tail = Path()
      ..moveTo(size.width * 0.7, size.height * 0.82)
      ..cubicTo(
        size.width * 0.98,
        size.height * 0.84,
        size.width * 0.93,
        size.height * 0.55,
        size.width * 0.84,
        size.height * 0.52,
      );
    canvas.drawPath(tail, linePaint);

    final Path earLeft = Path()
      ..moveTo(size.width * 0.25, size.height * 0.34)
      ..lineTo(size.width * 0.26, size.height * 0.09)
      ..lineTo(size.width * 0.45, size.height * 0.23)
      ..close();
    final Path earRight = Path()
      ..moveTo(size.width * 0.55, size.height * 0.23)
      ..lineTo(size.width * 0.74, size.height * 0.09)
      ..lineTo(size.width * 0.75, size.height * 0.34)
      ..close();
    canvas.drawPath(earLeft, furPaint);
    canvas.drawPath(earRight, furPaint);
    final Path innerLeft = Path()
      ..moveTo(size.width * 0.3, size.height * 0.28)
      ..lineTo(size.width * 0.3, size.height * 0.16)
      ..lineTo(size.width * 0.4, size.height * 0.24)
      ..close();
    final Path innerRight = Path()
      ..moveTo(size.width * 0.6, size.height * 0.24)
      ..lineTo(size.width * 0.7, size.height * 0.16)
      ..lineTo(size.width * 0.7, size.height * 0.28)
      ..close();
    canvas.drawPath(innerLeft, innerEarPaint);
    canvas.drawPath(innerRight, innerEarPaint);

    final Rect head = Rect.fromCenter(
      center: Offset(cx, size.height * 0.4),
      width: size.width * 0.56,
      height: size.height * 0.43,
    );
    canvas.drawOval(head, furPaint);

    if (style == CatColorStyle.striped) {
      for (int index = 0; index < 3; index++) {
        final double x = cx - size.width * 0.1 + index * size.width * 0.1;
        canvas.drawLine(
          Offset(x, size.height * 0.2),
          Offset(x + size.width * 0.02, size.height * 0.28),
          Paint()
            ..color = stripePaint.color
            ..strokeWidth = size.width * 0.035
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    final double eyeY = size.height * (happy ? 0.38 : 0.4);
    for (final double eyeX in <double>[cx - size.width * 0.11, cx + size.width * 0.11]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(eyeX, eyeY),
          width: size.width * 0.15,
          height: size.height * 0.16,
        ),
        eyeWhite,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(eyeX, eyeY),
          width: size.width * 0.11,
          height: size.height * 0.13,
        ),
        eyePaint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(eyeX, eyeY),
          width: size.width * 0.045,
          height: size.height * 0.105,
        ),
        pupilPaint,
      );
      canvas.drawCircle(
        Offset(eyeX + size.width * 0.025, eyeY - size.height * 0.035),
        size.width * 0.016,
        Paint()..color = Colors.white,
      );
    }

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - size.width * 0.18, size.height * 0.49),
        width: size.width * 0.11,
        height: size.height * 0.055,
      ),
      blushPaint..color = const Color(0x66FF9FB2),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx + size.width * 0.18, size.height * 0.49),
        width: size.width * 0.11,
        height: size.height * 0.055,
      ),
      blushPaint,
    );

    final Path nose = Path()
      ..moveTo(cx, size.height * 0.47)
      ..lineTo(cx - size.width * 0.025, size.height * 0.5)
      ..lineTo(cx + size.width * 0.025, size.height * 0.5)
      ..close();
    canvas.drawPath(nose, Paint()..color = const Color(0xFFE97A93));

    canvas.drawLine(
      Offset(cx, size.height * 0.5),
      Offset(cx, size.height * 0.53),
      linePaint,
    );
    final Path smile = Path()
      ..moveTo(cx, size.height * 0.53)
      ..quadraticBezierTo(
        cx - size.width * 0.06,
        size.height * (happy ? 0.57 : 0.55),
        cx - size.width * 0.09,
        size.height * 0.53,
      )
      ..moveTo(cx, size.height * 0.53)
      ..quadraticBezierTo(
        cx + size.width * 0.06,
        size.height * (happy ? 0.57 : 0.55),
        cx + size.width * 0.09,
        size.height * 0.53,
      );
    canvas.drawPath(smile, linePaint);

    for (int index = 0; index < 2; index++) {
      final double offset = index * size.height * 0.035;
      canvas.drawLine(
        Offset(cx - size.width * 0.05, size.height * 0.51 + offset),
        Offset(cx - size.width * 0.22, size.height * 0.49 + offset),
        linePaint,
      );
      canvas.drawLine(
        Offset(cx + size.width * 0.05, size.height * 0.51 + offset),
        Offset(cx + size.width * 0.22, size.height * 0.49 + offset),
        linePaint,
      );
    }

    final Paint pawPaint = Paint()..color = fur;
    for (final double offset in <double>[-size.width * 0.12, size.width * 0.12]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + offset, size.height * 0.88),
          width: size.width * 0.15,
          height: size.height * 0.1,
        ),
        pawPaint,
      );
    }
    if (happy) {
      canvas.drawCircle(
        Offset(size.width * 0.82, size.height * 0.2),
        size.width * 0.025,
        Paint()..color = const Color(0xFFFFD166),
      );
      canvas.drawCircle(
        Offset(size.width * 0.9, size.height * 0.28),
        size.width * 0.015,
        Paint()..color = const Color(0xFFFFD166),
      );
    }
    for (int index = 0; index < 2; index++) {
      final double angle = index == 0 ? -0.5 : 0.4;
      final Offset start = Offset(
        cx + size.width * 0.24,
        size.height * 0.46,
      );
      canvas.drawLine(
        start,
        start +
            Offset(
              math.cos(angle) * size.width * 0.1,
              math.sin(angle) * size.height * 0.08,
            ),
        linePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CatMascotPainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.isDark != isDark ||
      oldDelegate.happy != happy;
}
