//! Módulo `analyzer`: Motor rápido en Rust para tokenización de sintaxis (HTML, CSS, JS/TS, JSON)
//! y detección básica de errores estructurales (llaves, paréntesis o corchetes sin cerrar).
//! Permite que el editor de código en Flutter coloree archivos sin bloquear el hilo principal de UI.

pub use crate::api::models::{CodeDiagnostic, TokenKind, TokenSpan};

const JS_KEYWORDS: &[&str] = &[
    "const", "let", "var", "function", "return", "if", "else", "for", "while", "switch",
    "case", "break", "continue", "import", "export", "from", "default", "async", "await",
    "try", "catch", "finally", "throw", "new", "class", "extends", "true", "false", "null",
    "undefined", "typeof", "of", "in",
];

const CSS_KEYWORDS: &[&str] = &[
    "display", "flex", "grid", "color", "background", "border", "padding", "margin",
    "width", "height", "position", "font-size", "font-family", "border-radius", "gap",
    "align-items", "justify-content", "transition", "transform", "opacity", "z-index",
];

/// Analiza un código fuente y genera spans ordenados sin huecos ni solapamientos.
pub fn highlight_code(source: &str, language: &str) -> Vec<TokenSpan> {
    let bytes = source.as_bytes();
    let len = bytes.len();
    let mut spans = Vec::new();
    let mut i = 0usize;
    let mut utf16_pos = 0u32;

    let advance_utf16 = |slice: &str| -> u32 { slice.encode_utf16().count() as u32 };

    while i < len {
        let ch = source[i..].chars().next().unwrap();

        // Comentarios de línea `//`
        if (language == "javascript" || language == "typescript" || language == "css")
            && source[i..].starts_with("//")
        {
            let end = source[i..].find('\n').map(|o| i + o).unwrap_or(len);
            let ulen = advance_utf16(&source[i..end]);
            spans.push(TokenSpan {
                start_utf16: utf16_pos,
                end_utf16: utf16_pos + ulen,
                kind: TokenKind::Comment,
            });
            utf16_pos += ulen;
            i = end;
            continue;
        }

        // Comentarios de bloque `/* ... */`
        if source[i..].starts_with("/*") {
            let end = source[i + 2..]
                .find("*/")
                .map(|o| i + 2 + o + 2)
                .unwrap_or(len);
            let ulen = advance_utf16(&source[i..end]);
            spans.push(TokenSpan {
                start_utf16: utf16_pos,
                end_utf16: utf16_pos + ulen,
                kind: TokenKind::Comment,
            });
            utf16_pos += ulen;
            i = end;
            continue;
        }

        // Comentarios HTML `<!-- ... -->`
        if (language == "html" || language == "svg") && source[i..].starts_with("<!--") {
            let end = source[i + 4..]
                .find("-->")
                .map(|o| i + 4 + o + 3)
                .unwrap_or(len);
            let ulen = advance_utf16(&source[i..end]);
            spans.push(TokenSpan {
                start_utf16: utf16_pos,
                end_utf16: utf16_pos + ulen,
                kind: TokenKind::Comment,
            });
            utf16_pos += ulen;
            i = end;
            continue;
        }

        // Cadenas de texto `"..."`, `'...'`, `` `...` ``
        if ch == '"' || ch == '\'' || ch == '`' {
            let quote = ch;
            let mut end = i + ch.len_utf8();
            let mut escaped = false;
            while end < len {
                let c = source[end..].chars().next().unwrap();
                end += c.len_utf8();
                if escaped {
                    escaped = false;
                } else if c == '\\' {
                    escaped = true;
                } else if c == quote {
                    break;
                }
            }
            let ulen = advance_utf16(&source[i..end]);
            spans.push(TokenSpan {
                start_utf16: utf16_pos,
                end_utf16: utf16_pos + ulen,
                kind: TokenKind::StringLit,
            });
            utf16_pos += ulen;
            i = end;
            continue;
        }

        // Etiquetas HTML `<tag` o `</tag`
        if (language == "html" || language == "svg") && ch == '<' {
            let mut end = i + 1;
            if end < len && source.as_bytes()[end] == b'/' {
                end += 1;
            }
            while end < len {
                let c = source[end..].chars().next().unwrap();
                if c.is_ascii_alphanumeric() || c == '-' || c == '!' {
                    end += c.len_utf8();
                } else {
                    break;
                }
            }
            let ulen = advance_utf16(&source[i..end]);
            spans.push(TokenSpan {
                start_utf16: utf16_pos,
                end_utf16: utf16_pos + ulen,
                kind: TokenKind::TagName,
            });
            utf16_pos += ulen;
            i = end;
            continue;
        }

        // Números y colores hexadecimales `#121614`
        if ch.is_ascii_digit() || (language == "css" && ch == '#') {
            let mut end = i + ch.len_utf8();
            while end < len {
                let c = source[end..].chars().next().unwrap();
                if c.is_ascii_hexdigit() || c == '.' || c == 'x' || c == '%' {
                    end += c.len_utf8();
                } else {
                    break;
                }
            }
            let ulen = advance_utf16(&source[i..end]);
            spans.push(TokenSpan {
                start_utf16: utf16_pos,
                end_utf16: utf16_pos + ulen,
                kind: TokenKind::NumberLit,
            });
            utf16_pos += ulen;
            i = end;
            continue;
        }

        // Identificadores, palabras clave y llamadas a función `nombre(`
        if ch.is_ascii_alphabetic() || ch == '_' || ch == '$' {
            let mut end = i + ch.len_utf8();
            while end < len {
                let c = source[end..].chars().next().unwrap();
                if c.is_ascii_alphanumeric() || c == '_' || c == '-' || c == '$' {
                    end += c.len_utf8();
                } else {
                    break;
                }
            }
            let word = &source[i..end];
            let next_non_ws = source[end..].trim_start().chars().next();
            let kind = if (language == "javascript" || language == "typescript")
                && JS_KEYWORDS.contains(&word)
            {
                TokenKind::Keyword
            } else if language == "css" && CSS_KEYWORDS.contains(&word) {
                TokenKind::Keyword
            } else if (language == "html" || language == "svg") && next_non_ws == Some('=') {
                TokenKind::AttributeName
            } else if next_non_ws == Some('(') {
                TokenKind::FunctionName
            } else {
                TokenKind::Plain
            };
            let ulen = advance_utf16(word);
            spans.push(TokenSpan {
                start_utf16: utf16_pos,
                end_utf16: utf16_pos + ulen,
                kind,
            });
            utf16_pos += ulen;
            i = end;
            continue;
        }

        // Operadores y puntuación
        if "{}()[];:=+-*/<>!&|.,".contains(ch) {
            let end = i + ch.len_utf8();
            let ulen = advance_utf16(&source[i..end]);
            spans.push(TokenSpan {
                start_utf16: utf16_pos,
                end_utf16: utf16_pos + ulen,
                kind: TokenKind::OperatorSymbol,
            });
            utf16_pos += ulen;
            i = end;
            continue;
        }

        // Espacios u otros caracteres
        let end = i + ch.len_utf8();
        let ulen = advance_utf16(&source[i..end]);
        spans.push(TokenSpan {
            start_utf16: utf16_pos,
            end_utf16: utf16_pos + ulen,
            kind: TokenKind::Plain,
        });
        utf16_pos += ulen;
        i = end;
    }

    spans
}

