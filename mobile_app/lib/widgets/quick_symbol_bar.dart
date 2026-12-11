// Widget `QuickSymbolBar`: Barra ergonómica de acceso rápido para programar en pantallas táctiles.
// Inserta con un solo toque símbolos difíciles de alcanzar en teclados móviles
// (`<`, `>`, `/`, `{`, `}`, `(`, `)`, `[`, `]`, `;`, `"`, `=`, indentación).

import 'package:material_ui/material_ui.dart';
import '../theme/apothecary_theme.dart';

class QuickSymbolBar extends StatelessWidget {
  final ValueChanged<String> onInsert;
  final VoidCallback onIndent;

  const QuickSymbolBar({
    super.key,
    required this.onInsert,
    required this.onIndent,
  });

  static const List<String> _symbols = [
    '<',
    '>',
    '/',
    '{',
    '}',
    '(',
    ')',
    '[',
    ']',
    '=',
    '"',
    "'",
    ';',
    ':',
    '.',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      decoration: const BoxDecoration(
        color: ApothecaryColors.bgPanel,
        border: Border(
          top: BorderSide(color: ApothecaryColors.borderHairline),
          bottom: BorderSide(color: ApothecaryColors.borderHairline),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        itemCount: _symbols.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _SymbolButton(
              label: 'TAB',
              accent: ApothecaryColors.amber,
              onTap: onIndent,
            );
          }
          final sym = _symbols[index - 1];
          return _SymbolButton(
            label: sym,
            accent: ApothecaryColors.textPrimary,
            onTap: () => onInsert(sym),
          );
        },
      ),
    );
  }
}

class _SymbolButton extends StatelessWidget {
  final String label;
  final Color accent;
  final VoidCallback onTap;

  const _SymbolButton({
    required this.label,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ApothecaryColors.bgElevated,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minWidth: 38),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          child: Text(
            label,
            style: ApothecaryTheme.monoStyle(
              fontSize: 13,
              color: accent,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
