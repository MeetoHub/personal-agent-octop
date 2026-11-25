import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/octop_theme.dart';
import '../glass.dart';
import '../icons/octop_icons.dart';

/// 定时任务简报引用，对齐 Kotlin `Brief.kt` 里的 `BriefRef`。
///
/// 消息里只存这个引用，不把整页 HTML 塞进聊天记录。
class BriefRef {
  const BriefRef({
    this.kind = '',
    this.title = '简报',
    this.briefId = '',
    this.htmlPath = '',
    this.subtitle,
    this.agentId = '',
  });

  final String kind;
  final String title;
  final String briefId;
  final String htmlPath;
  final String? subtitle;
  final String agentId;
}

/// 图片字节加载器。鉴权由调用方决定：
/// 渲染器按 Kotlin 规则传入 `auth: !url.startsWith('http')`，
/// 相对路径（NAS 本体文件）需要 token，外链图片不需要。
typedef OctopMarkdownImageLoader = Future<Uint8List?> Function(
  String url, {
  required bool auth,
});

/// 单条消息最多渲染这么多字；再长只显示前一段（防止巨大工具输出卡死主线程）。
const int _maxRenderChars = 12000;

/// 和 Kotlin 版一致：块级语法是本项目自己的方言（文件卡/链接卡/三种表格），
/// 因此块级仍按原行规则扫描；行内标记交给 markdown 包的 AST，避免手写行内解析。
final md.Document _inlineDocument = md.Document(
  extensionSet: md.ExtensionSet.none,
  encodeHtml: false,
  withDefaultBlockSyntaxes: false,
  inlineSyntaxes: [_BareUrlInlineSyntax()],
);

/// 助手消息的轻量 Markdown 渲染，1:1 对齐 Kotlin `MarkdownText.kt`。
///
/// 流式安全：未闭合的 ``` 会一直渲染成代码块，直到闭合为止；半截加粗、
/// 半截链接、半截 URL 都按普通文字显示，不会抛异常。80ms 节流由调用方负责，
/// 本组件只渲染当前拿到的文本。
class OctopMarkdown extends StatelessWidget {
  const OctopMarkdown({
    super.key,
    required this.text,
    this.fontSize = 16,
    this.lineHeight = 27,
    this.color,
    this.streaming = false,
    this.onOpenUrl,
    this.imageLoader,
    this.onOpenFile,
    this.onOpenBrief,
  });

  final String text;
  final double fontSize;
  final double lineHeight;
  final Color? color;
  final bool streaming;

  /// 普通链接、链接卡、图片卡、GitHub 表格行点击。
  final void Function(String url)? onOpenUrl;

  /// 外链图片/鉴权图片的字节加载；为空时图片卡退化成链接卡。
  final OctopMarkdownImageLoader? imageLoader;

  /// 文件卡点击；未提供时退回普通链接回调。
  final void Function(String name, String url)? onOpenFile;

  /// 简报卡点击。
  final void Function(BriefRef ref)? onOpenBrief;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    // 单条消息可能是巨大的工具输出（几十万字）；整段排版会把主线程卡死。
    final renderText = text.length > _maxRenderChars
        ? text.substring(0, _maxRenderChars)
        : text;
    final blocks = _parseMarkdown(renderText, streaming: streaming);
    final textColor = color ?? c.textPrimary;
    final children = <Widget>[
      for (final block in blocks) _buildBlock(context, block, textColor),
    ];
    if (text.length > renderText.length) {
      children.add(
        Text(
          '内容过长，已截断显示（共 ${text.length} 字）',
          style: _mdTextStyle(
            fontSize: 12,
            lineHeight: 17,
            color: c.textTertiary,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: _spaced(children, 6),
    );
  }

  Widget _buildBlock(BuildContext context, _MdBlock block, Color textColor) {
    final c = context.octop;
    final bodyStyle = _mdTextStyle(
      fontSize: fontSize,
      lineHeight: lineHeight,
      color: textColor,
    );
    final codeBg = c.bgTertiary;

    if (block is _ParagraphBlock) {
      return _InlineText(
        _parseInline(block.text),
        style: bodyStyle,
        linkColor: c.brand,
        codeBg: codeBg,
        onOpenUrl: onOpenUrl,
      );
    }

    if (block is _HeadingBlock) {
      final headingSize = switch (block.level) {
        1 => 19.0,
        2 => 17.5,
        3 => 16.5,
        _ => 16.0,
      };
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: _InlineText(
          block.nodes,
          style: _mdTextStyle(
            fontSize: headingSize,
            lineHeight: lineHeight,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
          linkColor: c.brand,
          codeBg: codeBg,
          onOpenUrl: onOpenUrl,
        ),
      );
    }

    if (block is _BulletBlock) {
      return Padding(
        padding: EdgeInsets.only(left: block.indent * 14.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('•', style: bodyStyle.copyWith(color: c.textSecondary)),
            const SizedBox(width: 8),
            Expanded(
              child: _InlineText(
                block.nodes,
                style: bodyStyle,
                linkColor: c.brand,
                codeBg: codeBg,
                onOpenUrl: onOpenUrl,
              ),
            ),
          ],
        ),
      );
    }

    if (block is _NumberedBlock) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Text(
              block.number,
              style: bodyStyle.copyWith(color: c.textSecondary),
            ),
          ),
          Expanded(
            child: _InlineText(
              block.nodes,
              style: bodyStyle,
              linkColor: c.brand,
              codeBg: codeBg,
              onOpenUrl: onOpenUrl,
            ),
          ),
        ],
      );
    }

    if (block is _CodeBlock) {
      return _CodeCard(lang: block.lang, code: block.code);
    }

    if (block is _LinkCardBlock) {
      return _LinkCardView(
        title: block.title,
        url: block.url,
        onOpenUrl: onOpenUrl,
      );
    }

    if (block is _ImageCardBlock) {
      return _MarkdownImageCard(
        alt: block.alt,
        url: block.url,
        loader: imageLoader,
        onOpenUrl: onOpenUrl,
      );
    }

    if (block is _BriefBlock) {
      return _BriefEntryCard(ref: block.ref, onOpenBrief: onOpenBrief);
    }

    if (block is _FileBlock) {
      return _FileCard(
        name: block.name,
        url: block.url,
        color: textColor,
        onOpenFile: onOpenFile,
        onOpenUrl: onOpenUrl,
      );
    }

    if (block is _TableBlock) {
      return _MarkdownTable(rows: block.rows, onOpenUrl: onOpenUrl);
    }

    return const SizedBox.shrink();
  }
}

