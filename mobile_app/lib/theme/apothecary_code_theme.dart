// Tema de coloreado de sintaxis *Apothecary Forge* para `re_editor` + `re_highlight`.
// Registra lenguajes reales (HTML/XML, CSS, JavaScript, TypeScript, JSON, Python, Rust, Bash,
// Dart, YAML, Markdown, SQL) manteniendo exclusivamente la paleta cálida (carbón, ámbar,
// esmeralda, coral y miel) sin tonos azules ni morados.

import 'package:flutter/painting.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';

import 'apothecary_theme.dart';

class ApothecaryCodeTheme {
  /// Mapa de estilos *Apothecary Forge* compatible con `re_highlight`.
  static const Map<String, TextStyle> highlightStyles = {
    'root': TextStyle(
      color: ApothecaryColors.textPrimary,
      backgroundColor: ApothecaryColors.bgCanvas,
    ),
    'comment': TextStyle(
      color: ApothecaryColors.textMuted,
      fontStyle: FontStyle.italic,
    ),
    'quote': TextStyle(
      color: ApothecaryColors.textMuted,
      fontStyle: FontStyle.italic,
    ),
    'keyword': TextStyle(
      color: ApothecaryColors.amber,
      fontWeight: FontWeight.w600,
    ),
    'selector-tag': TextStyle(
      color: ApothecaryColors.amber,
      fontWeight: FontWeight.w600,
    ),
    'built_in': TextStyle(
      color: ApothecaryColors.honey,
      fontWeight: FontWeight.w600,
    ),
    'type': TextStyle(color: ApothecaryColors.honey),
    'class-title': TextStyle(color: ApothecaryColors.honey),
    'title': TextStyle(color: ApothecaryColors.honey),
    'title.function_': TextStyle(color: ApothecaryColors.honey),
    'title.class_': TextStyle(color: ApothecaryColors.honey),
    'function': TextStyle(color: ApothecaryColors.honey),
    'string': TextStyle(color: ApothecaryColors.emerald),
    'regexp': TextStyle(color: ApothecaryColors.emerald),
    'meta-string': TextStyle(color: ApothecaryColors.emerald),
    'addition': TextStyle(color: ApothecaryColors.emerald),
    'number': TextStyle(color: ApothecaryColors.coral),
    'literal': TextStyle(color: ApothecaryColors.coral),
    'boolean': TextStyle(color: ApothecaryColors.coral),
    'deletion': TextStyle(color: ApothecaryColors.coral),
    'tag': TextStyle(color: ApothecaryColors.amber),
    'name': TextStyle(color: ApothecaryColors.amber),
    'attr': TextStyle(color: ApothecaryColors.honey),
    'attribute': TextStyle(color: ApothecaryColors.honey),
    'selector-class': TextStyle(color: ApothecaryColors.honey),
    'selector-id': TextStyle(color: ApothecaryColors.amber),
    'selector-attr': TextStyle(color: ApothecaryColors.emerald),
    'selector-pseudo': TextStyle(color: ApothecaryColors.honey),
    'property': TextStyle(color: ApothecaryColors.honey),
    'variable': TextStyle(color: ApothecaryColors.textPrimary),
    'template-variable': TextStyle(color: ApothecaryColors.coral),
    'params': TextStyle(color: ApothecaryColors.textSecondary),
    'operator': TextStyle(color: ApothecaryColors.amber),
    'punctuation': TextStyle(color: ApothecaryColors.textSecondary),
    'symbol': TextStyle(color: ApothecaryColors.coral),
    'bullet': TextStyle(color: ApothecaryColors.amber),
    'link': TextStyle(
      color: ApothecaryColors.emerald,
      decoration: TextDecoration.underline,
    ),
    'meta': TextStyle(color: ApothecaryColors.honey),
    'doctag': TextStyle(color: ApothecaryColors.amber),
    'section': TextStyle(
      color: ApothecaryColors.amber,
      fontWeight: FontWeight.w700,
    ),
    'strong': TextStyle(fontWeight: FontWeight.w700),
    'emphasis': TextStyle(fontStyle: FontStyle.italic),
  };

  /// Mapea el lenguaje devuelto por Rust (`FileNode.language`) al modo de `re_highlight`.
  static String resolveLanguageKey(String language) {
    switch (language.toLowerCase()) {
      case 'html':
      case 'htm':
      case 'svg':
      case 'xml':
        return 'xml';
      case 'css':
      case 'scss':
        return 'css';
      case 'javascript':
      case 'js':
      case 'jsx':
      case 'mjs':
        return 'javascript';
      case 'typescript':
      case 'ts':
      case 'tsx':
        return 'typescript';
      case 'json':
        return 'json';
      case 'python':
      case 'py':
        return 'python';
      case 'rust':
      case 'rs':
        return 'rust';
      case 'shell':
      case 'sh':
      case 'bash':
        return 'bash';
      case 'dart':
        return 'dart';
      case 'yaml':
      case 'yml':
      case 'toml':
        return 'yaml';
      case 'markdown':
      case 'md':
        return 'markdown';
      case 'sql':
        return 'sql';
      default:
        return 'plaintext';
    }
  }

  /// Construye un `CodeHighlightTheme` enfocado al lenguaje del archivo activo.
  static CodeHighlightTheme? themeForLanguage(String language) {
    final key = resolveLanguageKey(language);
    final mode = switch (key) {
      'xml' => langXml,
      'css' => langCss,
      'javascript' => langJavascript,
      'typescript' => langTypescript,
      'json' => langJson,
      'python' => langPython,
      'rust' => langRust,
      'bash' => langBash,
      'dart' => langDart,
      'yaml' => langYaml,
      'markdown' => langMarkdown,
      'sql' => langSql,
      _ => null,
    };

    if (mode == null) {
      return null;
    }

    return CodeHighlightTheme(
      languages: {
        key: CodeHighlightThemeMode(mode: mode),
      },
      theme: highlightStyles,
    );
  }
}
