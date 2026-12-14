// Helpers that reproduce Jsoup / kotlin-lib behaviour on top of package:html.

import 'dart:convert';

import 'package:html/dom.dart';

const _blockTags = {
  'address', 'article', 'aside', 'blockquote', 'br', 'dd', 'div', 'dl', 'dt',
  'fieldset', 'figcaption', 'figure', 'footer', 'form', 'h1', 'h2', 'h3', 'h4',
  'h5', 'h6', 'header', 'hr', 'li', 'main', 'nav', 'ol', 'p', 'pre',
  'section', 'table', 'td', 'th', 'tr', 'ul',
};

final _ws = RegExp(r'\s+');

/// Like Jsoup's `Element.text()`: whitespace-normalised, trimmed text, with
/// block elements separated by a space.
String jsoupText(Node? node) {
  if (node == null) return '';
  final sb = StringBuffer();
  void walk(Node n) {
    if (n is Text) {
      sb.write(n.text);
    } else if (n is Element) {
      final block = _blockTags.contains(n.localName);
      if (block) sb.write(' ');
      for (final c in n.nodes) {
        walk(c);
      }
      if (block) sb.write(' ');
    } else {
      for (final c in n.nodes) {
        walk(c);
      }
    }
  }

  walk(node);
  return sb.toString().replaceAll(_ws, ' ').trim();
}

/// Like Jsoup's `Element.attr(name)`: returns '' when missing.
String attr(Element? e, String name) => e?.attributes[name] ?? '';

/// Escapes text for insertion into HTML.
String htmlEscape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Port of kotlin-lib's `pageOfElem` / `_PageOfElem`: wraps an element in a
/// standalone HTML page, removing scripts, event handlers and (optionally)
/// styles.
String pageOfElem(
  Element elem, {
  bool removeStyleAttr = false,
  String customStyle = '',
  bool keepScripts = false,
}) {
  final toRemove = <Element>[];
  void walk(Element e) {
    final tag = e.localName;
    if ((!keepScripts && tag == 'script') ||
        (removeStyleAttr && tag == 'style')) {
      toRemove.add(e);
      return;
    }
    e.attributes.removeWhere((k, _) {
      final key = k.toString();
      return (removeStyleAttr && key == 'style') ||
          (!keepScripts && key.startsWith('on'));
    });
    for (final c in e.children) {
      walk(c);
    }
  }

  walk(elem);
  for (final e in toRemove) {
    e.remove();
  }

  final head = customStyle.isNotEmpty
      ? '<style type="text/css">$customStyle</style>'
      : '';
  return '<!DOCTYPE html><html><head>$head</head><body>${elem.outerHtml}</body></html>';
}

/// Port of the `url.encode` Lua helper (RFC 3986 unreserved chars kept).
String luaUrlEncode(String? s) {
  if (s == null || s.isEmpty) return '';
  final sb = StringBuffer();
  for (final b in utf8.encode(s.replaceAll('\n', '\r\n'))) {
    final isUnreserved = (b >= 0x30 && b <= 0x39) || // 0-9
        (b >= 0x41 && b <= 0x5A) || // A-Z
        (b >= 0x61 && b <= 0x7A) || // a-z
        b == 0x2D || b == 0x2E || b == 0x5F || b == 0x7E; // - . _ ~
    if (isUnreserved) {
      sb.writeCharCode(b);
    } else {
      sb.write('%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return sb.toString();
}