/* ───────────────────────── 块模型 ───────────────────────── */

sealed class _MdBlock {
  const _MdBlock();
}

class _ParagraphBlock extends _MdBlock {
  const _ParagraphBlock(this.text, this.nodes);

  final String text;
  final List<md.Node> nodes;
}

class _HeadingBlock extends _MdBlock {
  const _HeadingBlock(this.level, this.text, this.nodes);

  final int level;
  final String text;
  final List<md.Node> nodes;
}

class _BulletBlock extends _MdBlock {
  const _BulletBlock(this.text, this.nodes, this.indent);

  final String text;
  final List<md.Node> nodes;
  final int indent;
}

class _NumberedBlock extends _MdBlock {
  const _NumberedBlock(this.number, this.text, this.nodes);

  final String number;
  final String text;
  final List<md.Node> nodes;
}

class _CodeBlock extends _MdBlock {
  const _CodeBlock(this.lang, this.code);

  final String lang;
  final String code;
}

/// 第一行是表头；列数按表头对齐，缺的补空，多的截掉。
class _TableBlock extends _MdBlock {
  const _TableBlock(this.rows);

  final List<List<String>> rows;
}

class _FileBlock extends _MdBlock {
  const _FileBlock(this.name, this.url);

  final String name;
  final String url;
}

class _LinkCardBlock extends _MdBlock {
  const _LinkCardBlock(this.title, this.url);

  final String title;
  final String url;
}

class _ImageCardBlock extends _MdBlock {
  const _ImageCardBlock(this.alt, this.url);

  final String alt;
  final String url;
}

class _BriefBlock extends _MdBlock {
  const _BriefBlock(this.ref);

  final BriefRef ref;
}

/* ───────────────────────── 正则与工具 ───────────────────────── */

final RegExp _wholeLinkRe = RegExp(r'^\[([^\]]+)]\(([^)\s]+)\)$');
final RegExp _imageLineRe = RegExp(r'^!\[([^\]]*)]\(([^)\s]+)\)$');
final RegExp _bareUrlRe = RegExp(r'https?://[^\s|｜]+');
final RegExp _fileExtRe = RegExp(
  r'\.(pdf|docx?|xlsx?|pptx?|csv|txt|md|zip|png|jpe?g|webp|gif|mp3|mp4|json)$',
  caseSensitive: false,
);
final RegExp _bulletRe = RegExp(r'^(\s*)[-*•]\s+(.*)$');
final RegExp _numberedRe = RegExp(r'^(\s*)(\d+[.)])\s+(.*)$');
final RegExp _headingRe = RegExp(r'^(#{1,4})\s+(.*)$');
final RegExp _fenceRe = RegExp(r'^```(\w*)\s*$');
final RegExp _tableSepCellRe = RegExp(r'^:?-{2,}:?$');
final RegExp _markdownUrlRe = RegExp(r'\[[^\]]*]\((https?://[^)]+)\)');
final RegExp _plainUrlRe = RegExp(r'https?://\S+');

TextStyle _mdTextStyle({
  required double fontSize,
  required double lineHeight,
  Color? color,
  FontWeight? fontWeight,
  FontStyle? fontStyle,
}) {
  return TextStyle(
    fontSize: fontSize,
    height: fontSize > 0 ? lineHeight / fontSize : 1,
    color: color,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
  );
}

List<Widget> _spaced(List<Widget> children, double gap) {
  if (children.length < 2) return children;
  final out = <Widget>[];
  for (var i = 0; i < children.length; i++) {
    if (i > 0) out.add(SizedBox(height: gap));
    out.add(children[i]);
  }
  return out;
}

