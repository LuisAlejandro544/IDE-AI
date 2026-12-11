// Controlador `SyntaxCodeController`: Extiende `TextEditingController` para dibujar
// resaltado de sintaxis en tiempo real invocando la función síncrona en Rust `highlightSourceCode`.
// Mapea cada `TokenKind` a los colores vibrantes de Apothecary Forge.

import 'package:material_ui/material_ui.dart';
import '../src/rust/api/ide_api.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';

class SyntaxCodeController extends TextEditingController {
  String language;
  double editorFontSize;

  SyntaxCodeController({
    super.text,
    this.language = 'html',
    this.editorFontSize = 14.0,
  });

  Color _colorForToken(TokenKind kind) {
    switch (kind) {
      case TokenKind.keyword:
        return ApothecaryColors.amber;
      case TokenKind.stringLit:
        return ApothecaryColors.emerald;
      case TokenKind.functionName:
        return ApothecaryColors.coral;
      case TokenKind.numberLit:
        return ApothecaryColors.honey;
      case TokenKind.comment:
        return ApothecaryColors.mossComment;
      case TokenKind.tagName:
        return ApothecaryColors.amber;
      case TokenKind.attributeName:
        return ApothecaryColors.mintClass;
      case TokenKind.operatorSymbol:
        return ApothecaryColors.coral;
      case TokenKind.plain:
        return ApothecaryColors.textPrimary;
    }
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final baseStyle = ApothecaryTheme.monoStyle(fontSize: editorFontSize).merge(style);
    final source = text;
    if (source.isEmpty) {
      return TextSpan(style: baseStyle, text: '');
    }

    List<TokenSpan> spans;
    try {
      spans = highlightSourceCode(source: source, language: language);
    } catch (_) {
      return TextSpan(style: baseStyle, text: source);
    }

    if (spans.isEmpty) {
      return TextSpan(style: baseStyle, text: source);
    }

    final children = <TextSpan>[];
    var cursor = 0;

    for (final span in spans) {
      final start = span.startUtf16.clamp(0, source.length);
      final end = span.endUtf16.clamp(0, source.length);
      if (start > cursor) {
        children.add(TextSpan(text: source.substring(cursor, start)));
      }
      if (end > start) {
        children.add(
          TextSpan(
            text: source.substring(start, end),
            style: TextStyle(color: _colorForToken(span.kind)),
          ),
        );
      }
      cursor = end;
    }

    if (cursor < source.length) {
      children.add(TextSpan(text: source.substring(cursor)));
    }

    return TextSpan(style: baseStyle, children: children);
  }
}
