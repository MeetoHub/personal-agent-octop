import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/hub_api.dart';
import '../../core/theme/octop_theme.dart';
import '../../state/session_controller.dart';
import '../../widgets/common.dart';
import 'settings_common.dart';

/// 用户管理（GET /api/users，需 users 权限）。
///
/// 字段实测：id / username / role / display_name / email / mfa_active / disabled /
/// login_locked / login_failed_count / last_login_at / created_at / permissions[]。
///
/// 只读。建号、改角色、重置密码、解锁——全是不可逆或高危操作，
/// 手机上点错一个就是别人登不上，一律回网页端。
class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  late final HubApi _hub = HubApi(ref.read(octopClientProvider));
  List<Map<String, dynamic>> _users = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await _hub.users();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (!res.ok) {
        _error = reasonOf(res);
        return;
      }
      final list = jsonList(res.body);
      if (list == null) {
        final body = res.body;
        final preview = body.length > 80 ? body.substring(0, 80) : body;
        _error = '返回的不是列表：$preview';
        return;
      }
      _users = list;
    });
  }

  @override
  Widget build(BuildContext context) {
    final admins = _users.where((u) => strOf(u, ['role']) == 'admin').length;
    return SubPage(
      title: '用户管理',
      subtitle: '谁能用这个本体',
      onBack: () => Navigator.of(context).maybePop(),
      onReload: _load,
      note: '只读。新建用户、改权限、重置密码、解锁都要在网页端做。',
      children: [
        if (_loading) const LoadingBlock(),
        if (_error != null && !_loading)
          ErrorBlock(reason: _error!, onRetry: _load),
        if (!_loading && _error == null) ...[
          SectionTitle(
            text: '共 ${_users.length} 个账号',
            trailing: '管理员 $admins',
          ),
          if (_users.isEmpty)
            const EmptyHint(text: '没有账号数据')
          else
            for (final user in _users) _UserCard(user: user),
        ],
      ],
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user});

  final Map<String, dynamic> user;

  @override
  Widget build(BuildContext context) {
    final c = context.octop;
    final disabled = _asBool(user['disabled']);
    final locked = _asBool(user['login_locked']);
    final mfa = _asBool(user['mfa_active']);
    final directory = _asBool(user['directory']);
    final role = strOf(user, ['role']);
    final username = strOf(user, ['username']);
    final email = strOf(user, ['email']);
    final displayName = strOf(user, ['display_name']);
    final fails = _asInt(user['login_failed_count']);
    final perms = user['permissions'];
    final permList = perms is List
        ? perms.map((e) => '$e').where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final quota = user['token_quota'];
    final maxAgents = user['max_agents'];
    final quotaText =
        quota != null && '$quota' != 'null' ? 'Token 配额 $quota' : '';
    final agentsText = maxAgents != null && '$maxAgents' != 'null'
        ? '最多 $maxAgents 个专家'
        : '';

    final meta = [
      if (fails > 0) '连续失败 $fails 次',
      if (permList.isNotEmpty) '额外权限 ${permList.join('/')}',
    ].join(' · ');
    final quotaLine = [
      if (quotaText.isNotEmpty) quotaText,
      if (agentsText.isNotEmpty) agentsText,
    ].join(' · ');

    return OctopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName.isEmpty ? username : displayName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: disabled ? c.textTertiary : c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@$username${email.isEmpty ? '' : ' · $email'}',
                      style: TextStyle(fontSize: 10, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tag(
                text: switch (role) {
                  'admin' => '管理员',
                  'user' => '普通用户',
                  '' => '未知角色',
                  _ => role,
                },
                color: role == 'admin' ? c.brand : c.textTertiary,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              _StatusChip(
                text: disabled ? '已禁用' : '正常',
                color: disabled ? c.danger : c.success,
              ),
              const SizedBox(width: 6),
              if (locked) ...[
                _StatusChip(text: '登录锁定', color: c.danger),
                const SizedBox(width: 6),
              ],
              if (mfa) ...[
                _StatusChip(text: 'MFA', color: c.success),
                const SizedBox(width: 6),
              ],
              if (directory) ...[
                _StatusChip(text: '目录账号', color: c.textTertiary),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '上次登录 ${fmtTime(_asInt(user['last_login_at']))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: c.textTertiary),
                  ),
                ),
              ),
            ],
          ),
          if (fails > 0 || permList.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              meta,
              style: TextStyle(
                fontSize: 10,
                height: 15 / 10,
                color: c.textTertiary,
              ),
            ),
          ],
          if (quotaLine.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              quotaLine,
              style: TextStyle(fontSize: 10, color: c.textTertiary),
            ),
          ],
        ],
      ),
    );
  }

  static bool _asBool(dynamic value) => value == true || value == 'true';

  static int _asInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 9, color: color),
      ),
    );
  }
}