String _trimChars(String value, String chars) {
  var start = 0;
  var end = value.length;
  while (start < end && chars.contains(value[start])) {
    start++;
  }
  while (end > start && chars.contains(value[end - 1])) {
    end--;
  }
  return value.substring(start, end);
}

String _trimTrailingChars(String value, String chars) {
  var end = value.length;
  while (end > 0 && chars.contains(value[end - 1])) {
    end--;
  }
  return value.substring(0, end);
}

String _hostOf(String url) {
  String host = '';
  try {
    host = Uri.parse(url).host;
  } catch (_) {
    host = '';
  }
  if (host.isEmpty) return url;
  final cleaned = host.startsWith('www.') ? host.substring(4) : host;
  return cleaned.isEmpty ? url : cleaned;
}

String _uriHost(String url) {
  try {
    return Uri.parse(url).host;
  } catch (_) {
    return '';
  }
}

String? _extractUrl(String cell) {
  final markdown = _markdownUrlRe.firstMatch(cell);
  final fromMarkdown = markdown?.group(1);
  if (fromMarkdown != null) return fromMarkdown;
  final plain = _plainUrlRe.firstMatch(cell);
  if (plain == null) return null;
  return _trimTrailingChars(plain.group(0)!, '.,;)]');
}

List<String> _tableCells(String line) {
  final trimmed = line.trim();
  var start = 0;
  var end = trimmed.length;
  while (start < end && trimmed[start] == '|') {
    start++;
  }
  while (end > start && trimmed[end - 1] == '|') {
    end--;
  }
  return trimmed
      .substring(start, end)
      .split('|')
      .map((cell) => cell.trim())
      .toList();
}

bool _isTableSeparator(String line) {
  final trimmed = line.trim();
  if (!trimmed.contains('|') || !trimmed.contains('-')) return false;
  final cells = _tableCells(trimmed);
  return cells.isNotEmpty && cells.every(_tableSepCellRe.hasMatch);
}

bool _looksLikeFile(String name, String url) {
  return _fileExtRe.hasMatch(name) ||
      _fileExtRe.hasMatch(url.split('?').first) ||
      url.contains('/api/files/');
}

int _columnIndex(List<String> headers, List<String> needles) {
  for (var i = 0; i < headers.length; i++) {
    final header = headers[i].toLowerCase();
    for (final needle in needles) {
      if (header.contains(needle.toLowerCase())) return i;
    }
  }
  return -1;
}

T? _getOrNull<T>(List<T> list, int index) {
  if (index < 0 || index >= list.length) return null;
  return list[index];
}

String _cleanLinkTitle(String raw) {
  var value = raw.replaceAll('**', '').replaceAll('*', '').trim();
  while (value.isNotEmpty && (value.endsWith('：') || value.endsWith(':'))) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

String? _bareLinkTitle(List<_MdBlock> blocks) {
  String? clean(String raw) {
    final value = _cleanLinkTitle(raw);
    return value.isEmpty ? null : value;
  }

  for (final block in blocks.reversed) {
    if (block is _HeadingBlock) return clean(block.text);
    if (block is _NumberedBlock) return clean(block.text);
    if (block is _ParagraphBlock) {
      final first = block.text.split('\n').first.trim();
      if (first.startsWith('**') && first.endsWith('**')) return clean(first);
    } else if (block is _BulletBlock) {
      if (block.text.startsWith('**')) return clean(block.text);
    }
  }
  return null;
}

BriefRef? _parseBrief(String raw) {
  Object? decoded;
  try {
    decoded = jsonDecode(raw.trim());
  } catch (_) {
    return null;
  }
  if (decoded is! Map) return null;
  final map = decoded;

  String read(List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is String) {
        final text = value.trim();
        if (text.isNotEmpty) return text;
      } else if (value is num || value is bool) {
        return value.toString();
      }
    }
    return '';
  }

  final title = read(['title', 'name']);
  final htmlPath = read(['htmlPath', 'html_path', 'path', 'file']);
  if (title.isEmpty && htmlPath.isEmpty) return null;
  final subtitle = read(['summary', 'subtitle', 'desc']);
  return BriefRef(
    kind: read(['kind', 'type']),
    title: title.isEmpty ? '简报' : title,
    briefId: read(['briefId', 'brief_id', 'id']),
    htmlPath: htmlPath,
    subtitle: subtitle.isEmpty ? null : subtitle,
    agentId: read(['agentId', 'agent_id']),
  );
}

List<md.Node> _parseInline(String text) => _inlineDocument.parseInline(text);

/* ───────────────────────── 块解析 ───────────────────────── */

