import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/cat_position.dart';
import '../controllers/cat_position_controller.dart';
import 'cat_mascot_widget.dart';

class DraggableCatOverlay extends StatelessWidget {
  const DraggableCatOverlay({super.key});

  static const double _boxWidth = 220;
  static const double _boxHeight = 220;

  @override
  Widget build(BuildContext context) {
    final CatPositionController controller = context.watch<CatPositionController>();
    final CatPosition position = controller.position;
    final EdgeInsets safeArea = MediaQuery.paddingOf(context);

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double minLeft = safeArea.left;
          final double maxLeft = math.max(
            minLeft,
            constraints.maxWidth - safeArea.right - _boxWidth,
          );
          final double minTop = safeArea.top + kToolbarHeight + 4;
          final double maxTop = math.max(
            minTop,
            constraints.maxHeight - safeArea.bottom - _boxHeight,
          );
          final double left = _lerp(minLeft, maxLeft, position.x);
          final double top = _lerp(minTop, maxTop, position.y);

          return Stack(
            children: <Widget>[
              Positioned(
                left: left,
                top: top,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (DragUpdateDetails details) {
                    final double nextLeft = _clamp(
                      left + details.delta.dx,
                      minLeft,
                      maxLeft,
                    );
                    final double nextTop = _clamp(
                      top + details.delta.dy,
                      minTop,
                      maxTop,
                    );
                    controller.move(
                      CatPosition(
                        x: _ratio(nextLeft, minLeft, maxLeft),
                        y: _ratio(nextTop, minTop, maxTop),
                      ),
                    );
                  },
                  onPanEnd: (_) => unawaited(controller.persist()),
                  onPanCancel: () => unawaited(controller.persist()),
                    child: const SizedBox(
                      width: _boxWidth,
                      height: _boxHeight,
                      child: CatMascotWidget(
                        docked: true,
                        margin: EdgeInsets.zero,
                      ),
                    ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static double _lerp(double min, double max, double ratio) =>
      min + (max - min) * _clamp(ratio, 0.0, 1.0);

  static double _ratio(double value, double min, double max) =>
      max <= min ? 0.0 : _clamp((value - min) / (max - min), 0.0, 1.0);

  static double _clamp(double value, double min, double max) =>
      math.min(max, math.max(min, value));
}
