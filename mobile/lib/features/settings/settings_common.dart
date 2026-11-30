import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/octop_client.dart';
import '../../core/theme/octop_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/glass.dart';
import '../../widgets/icons/octop_icons.dart';

/// 列表接口的响应 → Map 列表。不是数组返回 null（交给失败态），假装空列表会更糟。
List<Map<String, dynamic>>? jsonList(String body) {
  try {
    final value = jsonDecode(body);
    if (value is! List) return null;
    return value
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  } catch (_) {
    return null;
  }
}

Map<String, dynamic>? jsonObj(String body) {
  try {
    final value = jsonDecode(body);
    if (value is! Map) return null;
    return Map<String, dynamic>.from(value);
  } catch (_) {
    return null;
  }
}

String strOf(Map<String, dynamic> map, List<String> keys) {
  for (final k in keys) {
    final v = map[k];
    if (v == null) continue;
    final s = '$v';
    if (s.trim().isNotEmpty && s != 'null') return s;
  }
  return '';
}

/// 把失败的 HTTP 响应翻译成一句人话。
String reasonOf(OctopResponse res) {
  if (res.code == -1) {
    return '连不上本体：${res.body.length > 70 ? res.body.substring(0, 70) : res.body}';
  }
  final o = jsonObj(res.body);
  final error = o?['error'];
  final message = error is Map ? '${error['message'] ?? ''}'.trim() : '';
  final detail = '${o?['detail'] ?? ''}'.trim();
  final msg = message.isNotEmpty
      ? message
      : (detail.isNotEmpty && detail != 'null' ? detail : null);
  final codeText = switch (res.code) {
    401 => '令牌已过期，请重新登录',
    403 => '这个账号没有该权限',
    404 => '服务端没有这个接口',
    409 => '服务端拒绝：${(msg ?? '').isEmpty ? '状态不允许' : msg}',
    _ => 'HTTP ${res.code}',
  };
  String text;
  if (msg == null) {
    text = codeText;
  } else if (res.code == 401 || res.code == 403 || res.code == 404) {
    text = msg;
  } else {
    text = '$msg（$codeText）';
  }
  return text.length > 140 ? text.substring(0, 140) : text;
}

class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.onBack,
    required this.onReload,
    required this.children,
    this.subtitle,
    this.note,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onBack;
  final VoidCallback onReload;
  final String? note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, right: 10, top: 6),
            child: Row(
              children: [
                Pressable(
                  onTap: onBack,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: OctopIcon(
                        'chevron-left',
                        size: 22,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Pressable(
                  onTap: onReload,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: OctopIcon(
                        'refresh-cw',
                        size: 20,
                        color: c.textTertiary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    height: 32 / 26,
                    color: c.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      color: c.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  children[i],
                ],
                if (note != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    note!,
                    style: TextStyle(
                      fontSize: 10,
                      height: 15 / 10,
                      color: c.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class LoadingBlock extends StatelessWidget {
  const LoadingBlock({super.key, this.text = '加载中…'});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Center(
        child: Text(
          text,
          style: TextStyle(fontSize: 13, color: context.octop.textTertiary),
        ),
      ),
    );
  }
}

class ErrorBlock extends StatelessWidget {
  const ErrorBlock({
    super.key,
    required this.reason,
    required this.onRetry,
  });

  final String reason;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: c.danger,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '失败',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: c.textInverse,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '没取到数据',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: c.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            reason,
            style: TextStyle(
              fontSize: 12,
              height: 18 / 12,
              color: c.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          PillButton(text: '重试', filled: true, onTap: onRetry),
        ],
      ),
    );
  }
}

class KvRow extends StatelessWidget {
  const KvRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: c.textTertiary),
            ),
          ),
          Expanded(
            child: Text(
              value.trim().isEmpty ? '—' : value,
              style: TextStyle(
                fontSize: 12,
                height: 17 / 12,
                color: valueColor ?? c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class KvCard extends StatelessWidget {
  const KvCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Glass(
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle({super.key, required this.text, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Padding(
      padding: const EdgeInsets.only(left: 2, right: 2, top: 10, bottom: 2),
      child: Row(
        children: [
          Container(
            width: 2,
            height: 12,
            decoration: BoxDecoration(
              color: c.brand,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: c.textSecondary,
              letterSpacing: 0.3,
            ),
          ),
          const Spacer(),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(fontSize: 11, color: c.textTertiary),
            ),
        ],
      ),
    );
  }
}

String fmtCount(int n) {
  if (n >= 100000000) return '${(n / 100000000).toStringAsFixed(2)} 亿';
  if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)} 万';
  return '$n';
}

String fmtTime(int epochSeconds) {
  if (epochSeconds <= 0) return '—';
  try {
    final date = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000);
    return DateFormat('MM-dd HH:mm').format(date);
  } catch (_) {
    return '—';
  }
}

class HintCard extends StatelessWidget {
  const HintCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.brand.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          height: 16 / 11,
          color: c.textSecondary,
        ),
      ),
    );
  }
}
