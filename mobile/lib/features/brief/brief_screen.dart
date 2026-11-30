import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/sync/sync_repository.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/brief_controller.dart';
import '../../state/workspace_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';
import '../../widgets/markdown/octop_markdown.dart';

class BriefScreen extends ConsumerStatefulWidget {
  const BriefScreen({super.key});

  @override
  ConsumerState<BriefScreen> createState() => _BriefScreenState();
}

class _BriefScreenState extends ConsumerState<BriefScreen> {
  WebViewController? _web;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final brief = ref.read(briefProvider);
    final c = context.octop;
    if (brief == null) {
      setState(() {
        _loading = false;
        _error = '简报信息丢失，请返回后重新打开';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final agentId = brief.agentId.isNotEmpty
        ? brief.agentId
        : ref.read(workspaceProvider).activeAgentId;
    final url = _urlFor(brief, agentId);
    if (url == null) {
      setState(() {
        _loading = false;
        _error = '这份简报没有 HTML 文件';
      });
      return;
    }
    final bytes = await SyncRepository().downloadBytes(url);
    if (!mounted) return;
    if (bytes == null) {
      setState(() {
        _loading = false;
        _error = '简报加载失败，请检查本体连接后重试';
      });
      return;
    }
    final html = applyBriefTheme(utf8.decode(bytes), c.isDark);
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setBackgroundColor(Colors.transparent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final target = request.url;
            if (target.startsWith('http://') || target.startsWith('https://')) {
              launchUrl(Uri.parse(target), mode: LaunchMode.externalApplication);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadHtmlString(html);
    setState(() {
      _web = controller;
      _loading = false;
    });
  }

  String? _urlFor(BriefRef brief, String agentId) {
    final id = brief.briefId.trim();
    final path = brief.htmlPath.trim();
    if (id.isNotEmpty) {
      final clean = id.replaceAll(RegExp(r'\.html$', caseSensitive: false), '');
      return '/api/agents/$agentId/briefs/${Uri.encodeComponent(clean)}';
    }
    if (path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final rel = path.startsWith('/') ? path.substring(1) : path;
    final encoded = Uri.encodeComponent(rel);
    return '/api/agents/$agentId/workspace/download?path=$encoded&from_workspace=true';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final brief = ref.watch(briefProvider);
    return ColoredBox(
      color: c.bgPage,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Container(
              color: c.bgElevated.withValues(alpha: 0.82),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Pressable(
                    onTap: () {
                      ref.read(briefProvider.notifier).close();
                      Navigator.of(context).maybePop();
                    },
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Center(
                        child: OctopIcon(
                          'chevron-left',
                          size: 20,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          brief?.title ?? '简报',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                        Text(
                          '定时简报',
                          style: TextStyle(
                            fontSize: 10,
                            color: c.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Pressable(
                    onTap: _load,
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Center(
                        child: OctopIcon(
                          'refresh-cw',
                          size: 18,
                          color: c.textTertiary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? Center(
                      child: Text(
                        '正在加载简报…',
                        style: TextStyle(fontSize: 13, color: c.textTertiary),
                      ),
                    )
                  : _error != null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: c.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  PillButton(
                                    text: '重试',
                                    filled: false,
                                    onTap: _load,
                                  ),
                                  const SizedBox(width: 8),
                                  PillButton(
                                    text: '返回',
                                    filled: false,
                                    onTap: () =>
                                        Navigator.of(context).maybePop(),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        )
                      : WebViewWidget(controller: _web!),
            ),
          ],
        ),
      ),
    );
  }
}

String applyBriefTheme(String page, bool dark) {
  final cls = dark ? 'octop-dark' : 'octop-light';
  final htmlTag = RegExp('<html([^>]*)>', caseSensitive: false);
  final match = htmlTag.firstMatch(page);
  if (match == null) return page;
  final attrs = match
      .group(1)!
      .replaceAll(RegExp('''\\sclass=("[^"]*"|'[^']*')''', caseSensitive: false), '');
  return page.replaceRange(
    match.start,
    match.end,
    '<html$attrs class="$cls">',
  );
}