/// Verifica balanceo básico de llaves, corchetes y paréntesis en JS/CSS/JSON.
pub fn diagnose_code(source: &str, language: &str) -> Vec<CodeDiagnostic> {
    if language == "plaintext" || language == "markdown" {
        return Vec::new();
    }

    let mut diagnostics = Vec::new();
    let mut stack: Vec<(char, u32, u32)> = Vec::new();
    let mut line = 1u32;
    let mut col = 1u32;
    let mut in_string: Option<char> = None;
    let mut escaped = false;

    for ch in source.chars() {
        if ch == '\n' {
            line += 1;
            col = 1;
            if in_string == Some('"') || in_string == Some('\'') {
                in_string = None;
            }
            continue;
        }

        if let Some(q) = in_string {
            if escaped {
                escaped = false;
            } else if ch == '\\' {
                escaped = true;
            } else if ch == q {
                in_string = None;
            }
            col += 1;
            continue;
        }

        if ch == '"' || ch == '\'' || ch == '`' {
            in_string = Some(ch);
            col += 1;
            continue;
        }

        match ch {
            '{' | '(' | '[' => stack.push((ch, line, col)),
            '}' | ')' | ']' => {
                let expected = match ch {
                    '}' => '{',
                    ')' => '(',
                    ']' => '[',
                    _ => unreachable!(),
                };
                match stack.pop() {
                    Some((open, _, _)) if open == expected => {}
                    _ => diagnostics.push(CodeDiagnostic {
                        line,
                        column: col,
                        severity: "error".to_string(),
                        message: format!("Símbolo de cierre inesperado '{}'", ch),
                    }),
                }
            }
            _ => {}
        }
        col += 1;
    }

    for (open, l, c) in stack {
        diagnostics.push(CodeDiagnostic {
            line: l,
            column: c,
            severity: "warning".to_string(),
            message: format!("Falta cerrar '{}'", open),
        });
    }

    diagnostics
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn highlights_js_keywords_and_strings() {
        let spans = highlight_code("const msg = \"Hola\";", "javascript");
        assert!(spans.iter().any(|s| s.kind == TokenKind::Keyword));
        assert!(spans.iter().any(|s| s.kind == TokenKind::StringLit));
    }

    #[test]
    fn diagnoses_unclosed_brace() {
        let diags = diagnose_code("function run() {\n  return 1;", "javascript");
        assert_eq!(diags.len(), 1);
        assert_eq!(diags[0].severity, "warning");
    }
}