List<_MdBlock> _parseMarkdown(String src, {required bool streaming}) {
  final out = <_MdBlock>[];
  final lines = src.split('\n');
  var i = 0;
  final para = StringBuffer();

  void flushPara() {
    if (para.isNotEmpty) {
      final text = para.toString().trim();
      out.add(_ParagraphBlock(text, _parseInline(text)));
      para.clear();
    }
  }

  while (i < lines.length) {
    final line = lines[i];
    final trimmed = line.trimRight();

    // 围栏代码：从开标记一路吃到闭标记；没闭合就吃到结尾（流式中常见）。
    final fence = _fenceRe.firstMatch(trimmed.trimLeft());
    if (fence != null) {
      flushPara();
      final lang = fence.group(1) ?? '';
      final body = StringBuffer();
      i++;
      var closed = false;
      while (i < lines.length) {
        if (lines[i].trimLeft().startsWith('```')) {
          closed = true;
          i++;
          break;
        }
        body
          ..write(lines[i])
          ..write('\n');
        i++;
      }
      var bodyText = body.toString();
      while (bodyText.endsWith('\n')) {
        bodyText = bodyText.substring(0, bodyText.length - 1);
      }
      // 简报块是给 App 解析的引用，不是给用户看的代码。
      // 流式时没闭合就整块吞掉，避免半截 JSON 闪出来。
      if (lang.toLowerCase() == 'brief') {
        if (closed) {
          final ref = _parseBrief(bodyText);
          if (ref != null) out.add(_BriefBlock(ref));
        }
        if (!closed) break;
        continue;
      }
      out.add(_CodeBlock(lang, bodyText));
      if (!closed) break;
      continue;
    }

    // 表格：表头行 + 分隔行 + 若干行。只有分隔行真的到了才认，
    // 否则流式中途会把半张表画成普通段落。
    final lineTrim = trimmed.trimLeft();
    if (lineTrim.startsWith('|') &&
        i + 1 < lines.length &&
        _isTableSeparator(lines[i + 1])) {
      flushPara();
      final rows = <List<String>>[_tableCells(lineTrim)];
      i += 2;
      while (i < lines.length && lines[i].trimLeft().startsWith('|')) {
        rows.add(_tableCells(lines[i]));
        i++;
      }
      final cols = rows.first.length;
      out.add(
        _TableBlock(
          rows.map((row) {
            if (row.length == cols) return row;
            if (row.length > cols) return row.sublist(0, cols);
            return [...row, ...List<String>.filled(cols - row.length, '')];
          }).toList(),
        ),
      );
      continue;
    }

    // 单独一行的图片 → 图片链接卡（点击打开原图/网页）。
    final image = _imageLineRe.firstMatch(lineTrim);
    if (image != null) {
      flushPara();
      out.add(_ImageCardBlock(image.group(1)!.trim(), image.group(2)!.trim()));
      i++;
      continue;
    }

    // 单独一行的文件链接 → 文件卡。
    final link = _wholeLinkRe.firstMatch(lineTrim);
    if (link != null) {
      final name = link.group(1)!.trim();
      final url = link.group(2)!.trim();
      if (name.isNotEmpty && url.startsWith('http')) {
        flushPara();
        out.add(
          _looksLikeFile(name, url)
              ? _FileBlock(name, url)
              : _LinkCardBlock(name, url),
        );
        i++;
        continue;
      }
    }

    // 裸 URL 行（早报里常见的 `→ https://…`）→ 链接卡。
    final urlMatches = _bareUrlRe.allMatches(lineTrim).toList();
    if (urlMatches.isNotEmpty) {
      final urls = urlMatches
          .map((m) => _trimTrailingChars(m.group(0)!, '.,;)]'))
          .toList();
      final leftover = _trimChars(
        lineTrim.replaceAll(_bareUrlRe, ''),
        ' →|｜·-—\t',
      );
      // 流式时最后一行还没换行，URL 可能只吐了一半：先当普通文字，
      // 等下一行开始（或消息结束）再变成链接卡片。
      final lineComplete = !streaming || i < lines.length - 1;
      if (leftover.trim().isEmpty && lineComplete) {
        flushPara();
        final cardTitle = _bareLinkTitle(out);
        for (final url in urls) {
          out.add(_LinkCardBlock(cardTitle ?? _hostOf(url), url));
        }
        i++;
        continue;
      }
    }

    if (trimmed.trim().isEmpty) {
      flushPara();
      i++;
      continue;
    }

    final heading = _headingRe.firstMatch(trimmed.trimLeft());
    if (heading != null) {
      flushPara();
      final text = heading.group(2)!.trim();
      out.add(
        _HeadingBlock(heading.group(1)!.length, text, _parseInline(text)),
      );
      i++;
      continue;
    }

    final bullet = _bulletRe.firstMatch(trimmed);
    if (bullet != null) {
      flushPara();
      final text = bullet.group(2)!.trim();
      out.add(
        _BulletBlock(
          text,
          _parseInline(text),
          (bullet.group(1) ?? '').length ~/ 2,
        ),
      );
      i++;
      continue;
    }

    final numbered = _numberedRe.firstMatch(trimmed);
    if (numbered != null) {
      flushPara();
      final text = numbered.group(3)!.trim();
      out.add(_NumberedBlock(numbered.group(2)!, text, _parseInline(text)));
      i++;
      continue;
    }

    if (para.isNotEmpty) para.write('\n');
    para.write(trimmed.trim());
    i++;
  }

  flushPara();
  return out;
}

