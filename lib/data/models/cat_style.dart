import 'package:flutter/material.dart';

enum CatColorStyle { black, orange, white, striped }

extension CatColorStyleInfo on CatColorStyle {
  String get label {
    switch (this) {
      case CatColorStyle.black:
        return 'Negro';
      case CatColorStyle.orange:
        return 'Naranja';
      case CatColorStyle.white:
        return 'Blanco';
      case CatColorStyle.striped:
        return 'De rayas';
    }
  }

  String get id => name;

  Color get fur {
    switch (this) {
      case CatColorStyle.black:
        return const Color(0xFF262633);
      case CatColorStyle.orange:
        return const Color(0xFFF39C4A);
      case CatColorStyle.white:
        return const Color(0xFFF7F4EE);
      case CatColorStyle.striped:
        return const Color(0xFFD98B4A);
    }
  }

  Color get stripe {
    switch (this) {
      case CatColorStyle.black:
        return const Color(0xFF15151D);
      case CatColorStyle.orange:
        return const Color(0xFFD97A2C);
      case CatColorStyle.white:
        return const Color(0xFFE4DED2);
      case CatColorStyle.striped:
        return const Color(0xFF8C5528);
    }
  }

  Color get innerEar {
    switch (this) {
      case CatColorStyle.black:
        return const Color(0xFFFF9FB2);
      case CatColorStyle.orange:
        return const Color(0xFFFFC4D1);
      case CatColorStyle.white:
        return const Color(0xFFFFB4C5);
      case CatColorStyle.striped:
        return const Color(0xFFFFB4C5);
    }
  }

  Color get eye {
    switch (this) {
      case CatColorStyle.white:
        return const Color(0xFF7CC7A8);
      default:
        return const Color(0xFFEFCB6B);
    }
  }

  static CatColorStyle fromId(String? id) {
    return CatColorStyle.values.firstWhere(
      (CatColorStyle style) => style.name == id,
      orElse: () => CatColorStyle.black,
    );
  }
}