/* ───────────────────────── 行内 AST → TextSpan ───────────────────────── */

/// 对齐 Kotlin 裸 URL 规则：正文里的 http(s) 链接直接可点，尾部标点不吞。
class _BareUrlInlineSyntax extends md.InlineSyntax {
  _BareUrlInlineSyntax() : super(r'https?://[^\s|｜]*[^\s|｜.,;)\]]');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final url = match.group(0)!;
    parser.addNode(md.Element.text('a', url)..attributes['href'] = url);
    return true;
  }
}

class _InlineText extends StatefulWidget {
  const _InlineText(
    this.nodes, {
    required this.style,
    required this.linkColor,
    required this.codeBg,
    this.onOpenUrl,
    this.maxLines,
    this.overflow = TextOverflow.clip,
  });

  final List<md.Node> nodes;
  final TextStyle style;
  final Color linkColor;
  final Color codeBg;
  final void Function(String url)? onOpenUrl;
  final int? maxLines;
  final TextOverflow overflow;

  @override
  State<_InlineText> createState() => _InlineTextState();
}

class _InlineTextState extends State<_InlineText> {
  final List<TapGestureRecognizer> _recognizers = [];
  late List<InlineSpan> _spans;

  @override
  void initState() {
    super.initState();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(covariant _InlineText oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 流式文本每次更新都会换一批 AST 节点；重建 span 并释放旧的点击识别器。
    _rebuildSpans();
  }

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  void _rebuildSpans() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
    _spans = _inlineSpans(
      widget.nodes,
      fontSize: widget.style.fontSize ?? 16,
      linkColor: widget.linkColor,
      codeBg: widget.codeBg,
      onOpenUrl: widget.onOpenUrl,
      recognizers: _recognizers,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(style: widget.style, children: _spans),
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }
}

List<InlineSpan> _inlineSpans(
  List<md.Node> nodes, {
  required double fontSize,
  required Color linkColor,
  required Color codeBg,
  required void Function(String url)? onOpenUrl,
  required List<TapGestureRecognizer> recognizers,
}) {
  final out = <InlineSpan>[];
  for (final node in nodes) {
    if (node is md.Text) {
      out.add(TextSpan(text: node.text));
      continue;
    }
    if (node is! md.Element) continue;

    switch (node.tag) {
      case 'strong':
        out.add(
          TextSpan(
            style: const TextStyle(fontWeight: FontWeight.w600),
            children: _inlineSpans(
              node.children ?? const [],
              fontSize: fontSize,
              linkColor: linkColor,
              codeBg: codeBg,
              onOpenUrl: onOpenUrl,
              recognizers: recognizers,
            ),
          ),
        );
      case 'em':
        out.add(
          TextSpan(
            style: const TextStyle(fontStyle: FontStyle.italic),
            children: _inlineSpans(
              node.children ?? const [],
              fontSize: fontSize,
              linkColor: linkColor,
              codeBg: codeBg,
              onOpenUrl: onOpenUrl,
              recognizers: recognizers,
            ),
          ),
        );
      // Kotlin 原文没有删除线语法；若解析器遇到 ~~x~~ 仍按普通文字处理，
      // 这里保留 del 分支只为兼容 markdown 包可能生成的节点。
      case 'del':
        out.add(
          TextSpan(
            style: const TextStyle(decoration: TextDecoration.lineThrough),
            children: _inlineSpans(
              node.children ?? const [],
              fontSize: fontSize,
              linkColor: linkColor,
              codeBg: codeBg,
              onOpenUrl: onOpenUrl,
              recognizers: recognizers,
            ),
          ),
        );
      case 'code':
        out.add(
          TextSpan(
            text: node.textContent,
            style: TextStyle(
              fontFamily: 'monospace',
              backgroundColor: codeBg,
              fontSize: fontSize * 0.94,
            ),
          ),
        );
      case 'a':
        final href = node.attributes['href'] ?? '';
        TapGestureRecognizer? recognizer;
        if (onOpenUrl != null && href.isNotEmpty) {
          recognizer = TapGestureRecognizer()..onTap = () => onOpenUrl(href);
          recognizers.add(recognizer);
        }
        // Kotlin 的链接文字不解析嵌套标记；这里同样只取纯文本，
        // 也避免父 span 带 recognizer 时子 span 命中区域不一致。
        out.add(
          TextSpan(
            text: node.textContent,
            recognizer: recognizer,
            style: TextStyle(
              color: linkColor,
              decoration: TextDecoration.underline,
            ),
          ),
        );
      case 'img':
        out.add(TextSpan(text: node.attributes['alt'] ?? ''));
      case 'br':
        out.add(const TextSpan(text: '\n'));
      default:
        out.add(
          TextSpan(
            children: _inlineSpans(
              node.children ?? const [],
              fontSize: fontSize,
              linkColor: linkColor,
              codeBg: codeBg,
              onOpenUrl: onOpenUrl,
              recognizers: recognizers,
            ),
          ),
        );
    }
  }
  return out;
}

/* ───────────────────────── 卡片与表格 ───────────────────────── */

class _LinkCardView extends StatelessWidget {
  const _LinkCardView({required this.title, required this.url, this.onOpenUrl});

  final String title;
  final String url;
  final void Function(String url)? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Pressable(
      scaleDown: 0.985,
      onTap: onOpenUrl == null ? null : () => onOpenUrl!(url),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.bgTertiary.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.brand.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: OctopIcon('link', size: 18, color: c.brand),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 18 / 13,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _hostOf(url),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: c.textTertiary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              label: '打开网页',
              child: OctopIcon(
                'arrow-up-right',
                size: 15,
                color: c.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FileCard extends StatelessWidget {
  const _FileCard({
    required this.name,
    required this.url,
    required this.color,
    this.onOpenFile,
    this.onOpenUrl,
  });

  final String name;
  final String url;
  final Color color;
  final void Function(String name, String url)? onOpenFile;
  final void Function(String url)? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final host = _uriHost(url);
    return Pressable(
      scaleDown: 0.985,
      onTap: () {
        if (!url.startsWith('http')) return;
        // 未提供文件回调时退回普通链接回调，保持 Kotlin 的“点开链接”行为。
        if (onOpenFile != null) {
          onOpenFile!(name, url);
        } else {
          onOpenUrl?.call(url);
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.bgTertiary.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            OctopIcon('file-text', size: 20, color: c.brand),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                  if (host.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ],
              ),
            ),
            Text('›', style: TextStyle(fontSize: 16, color: c.textTertiary)),
          ],
        ),
      ),
    );
  }
}

class _BriefEntryCard extends StatelessWidget {
  const _BriefEntryCard({required this.ref, this.onOpenBrief});

  final BriefRef ref;
  final void Function(BriefRef ref)? onOpenBrief;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final icon = ref.kind.toLowerCase().contains('morning')
        ? 'sparkles'
        : 'file-text';
    final subtitle = ref.subtitle?.trim();
    final shownSubtitle = subtitle == null || subtitle.isEmpty
        ? '点击查看'
        : (subtitle.length > 48 ? subtitle.substring(0, 48) : subtitle);

    return Pressable(
      scaleDown: 0.985,
      onTap: () {
        // Kotlin 用 TextHandleMove；Flutter 侧用最接近的选择反馈。
        HapticFeedback.selectionClick();
        onOpenBrief?.call(ref);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: c.brand.withValues(alpha: c.isDark ? 0.16 : 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.brand.withValues(alpha: 0.12)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.brand.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: OctopIcon(icon, size: 19, color: c.brand),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ref.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 19 / 14,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    shownSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 15 / 11,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              label: '打开简报',
              child: OctopIcon(
                'chevron-right',
                size: 17,
                color: c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarkdownImageCard extends StatefulWidget {
  const _MarkdownImageCard({
    required this.alt,
    required this.url,
    this.loader,
    this.onOpenUrl,
  });

  final String alt;
  final String url;
  final OctopMarkdownImageLoader? loader;
  final void Function(String url)? onOpenUrl;

  @override
  State<_MarkdownImageCard> createState() => _MarkdownImageCardState();
}

class _MarkdownImageCardState extends State<_MarkdownImageCard> {
  Uint8List? _bytes;
  bool _failed = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _MarkdownImageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        (oldWidget.loader == null) != (widget.loader == null)) {
      _load();
    }
  }

  Future<void> _load() async {
    final requestId = ++_requestId;
    final loader = widget.loader;
    // 字段在 initState / didUpdateWidget 里同步改，紧接着的 build 会读到；
    // await 之后再 setState。
    _bytes = null;
    _failed = loader == null;
    if (loader == null) return;

    try {
      // 外链图片不带 NAS token；相对路径（本体文件）才走鉴权下载。
      final bytes = await loader(
        widget.url,
        auth: !widget.url.startsWith('http'),
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        if (bytes != null && bytes.isNotEmpty) {
          _bytes = bytes;
          _failed = false;
        } else {
          _failed = true;
        }
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    if (_failed) {
      return _LinkCardView(
        title: widget.alt.isEmpty ? '图片' : widget.alt,
        url: widget.url,
        onOpenUrl: widget.onOpenUrl,
      );
    }

    // 与 Kotlin 的 1600px 采样上限对齐；按屏幕物理宽度解码，避免超大图占内存。
    final cacheWidth =
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(1, 1600)
            .toInt();

    return Pressable(
      scaleDown: 0.99,
      onTap: widget.onOpenUrl == null
          ? null
          : () => widget.onOpenUrl!(widget.url),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: c.bgTertiary.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 100, maxHeight: 280),
              decoration: BoxDecoration(
                color: c.bgTertiary.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(11),
              ),
              clipBehavior: Clip.antiAlias,
              child: _bytes == null
                  ? SizedBox(
                      height: 100,
                      child: Center(
                        child: Text(
                          '正在加载图片…',
                          style: TextStyle(fontSize: 12, color: c.textTertiary),
                        ),
                      ),
                    )
                  : Image.memory(
                      _bytes!,
                      width: double.infinity,
                      fit: BoxFit.contain,
                      cacheWidth: cacheWidth,
                      semanticLabel: widget.alt.isEmpty ? null : widget.alt,
                      errorBuilder: (context, error, stackTrace) {
                        if (!_failed) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted && !_failed) {
                              setState(() => _failed = true);
                            }
                          });
                        }
                        return const SizedBox.shrink();
                      },
                    ),
            ),
            if (widget.alt.isNotEmpty) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  widget.alt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 16 / 11,
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CodeCard extends StatefulWidget {
  const _CodeCard({required this.lang, required this.code});

  final String lang;
  final String code;

  @override
  State<_CodeCard> createState() => _CodeCardState();
}

class _CodeCardState extends State<_CodeCard> {
  late List<String> _lines;
  late bool _expanded;
  bool _copied = false;
  Timer? _copyTimer;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(covariant _CodeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code) {
      _copyTimer?.cancel();
      _reset();
    }
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  void _reset() {
    _lines = widget.code.split('\n');
    _expanded = _lines.length <= 18;
    _copied = false;
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.code));
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final visible = _expanded ? widget.code : _lines.take(14).join('\n');

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        // 按迁移要求：代码块使用主题的 bgCode（Kotlin 原版是 bgTertiary）。
        color: c.bgCode,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            color: c.bgTertiary.withValues(alpha: 0.55),
            padding: const EdgeInsets.only(
              left: 12,
              right: 8,
              top: 6,
              bottom: 6,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  widget.lang.isEmpty ? '代码' : widget.lang,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: c.textTertiary,
                  ),
                ),
                const Spacer(),
                if (_lines.length > 18)
                  Pressable(
                    scaleDown: 0.95,
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      child: Text(
                        _expanded ? '收起' : '展开',
                        style: TextStyle(fontSize: 10, color: c.textSecondary),
                      ),
                    ),
                  ),
                Pressable(
                  scaleDown: 0.95,
                  onTap: _copy,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    child: Text(
                      _copied ? '已复制' : '复制',
                      style: TextStyle(
                        fontSize: 10,
                        color: _copied ? c.success : c.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: _expanded ? 420 : 220),
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Text(
                  visible,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    height: 19 / 12.5,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkdownTable extends StatelessWidget {
  const _MarkdownTable({required this.rows, this.onOpenUrl});

  final List<List<String>> rows;
  final void Function(String url)? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    if (rows.length < 2) return const SizedBox.shrink();
    final headers = rows.first;
    final data = rows.sublist(1);
    if (_isGitHubTable(headers)) {
      return _GitHubTable(headers, data, onOpenUrl);
    }
    if (_isModelTable(headers)) {
      return _ModelTable(headers, data, onOpenUrl);
    }
    return _GenericTable(headers, data, onOpenUrl);
  }
}

bool _isGitHubTable(List<String> headers) {
  return _columnIndex(headers, ['项目', 'repo', 'repository']) >= 0 &&
      _columnIndex(headers, ['star', '⭐', '今日', 'today']) >= 0;
}

bool _isModelTable(List<String> headers) {
  return _columnIndex(headers, ['模型', 'model']) >= 0 &&
      _columnIndex(headers, ['likes', '下载', 'download']) >= 0;
}

class _TableShell extends StatelessWidget {
  const _TableShell({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: c.bgTertiary.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(14),
        // 迁移要求：表格用细边框（Kotlin 原版只靠底色分组）。
        border: Border.all(color: c.borderPrimary, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: _spaced(children, 5),
      ),
    );
  }
}

class _TableValue extends StatelessWidget {
  const _TableValue({required this.cell, this.size = 12, this.onOpenUrl});

  final String cell;
  final double size;
  final void Function(String url)? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return _InlineText(
      _parseInline(cell),
      style: _mdTextStyle(
        fontSize: size,
        lineHeight: size * 1.45,
        color: c.textSecondary,
      ),
      linkColor: c.brand,
      codeBg: c.bgTertiary,
      onOpenUrl: onOpenUrl,
    );
  }
}

class _GitHubTable extends StatelessWidget {
  const _GitHubTable(this.headers, this.rows, this.onOpenUrl);

  final List<String> headers;
  final List<List<String>> rows;
  final void Function(String url)? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final rankIdx = _columnIndex(headers, ['#', '排名', 'rank']);
    final repoIdx = _columnIndex(headers, ['项目', 'repo', 'repository']);
    final todayIdx = _columnIndex(headers, ['今日', 'today']);
    final totalIdx = _columnIndex(headers, ['总', 'total', 'stars']);
    final descIdx = _columnIndex(headers, ['一句话', '说明', 'desc']);

    final items = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final repoRaw = _getOrNull(row, repoIdx) ?? '';
      final repo = repoRaw.trim().isEmpty
          ? (_getOrNull(row, 1) ?? '')
          : repoRaw;
      final rankRaw = _getOrNull(row, rankIdx) ?? '';
      final rank = rankRaw.trim().isEmpty ? '${i + 1}' : rankRaw;
      final today = _getOrNull(row, todayIdx) ?? '';
      final total = _getOrNull(row, totalIdx) ?? '';
      final desc = _getOrNull(row, descIdx) ?? '';
      final url = _extractUrl(repo) ?? _extractUrl(desc);

      final rowBody = Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: c.bgPrimary.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: c.brand.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Text(
                rank,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: c.brand,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _InlineText(
                    _parseInline(repo),
                    style: TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                    linkColor: c.brand,
                    codeBg: c.bgTertiary,
                    onOpenUrl: onOpenUrl,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (today.trim().isNotEmpty || total.trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (today.trim().isNotEmpty) ...[
                          Text(
                            today.startsWith('+') ? today : '+$today',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: c.success,
                            ),
                          ),
                          if (total.trim().isNotEmpty)
                            const SizedBox(width: 10),
                        ],
                        if (total.trim().isNotEmpty)
                          Text(
                            '★ $total',
                            style: TextStyle(
                              fontSize: 10,
                              color: c.textTertiary,
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (desc.trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    _InlineText(
                      _parseInline(desc),
                      style: TextStyle(
                        fontSize: 11,
                        height: 16 / 11,
                        color: c.textSecondary,
                      ),
                      linkColor: c.brand,
                      codeBg: c.bgTertiary,
                      onOpenUrl: onOpenUrl,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (url != null) ...[
              const SizedBox(width: 6),
              Semantics(
                label: '打开',
                child: OctopIcon(
                  'arrow-up-right',
                  size: 14,
                  color: c.textTertiary,
                ),
              ),
            ],
          ],
        ),
      );

      items.add(
        url == null || onOpenUrl == null
            ? rowBody
            : Pressable(
                scaleDown: 0.99,
                onTap: () => onOpenUrl!(url),
                child: rowBody,
              ),
      );
    }

    return _TableShell(children: items);
  }
}

class _ModelTable extends StatelessWidget {
  const _ModelTable(this.headers, this.rows, this.onOpenUrl);

  final List<String> headers;
  final List<List<String>> rows;
  final void Function(String url)? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final modelIdx = _columnIndex(headers, ['模型', 'model']);
    final releaseIdx = _columnIndex(headers, ['发布', 'release', 'date']);
    final likesIdx = _columnIndex(headers, ['likes', '喜欢']);
    final downloadsIdx = _columnIndex(headers, ['下载', 'download']);
    final typeIdx = _columnIndex(headers, ['类型', 'type']);

    final items = <Widget>[];
    for (final row in rows) {
      final modelRaw = _getOrNull(row, modelIdx) ?? '';
      final model = modelRaw.trim().isEmpty
          ? (_getOrNull(row, 0) ?? '')
          : modelRaw;
      final release = _getOrNull(row, releaseIdx) ?? '';
      final likes = _getOrNull(row, likesIdx) ?? '';
      final downloads = _getOrNull(row, downloadsIdx) ?? '';
      final type = _getOrNull(row, typeIdx) ?? '';

      final meta = <String>[
        if (release.trim().isNotEmpty) release,
        if (likes.trim().isNotEmpty) '♥ $likes',
        if (downloads.trim().isNotEmpty) '↓ $downloads',
      ].join(' · ');

      items.add(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: c.bgPrimary.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: _InlineText(
                      _parseInline(model),
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                      linkColor: c.brand,
                      codeBg: c.bgTertiary,
                      onOpenUrl: onOpenUrl,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (type.trim().isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.brand.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        type,
                        style: TextStyle(fontSize: 9, color: c.brand),
                      ),
                    ),
                  ],
                ],
              ),
              if (meta.trim().isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  meta,
                  style: TextStyle(fontSize: 10, color: c.textTertiary),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return _TableShell(children: items);
  }
}

class _GenericTable extends StatelessWidget {
  const _GenericTable(this.headers, this.rows, this.onOpenUrl);

  final List<String> headers;
  final List<List<String>> rows;
  final void Function(String url)? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final items = <Widget>[];
    for (final row in rows) {
      final first = row.isNotEmpty ? row.first : '';
      final firstIsIndex = int.tryParse(first.trim()) != null;
      final title = firstIsIndex ? (_getOrNull(row, 1) ?? '') : first;
      final start = firstIsIndex ? 2 : 1;

      final detail = <Widget>[];
      if (title.trim().isNotEmpty) {
        detail.add(_TableValue(cell: title, size: 13, onOpenUrl: onOpenUrl));
        detail.add(const SizedBox(height: 4));
      }
      for (var i = start; i < row.length; i++) {
        final label = _getOrNull(headers, i) ?? '';
        final value = row[i];
        if (value.trim().isEmpty) continue;
        detail.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (label.trim().isNotEmpty)
                SizedBox(
                  width: 64,
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 10, color: c.textTertiary),
                  ),
                ),
              Expanded(
                child: _TableValue(cell: value, onOpenUrl: onOpenUrl),
              ),
            ],
          ),
        );
        detail.add(const SizedBox(height: 2));
      }

      items.add(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: c.bgPrimary.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: detail,
          ),
        ),
      );
    }
    return _TableShell(children: items);
  }
}
