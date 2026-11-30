import 'dart:convert';

import 'models.dart';

/// 本体 JSON → App 模型的翻译层。
///
/// 字段名全部来自实际源码：
///   GET /api/agents                        agents.py::_row_dict
///   GET /api/agents/{id}/threads           chat/history.py::list_threads
///   GET /api/agents/{id}/threads/{t}/history  chat/history.py::get_thread_history
///
/// 原则：字段缺失一律给安全默认值，绝不抛异常——宁可少显示也不要白屏。
class ApiParse {
  ApiParse._();

  /// GET /api/agents/tree 的一个节点；children 递归。
  static const int defaultColor = 0xFF7C6CFF;

  /// 手机端只保留最近几天的会话；活动中的会话不受时间限制。
  static const int _visibleThreadDays = 3;

  // ── agents → Expert ──────────────────────────────────

  static List<Expert> agents(String? json) {
    final arr = _asArray(json);
    if (arr == null) return const [];
    final out = <Expert>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o != null) out.add(_agentToExpert(o));
    }
    return out;
  }

  static Expert _agentToExpert(Map<String, dynamic> o) {
    final rawState = _optString(o, 'state');
    final state = rawState.isBlank ? 'unknown' : rawState;
    final rawRole = _optString(o, 'role').realText().trim();
    final isRoot = _optBoolean(o, 'is_root') || rawRole == 'root';
    return Expert(
      id: _ifBlank(_optString(o, 'agent_id'), _optString(o, 'id')),
      name: _ifBlank(_optString(o, 'name'), 'Agent'),
      role: switch (state) {
        'running' => '在跑',
        'stopped' => '已停止',
        'error' || 'failed' => '出错',
        _ => '待命',
      },
      description: _descriptionOf(o),
      enabledTools: _idList(o, 'skill_package_ids'),
      online: state == 'running',
      color: _parseColor(_optString(o, 'color')),
      // agents.py:224 返回 icon_name；agents.py:225 返回 icon_url。
      iconName: _optString(o, 'icon_name').realText().ifBlankNull,
      iconUrl: _optString(o, 'icon_url').realText().ifBlankNull,
      createdByAgentId: _optString(o, 'created_by_agent_id').realText().trim(),
      isRoot: isRoot,
      // role 字段为 "root"/"worker"；老后端没有时按 is_root 推断。
      hierarchyRole: rawRole == 'root'
          ? 'root'
          : rawRole == 'worker'
          ? 'worker'
          : isRoot
          ? 'root'
          : 'worker',
      parentAgentId: _strOrNull(o, 'parent_agent_id'),
      domain: _strOrNull(o, 'domain'),
      archivedAt: _epochMillis(_optLong(o, 'archived_at')),
    );
  }

  static String _descriptionOf(Map<String, dynamic> o) {
    final description = _optString(o, 'description').realText();
    if (!description.isBlank) return description;
    return _takeFirst(_optString(o, 'welcome_message').realText(), 80);
  }

  // ── 根—worker 树 / 领域模板 ──────────────────────────

  static AgentTree agentTree(String? json) {
    final o = _asObject(json);
    if (o == null) return const AgentTree();

    List<AgentTreeNode> nodes(String key) {
      final arr = _asList(o[key]);
      if (arr == null) return const [];
      final out = <AgentTreeNode>[];
      for (var i = 0; i < arr.length; i++) {
        final node = _asMap(arr[i]);
        if (node != null) out.add(_agentTreeNode(node));
      }
      return out;
    }

    return AgentTree(roots: nodes('roots'), orphans: nodes('orphans'));
  }

  static AgentTreeNode _agentTreeNode(Map<String, dynamic> o) {
    final childrenArr = _asList(o['children']);
    final children = <AgentTreeNode>[];
    if (childrenArr != null) {
      for (var i = 0; i < childrenArr.length; i++) {
        final child = _asMap(childrenArr[i]);
        if (child != null) children.add(_agentTreeNode(child));
      }
    }
    return AgentTreeNode(
      agentId: _ifBlank(_optString(o, 'agent_id'), _optString(o, 'id')),
      name: _ifBlank(_optString(o, 'name'), 'Agent'),
      description: _optString(o, 'description').realText(),
      role: _ifBlank(_optString(o, 'role').realText(), 'worker'),
      parentAgentId: _strOrNull(o, 'parent_agent_id'),
      domain: _strOrNull(o, 'domain'),
      archivedAt: _epochMillis(_optLong(o, 'archived_at')),
      state: _optString(o, 'state'),
      enabled: _optBoolean(o, 'enabled', true),
      iconName: _optString(o, 'icon_name').realText().ifBlankNull,
      iconUrl: _optString(o, 'icon_url').realText().ifBlankNull,
      color: _parseColor(_optString(o, 'color')),
      templateName: _strOrNull(o, 'template_name'),
      children: children,
    );
  }

  /// GET /api/workers/templates 的一项。
  static List<WorkerTemplateItem> workerTemplates(String? json) {
    final root = _asObject(json);
    final arr = _asList(root?['items']) ?? _asArray(json);
    if (arr == null) return const [];
    final out = <WorkerTemplateItem>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      final id = _optString(o, 'id').realText().trim();
      if (id.isBlank) continue;
      out.add(
        WorkerTemplateItem(
          id: id,
          labelZh: _optString(o, 'label_zh').realText().trim(),
          labelEn: _optString(o, 'label_en').realText().trim(),
          domain: _optString(o, 'domain').realText().trim(),
          descriptionZh: _optString(o, 'description_zh').realText().trim(),
          descriptionEn: _optString(o, 'description_en').realText().trim(),
          rolePrompt: _optString(o, 'role_prompt').realText().trim(),
          defaultTools: _jsonStringList(_asList(o['default_tools'])),
          memorySchema: _jsonTextValue(o['memory_schema']),
          cronTemplates: _jsonStringList(_asList(o['cron_templates'])),
          permissions: _jsonTextValue(o['permissions']),
        ),
      );
    }
    return out;
  }

  // ── threads → OctopTask ──────────────────────────────

  /// 线程列表里服务端当前绑定的那条（dashboard session）；优先带消息的。
  static String? activeThreadId(String? json) {
    final arr = _asArray(json);
    if (arr == null) return null;
    String? fallback;
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      if (!_optBoolean(o, 'is_active')) continue;
      final id = _optString(o, 'thread_id');
      if (id.isBlank) continue;
      if (_optBoolean(o, 'has_messages')) return id;
      fallback ??= id;
    }
    return fallback;
  }

  static List<OctopTask> threads(String? json, String agentId) {
    final arr = _asArray(json);
    if (arr == null) return const [];
    final now = DateTime.now().millisecondsSinceEpoch;
    final cutoff = now - _visibleThreadDays * 86400000;
    final out = <OctopTask>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      // 已归档会话不展示。
      if (_optBoolean(o, 'archived')) continue;
      final active =
          _optBoolean(o, 'is_active') ||
          _optBoolean(o, 'turn_active') ||
          _optBoolean(o, 'awaiting_user');
      final last =
          _epochMillis(_optLong(o, 'last_active')) ??
          _epochMillis(_optLong(o, 'created_at')) ??
          now;
      // 非活动会话只保留近 3 天。
      if (!active && last < cutoff) continue;
      out.add(_threadToTask(o, agentId));
    }
    // 待确认优先，其次按更新时间倒序；等价于 Kotlin 的稳定排序。
    final indexed = <(int, OctopTask)>[
      for (var i = 0; i < out.length; i++) (i, out[i]),
    ];
    indexed.sort((a, b) {
      final aWait = a.$2.status == TaskStatus.waitingApproval;
      final bWait = b.$2.status == TaskStatus.waitingApproval;
      if (aWait != bWait) return aWait ? -1 : 1;
      final byTime = b.$2.updatedAtMillis.compareTo(a.$2.updatedAtMillis);
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  static OctopTask _threadToTask(Map<String, dynamic> o, String agentId) {
    final awaiting = _optBoolean(o, 'awaiting_user');
    final turnActive = _optBoolean(o, 'turn_active');
    final hasMessages = _optBoolean(o, 'has_messages');
    final unread = _optInt(o, 'unread_count');

    final status = awaiting
        ? TaskStatus.waitingApproval
        : turnActive
        ? TaskStatus.running
        : hasMessages
        ? TaskStatus.done
        : TaskStatus.queued;

    final bits = <String>[];
    if (awaiting) bits.add('等你确认');
    if (turnActive) bits.add('生成中');
    if (unread > 0) bits.add('$unread 条未读');
    if (_optBoolean(o, 'pinned')) bits.add('已置顶');

    return OctopTask(
      id: _optString(o, 'thread_id'),
      title: _ifBlank(_optString(o, 'title'), '未命名会话'),
      summary: bits.join(' · '),
      status: status,
      progress: turnActive ? 0.5 : 0.0,
      expertId: agentId,
      updatedAtMillis:
          _epochMillis(_optLong(o, 'last_active')) ??
          _epochMillis(_optLong(o, 'created_at')) ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  // ── history → 对话消息 ───────────────────────────────

  /// 历史消息按 content blocks 还原：正文、思考、工具调用都保留。
  static List<RemoteMessage> history(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final messages = _asList(root['messages']);
    if (messages == null) return const [];
    final out = <RemoteMessage>[];
    for (var i = 0; i < messages.length; i++) {
      final m = _asMap(messages[i]);
      if (m == null) continue;
      final fromUser = _optString(m, 'role') == 'user';
      final text = StringBuffer();
      final thinking = StringBuffer();
      final tools = <RemoteTool>[];
      final content = m['content'];
      // content 可能是纯字符串，也可能是 content blocks 数组。
      if (content is List) {
        for (var j = 0; j < content.length; j++) {
          final b = _asMap(content[j]);
          if (b == null) continue;
          switch (_optString(b, 'type')) {
            case 'text':
              text.write(_optString(b, 'text'));
              break;
            case 'thinking':
            case 'reasoning':
              final part = _optString(b, 'text');
              thinking.write(part.isBlank ? _optString(b, 'thinking') : part);
              break;
            case 'tool_use':
            case 'tool_call':
              final name = _ifBlank(
                _optString(b, 'name'),
                _optString(b, 'tool'),
              );
              final input = b['input'];
              tools.add(
                RemoteTool(
                  name: name,
                  detail: input == null ? null : _jsonText(input),
                ),
              );
              break;
            case 'tool_result':
              final name = _ifBlank(
                _optString(b, 'name'),
                _optString(b, 'tool'),
              );
              final outputValue = b['output'];
              var output = outputValue == null ? null : _jsonText(outputValue);
              if (output == null) {
                final contentText = _optString(b, 'content');
                if (!contentText.isBlank) output = contentText;
              }
              var idx = -1;
              for (var k = tools.length - 1; k >= 0; k--) {
                if (tools[k].name == name && tools[k].detail == null) {
                  idx = k;
                  break;
                }
              }
              if (idx >= 0) {
                tools[idx] = RemoteTool(name: tools[idx].name, detail: output);
              } else if (!name.isBlank) {
                tools.add(RemoteTool(name: name, detail: output));
              }
              break;
            default:
              break;
          }
        }
      } else if (content is String) {
        text.write(content);
      } else if (content is Map) {
        final block = _asMap(content);
        if (block != null) text.write(_optString(block, 'text'));
      }
      final body = text.toString().trim();
      final think = thinking.toString().trim();
      final thinkOrNull = think.isBlank ? null : think;
      if (body.isBlank && thinkOrNull == null && tools.isEmpty) continue;
      out.add(
        RemoteMessage(
          fromUser: fromUser,
          text: body,
          thinking: thinkOrNull,
          tools: tools,
        ),
      );
    }

    // 服务端按“模型步”落消息：连续的非用户消息只有一侧无正文时才并成一条。
    final merged = <RemoteMessage>[];
    for (final m in out) {
      final last = merged.isEmpty ? null : merged.last;
      if (!m.fromUser &&
          last != null &&
          !last.fromUser &&
          (last.text.isBlank || m.text.isBlank)) {
        final textParts = [last.text, m.text].where((s) => !s.isBlank).toList();
        final thinkParts = [
          last.thinking,
          m.thinking,
        ].whereType<String>().where((s) => !s.isBlank).toList();
        final thinkJoined = thinkParts.join('\n');
        merged[merged.length - 1] = RemoteMessage(
          fromUser: false,
          text: textParts.join('\n\n'),
          thinking: thinkJoined.isBlank ? null : thinkJoined,
          tools: [...last.tools, ...m.tools],
        );
      } else {
        merged.add(m);
      }
    }
    return merged;
  }

  // ── relations → 「关于你」 ───────────────────────────

  static List<RelationItem> relations(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final items = _asList(root['items']);
    if (items == null) return const [];
    final out = <RelationItem>[];
    for (var i = 0; i < items.length; i++) {
      final o = _asMap(items[i]);
      if (o == null) continue;
      final person = _optString(o, 'person').trim();
      if (person.isBlank) continue;
      out.add(RelationItem(person, _optString(o, 'relation').trim()));
    }
    return out;
  }

  // ── 日程 → 「任务」页 ────────────────────────────────

  static List<AgendaItem> agenda(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final items = _asList(root['items']);
    if (items == null) return const [];
    final out = <AgendaItem>[];
    for (var i = 0; i < items.length; i++) {
      final o = _asMap(items[i]);
      if (o == null) continue;
      final id = _optString(o, 'id').trim();
      final title = _optString(o, 'title').trim();
      if (id.isBlank || title.isBlank) continue;
      out.add(
        AgendaItem(
          id: id,
          title: title,
          note: _optString(o, 'note'),
          dueAt: _optLong(o, 'due_at'),
          remindAt: _optLong(o, 'remind_at'),
          done: _optBoolean(o, 'done'),
          assignedBy: _optString(o, 'assigned_by'),
          createdAt: _optLong(o, 'created_at'),
        ),
      );
    }
    return out;
  }

  // ── tickets → 「活」页 ────────────────────────────────

  static TicketItem? _ticketItem(Map<String, dynamic> o) {
    final id = _ifBlank(_optString(o, 'ticketId'), _optString(o, 'ticket_id'));
    if (id.isBlank) return null;
    final updatedCamel = _optLong(o, 'updatedAt');
    final updated =
        (updatedCamel > 0 ? updatedCamel : _optLong(o, 'updated_at')) * 1000;
    final endedCamel = _optLong(o, 'endedAt');
    final ended = endedCamel > 0 ? endedCamel : _optLong(o, 'ended_at');
    return TicketItem(
      id: id,
      title: _ifBlank(_optString(o, 'title'), '未命名任务'),
      stage: _optString(o, 'stage'),
      goal: _optString(o, 'goal'),
      latestReport:
          _strOrNull(o, 'latestReport') ?? _strOrNull(o, 'latest_report'),
      updatedAt: updated,
      threadId: _strOrNull(o, 'threadId') ?? _strOrNull(o, 'thread_id'),
      assigneeId: _strOrNull(o, 'assigneeId') ?? _strOrNull(o, 'assignee_id'),
      openAttention:
          _optBoolean(o, 'openAttention', false) ||
          _optBoolean(o, 'open_attention', false),
      attentionReason:
          _strOrNull(o, 'attentionReason') ?? _strOrNull(o, 'attention_reason'),
      deliveryFailed:
          _optBoolean(o, 'deliveryFailed', false) ||
          _optBoolean(o, 'delivery_failed', false),
      reviewStatus:
          _strOrNull(o, 'reviewStatus') ?? _strOrNull(o, 'review_status'),
      endedReason:
          _strOrNull(o, 'endedReason') ?? _strOrNull(o, 'ended_reason'),
      endedAt: ended > 0 ? ended * 1000 : null,
    );
  }

  static List<TicketItem> tickets(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final items = _asList(root['items']);
    if (items == null) return const [];
    final out = <TicketItem>[];
    for (var i = 0; i < items.length; i++) {
      final o = _asMap(items[i]);
      if (o == null) continue;
      final item = _ticketItem(o);
      if (item != null) out.add(item);
    }
    return out;
  }

  static TicketItem? ticket(String? json) {
    final root = _asObject(json);
    return root == null ? null : _ticketItem(root);
  }

  static List<TicketEventItem> ticketEvents(String? json) {
    final arr = _asArray(json);
    if (arr == null) return const [];
    final out = <TicketEventItem>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      out.add(
        TicketEventItem(
          id: _optLong(o, 'id'),
          kind: _optString(o, 'kind'),
          summary: _optString(o, 'summary'),
          actor: _optString(o, 'actor'),
          at: _optLong(o, 'at') * 1000,
        ),
      );
    }
    return out;
  }

  static List<TicketAssignmentItem> ticketAssignments(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final items = _asList(root['items']);
    if (items == null) return const [];
    final out = <TicketAssignmentItem>[];
    for (var i = 0; i < items.length; i++) {
      final o = _asMap(items[i]);
      if (o == null) continue;
      final id = _ifBlank(
        _optString(o, 'assignmentId'),
        _optString(o, 'assignment_id'),
      );
      if (id.isBlank) continue;
      out.add(
        TicketAssignmentItem(
          id: id,
          executorAgentId: _ifBlank(
            _optString(o, 'executorAgentId'),
            _optString(o, 'executor_agent_id'),
          ),
          status: _optString(o, 'status'),
          report: _strOrNull(o, 'report'),
          sessionKey: _ifBlank(
            _optString(o, 'sessionKey'),
            _optString(o, 'session_key'),
          ),
        ),
      );
    }
    return out;
  }

  /// history 里是否还在流式 / 还在等审批。
  static ({bool turnActive, bool hitlPending}) historyFlags(String? json) {
    final root = _asObject(json);
    if (root == null) {
      return (turnActive: false, hitlPending: false);
    }
    return (
      turnActive: _optBoolean(root, 'turn_active'),
      hitlPending: root['hitl_pending'] != null,
    );
  }

  /// content 可能是纯字符串，也可能是 content blocks 数组。
  // ignore: unused_element
  static String _flattenContent(Object? content) {
    if (content == null) return '';
    if (content is String) return content;
    if (content is List) {
      final sb = StringBuffer();
      for (var i = 0; i < content.length; i++) {
        final block = _asMap(content[i]);
        if (block == null) continue;
        final type = _optString(block, 'type');
        if (type == 'text') {
          sb.write(_optString(block, 'text'));
        } else if (type == 'tool_use') {
          sb.write('· ${_optString(block, 'name')}\n');
        }
        // tool_result 与其余块不展示。
      }
      return sb.toString();
    }
    if (content is Map) {
      final block = _asMap(content);
      return block == null ? '' : _optString(block, 'text');
    }
    return '';
  }

  // ── hitl_pending → 审批卡 ────────────────────────────

  static Approval? hitlPending(String? json) {
    final root = _asObject(json);
    if (root == null) return null;
    final pending = _asMap(root['hitl_pending']);
    if (pending == null) return null;
    final actions = _asList(pending['action_requests']);
    if (actions == null || actions.isEmpty) return null;

    final first = _asMap(actions[0]);
    if (first == null) return null;
    final toolName = _optString(first, 'name');
    final desc = _optString(first, 'description');
    final argsValue = first['args'];
    final argsText = argsValue == null ? '' : _jsonText(argsValue).trim();

    // 有描述用描述；否则用“工具名 + 参数”兜底。
    var action = desc.isBlank
        ? (argsText.isNotBlank && argsText != '{}'
              ? '$toolName $argsText'
              : toolName)
        : desc;
    if (action.isBlank) action = '需要你确认一步操作';

    final more = actions.length > 1 ? '还有 ${actions.length - 1} 项排队' : '';
    final reasonParts = <String>[
      if (!toolName.isBlank) '工具 $toolName',
      if (!more.isBlank) more,
    ];

    // review_configs[].allowed_decisions 决定按钮能有哪些，猜错会被服务端 400 挡回。
    final allowed = <String>{};
    final configs = _asList(pending['review_configs']);
    if (configs != null) {
      for (var i = 0; i < configs.length; i++) {
        final cfg = _asMap(configs[i]);
        if (cfg == null) continue;
        final arr = _asList(cfg['allowed_decisions']);
        if (arr == null) continue;
        for (var j = 0; j < arr.length; j++) {
          final decision = _jsonTextValue(arr[j]);
          if (!decision.isBlank) allowed.add(decision);
        }
      }
    }

    return Approval(
      id: _optString(pending, 'pending_id'),
      action: action,
      reason: reasonParts.join(' · '),
      risk: _riskOf(toolName),
      allowed: allowed.isEmpty ? const ['approve', 'reject'] : allowed.toList(),
      actionCount: actions.length,
    );
  }

  /// 工具名 → 风险等级。宁可报高，不报低。
  static RiskLevel _riskOf(String tool) {
    if (tool.contains('sms') ||
        tool.contains('call') ||
        tool.contains('phone')) {
      return RiskLevel.high;
    }
    if (tool.contains('delete') ||
        tool.contains('write') ||
        tool.contains('shell')) {
      return RiskLevel.high;
    }
    if (tool.contains('read') ||
        tool.contains('search') ||
        tool.contains('list')) {
      return RiskLevel.low;
    }
    return RiskLevel.medium;
  }

  // ── knowledge bases → LibraryItem ────────────────────

  static List<LibraryItem> library(String? json) {
    final arr = _asArray(json);
    if (arr == null) return const [];
    final out = <LibraryItem>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      final name = _ifBlank(_optString(o, 'name'), '未命名知识库');
      final desc = _optString(o, 'description').trim();
      final docs = _optInt(o, 'doc_count');
      out.add(
        LibraryItem(
          id: _ifBlank(_optString(o, 'id'), _optString(o, 'knowledge_base_id')),
          title: name,
          snippet: desc.isBlank ? '$docs 篇文档' : '$desc（$docs 篇）',
          kind: LibraryKind.knowledge,
          updatedAtMillis: _epochMillis(_optLong(o, 'updated_at')) ?? 0,
        ),
      );
    }
    // 按更新时间倒序，同时间保持原顺序。
    final indexed = <(int, LibraryItem)>[
      for (var i = 0; i < out.length; i++) (i, out[i]),
    ];
    indexed.sort((a, b) {
      final byTime = b.$2.updatedAtMillis.compareTo(a.$2.updatedAtMillis);
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  // ── cron jobs → ScheduleItem ─────────────────────────

  static List<ScheduleItem> schedules(
    String? json, {
    String fallbackAgentId = '',
  }) {
    final arr = _asArray(json);
    if (arr == null) return const [];
    final out = <ScheduleItem>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      final trigger = _optString(o, 'trigger');
      final status = _optString(o, 'last_status');
      out.add(
        ScheduleItem(
          id: _optString(o, 'id'),
          name: _ifBlank(_optString(o, 'name'), '未命名任务'),
          cron: _ifBlank(trigger, '未设置'),
          kind: trigger.startsWith('cron:') || trigger.startsWith('interval:')
              ? ScheduleKind.cron
              : ScheduleKind.once,
          enabled: _optBoolean(o, 'enabled'),
          nextRunLabel: status.isBlank || status == 'null' ? '' : '上次 $status',
          taskPrompt: _optString(o, 'prompt'),
          agentId: _ifBlank(_optString(o, 'agent_id'), fallbackAgentId),
          createdAt: _optLong(o, 'created_at'),
        ),
      );
    }
    return out;
  }

  // ── 专家详情：agent 本体 ──────────────────────────────

  static ExpertDetail? expertDetail(String? json) {
    final o = _asObject(json);
    if (o == null) return null;
    if (_optString(o, 'agent_id').isBlank && _optString(o, 'name').isBlank) {
      return null;
    }
    return ExpertDetail(
      id: _optString(o, 'agent_id'),
      name: _ifBlank(_optString(o, 'name'), _optString(o, 'agent_id')),
      description: _optString(o, 'description'),
      persona: _optString(o, 'persona_mbti'),
      model: _optString(o, 'default_model'),
      state: _optString(o, 'state'),
      visibility: _optString(o, 'visibility'),
      welcome: _optString(o, 'welcome_message'),
      iconUrl: _optString(o, 'icon_url'),
      knowledgeBaseIds: _idList(o, 'knowledge_base_ids'),
      skillPackageIds: _idList(o, 'skill_package_ids'),
      mcpServers: _idList(o, 'mcp_servers'),
    );
  }

  /// GET /api/agents/{id}/memory/stats/counts
  static MemoryStat memoryStat(String? json) {
    final o = _asObject(json);
    if (o == null) return const MemoryStat();
    return MemoryStat(
      rawEvents: _optInt(o, 'raw_events'),
      atoms: _optInt(o, 'atoms'),
      entities: _optInt(o, 'entities'),
      episodes: _optInt(o, 'episodes'),
      pending: _optInt(o, 'candidates_pending'),
      atomsDelta7d: _optInt(o, 'atoms_delta_7d'),
    );
  }

  // ── 根记忆：terminal 卡片 / 待确认提升 ────────────────

  /// `terminal_*` 五张卡片共用 `{items:[...]}`。
  static List<TerminalMemoryItem> terminalItems(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final arr = _asList(root['items']);
    if (arr == null) return const [];
    final out = <TerminalMemoryItem>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      final assertion = _optString(o, 'assertion').realText().trim();
      final canonical = _optString(o, 'canonical_name').realText().trim();
      final summary = _optString(o, 'summary').realText().trim();
      final kind = _optString(o, 'kind').realText().trim();
      final entityType = _optString(o, 'entity_type').realText().trim();
      final atomCount = _optInt(o, 'atom_count', 0);
      final importance = _optString(o, 'importance').realText().trim();
      final emotion = _optString(o, 'emotion').realText().trim();
      final intensity = _optInt(o, 'intensity', 0);
      final topics = _jsonStringList(_asList(o['topics']));
      final quote = _optString(o, 'verbatim_quote').realText().trim();
      var occurred = _optString(o, 'occurred_at').realText().trim();
      if (occurred.isBlank) {
        occurred = _optString(o, 'created_at').realText().trim();
      }
      var id = _optString(o, 'id').realText().trim();
      if (id.isBlank) id = 'item-$i';

      final isEntity = !canonical.isBlank;
      final isEpisode = !isEntity && assertion.isBlank && !summary.isBlank;
      final title = isEntity
          ? canonical
          : isEpisode
          ? summary
          : _kindLabel(kind);
      final body = !assertion.isBlank
          ? assertion
          : isEntity
          ? [
              entityType,
              if (atomCount > 0) '$atomCount 条' else '',
            ].where((s) => !s.isBlank).join(' · ')
          : isEpisode
          ? (quote.isBlank ? topics.join(' · ') : quote)
          : '';
      if (title.isBlank && body.isBlank) continue;

      final metaParts = <String>[];
      if (!importance.isBlank) {
        metaParts.add(_importanceLabel(importance));
      }
      if (!emotion.isBlank) {
        metaParts.add(
          _emotionLabel(emotion) + (intensity > 0 ? ' · $intensity' : ''),
        );
      }
      final day = _shortDate(occurred);
      if (!day.isBlank) metaParts.add(day);
      final metaJoined = metaParts.join(' · ');

      out.add(
        TerminalMemoryItem(
          id: id,
          title: title,
          body: body,
          meta: metaJoined.isBlank ? null : metaJoined,
          kind: kind,
        ),
      );
    }
    return out;
  }

  /// 把 portrait 里的 `[[实体|显示]]` 链接到实体 id。
  static HumanPortrait linkPortrait(
    HumanPortrait portrait,
    List<TerminalMemoryItem> entities,
  ) {
    if (!portrait.text.contains('[[')) return portrait;
    final byName = <String, TerminalMemoryItem>{
      for (final entity in entities) entity.title.trim(): entity,
    };
    final regex = RegExp(r'\[\[([^\]]+)\]\]');
    final segments = <PortraitSegment>[];
    final plain = StringBuffer();
    var cursor = 0;
    for (final match in regex.allMatches(portrait.text)) {
      final before = portrait.text.substring(cursor, match.start);
      if (before.isNotEmpty) {
        plain.write(before);
        segments.add(PortraitSegment(text: before));
      }
      final raw = match.group(1) ?? '';
      final bar = raw.indexOf('|');
      final label = (bar >= 0 ? raw.substring(0, bar) : raw).trim();
      final displayRaw = (bar >= 0 ? raw.substring(bar + 1) : label).trim();
      final display = displayRaw.isBlank ? label : displayRaw;
      final entity = byName[label];
      plain.write(display);
      segments.add(
        entity == null
            ? PortraitSegment(text: display)
            : PortraitSegment(text: display, entityId: entity.id),
      );
      cursor = match.end;
    }
    final tail = portrait.text.substring(cursor);
    if (tail.isNotEmpty) {
      plain.write(tail);
      segments.add(PortraitSegment(text: tail));
    }
    // 相邻的普通文本片段合并，减少段落碎块。
    final merged = <PortraitSegment>[];
    for (final segment in segments) {
      final last = merged.isEmpty ? null : merged.last;
      if (segment.entityId == null && last != null && last.entityId == null) {
        merged[merged.length - 1] = PortraitSegment(
          text: last.text + segment.text,
          entityType: last.entityType,
        );
      } else {
        merged.add(segment);
      }
    }
    return portrait.copyWith(text: plain.toString(), segments: merged);
  }

  static HumanPortrait? humanPortrait(String? json) {
    final root = _asObject(json);
    if (root == null) return null;
    final text = _optString(root, 'text').realText().trim();
    if (text.isBlank) return null;
    // 老 USER.md 里是 Agent 人设模板，不是主人画像；忽略后回退到真正的画像。
    if (text.contains('关于我（Agent）') || text.contains('行为准则')) {
      return null;
    }
    final segments = <PortraitSegment>[];
    final arr = _asList(root['segments']);
    if (arr != null) {
      for (var i = 0; i < arr.length; i++) {
        final o = _asMap(arr[i]);
        if (o == null) continue;
        final part = _optString(o, 'text').realText();
        if (part.isBlank) continue;
        final entityId = _optString(o, 'entity_id').realText().trim();
        segments.add(
          PortraitSegment(
            text: part,
            entityId: entityId.isBlank ? null : entityId,
            entityType: _optString(o, 'entity_type').realText(),
          ),
        );
      }
    }
    if (segments.isEmpty) segments.add(PortraitSegment(text: text));
    return HumanPortrait(
      text: text,
      source: _ifBlank(
        _optString(root, 'source').realText(),
        'memory_bootstrap',
      ),
      exists: _optBoolean(root, 'exists', false),
      segments: segments,
    );
  }

  static EntityProfile? entityProfile(String? json) {
    final root = _asObject(json);
    if (root == null) return null;
    var id = _optString(root, 'id').realText();
    if (id.isBlank) id = _optString(root, 'entity_id').realText();
    var name = _optString(root, 'canonical_name').realText();
    if (name.isBlank) name = _optString(root, 'name').realText();
    if (id.isBlank || name.isBlank) return null;
    final aliases = _jsonStringList(_asList(root['aliases']));
    final page = _asMap(root['page']);
    final headline = page == null
        ? ''
        : _optString(page, 'headline').realText();
    var summary = '';
    if (page != null) {
      final markdown = _optString(page, 'summary_markdown').realText();
      summary = markdown.isBlank
          ? _optString(page, 'summary').realText()
          : markdown;
    }
    return EntityProfile(
      id: id,
      name: name,
      type: _optString(root, 'entity_type').realText(),
      aliases: aliases,
      atomCount: _optInt(root, 'atom_count', 0),
      headline: headline,
      summary: summary,
    );
  }

  static List<EntityFact> entityFacts(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final arr = _asList(root['items']);
    if (arr == null) return const [];
    final out = <EntityFact>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      final text = _optString(o, 'assertion').realText().trim();
      if (text.isBlank) continue;
      out.add(
        EntityFact(
          text: text,
          kind: _optString(o, 'kind').realText(),
          importance: _optString(o, 'importance').realText(),
        ),
      );
    }
    return out;
  }

  static List<MemoryPromotionItem> memoryPromotions(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final arr = _asList(root['items']) ?? _asList(root['promotions']);
    if (arr == null) return const [];
    final out = <MemoryPromotionItem>[];
    for (var i = 0; i < arr.length; i++) {
      final o = _asMap(arr[i]);
      if (o == null) continue;
      var id = _optString(o, 'promotionId').realText().trim();
      if (id.isBlank) {
        id = _optString(o, 'promotion_id').realText().trim();
      }
      if (id.isBlank) continue;
      final text = _optString(o, 'text').realText().trim();
      if (text.isBlank) continue;
      var workerAgentId = _optString(o, 'workerAgentId').realText().trim();
      if (workerAgentId.isBlank) {
        workerAgentId = _optString(o, 'worker_agent_id').realText().trim();
      }
      var ticketId = _optString(o, 'ticketId').realText().trim();
      if (ticketId.isBlank) {
        ticketId = _optString(o, 'ticket_id').realText().trim();
      }
      out.add(
        MemoryPromotionItem(
          id: id,
          text: text,
          kind: _optString(o, 'kind').realText().trim(),
          importance: _optString(o, 'importance').realText().trim(),
          workerAgentId: workerAgentId.isBlank ? null : workerAgentId,
          ticketId: ticketId.isBlank ? null : ticketId,
        ),
      );
    }
    return out;
  }

  static String _kindLabel(String kind) {
    return switch (kind.toLowerCase()) {
      'preference' => '你的偏好',
      'fact' => '你告诉我的',
      'decision' => '你的决定',
      'task' => '正在做的事',
      _ => '记下的事',
    };
  }

  static String _importanceLabel(String raw) {
    return switch (raw.toLowerCase()) {
      'high' => '重要',
      'medium' => '一般',
      'low' => '随口一提',
      _ => raw,
    };
  }

  static String _emotionLabel(String raw) {
    return switch (raw.toLowerCase()) {
      'happy' => '开心',
      'sad' => '低落',
      'angry' => '生气',
      'anxious' => '焦虑',
      'tired' => '疲惫',
      'neutral' => '平静',
      _ => raw,
    };
  }

  static List<String> _jsonStringList(List<dynamic>? arr) {
    if (arr == null) return const [];
    final out = <String>[];
    for (var i = 0; i < arr.length; i++) {
      final s = _jsonTextValue(arr[i]);
      if (!s.isBlank && s != 'null') out.add(s);
    }
    return out;
  }

  static String _shortDate(String raw) {
    if (raw.isBlank) return '';
    if (RegExp(r'^[0-9]+$').hasMatch(raw)) {
      final n = _toLongOrNull(raw);
      if (n == null) return '';
      // 小于 1e11 的按秒处理，其余按毫秒。
      final ms = n < 100000000000 ? n * 1000 : n;
      try {
        final date = DateTime.fromMillisecondsSinceEpoch(ms);
        return '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
      } catch (_) {
        return '';
      }
    }
    return _takeFirst(raw, 10);
  }

  /// GET /api/agents/{id}/status → (state, 通道名, 定时任务名)
  static ({String state, List<String> channels, List<String> cronJobs})
  agentRuntime(String? json) {
    final o = _asObject(json);
    if (o == null) {
      return (state: '', channels: const [], cronJobs: const []);
    }
    final channels = <String>[];
    final channelsArr = _asList(o['channels']);
    if (channelsArr != null) {
      for (var i = 0; i < channelsArr.length; i++) {
        final c = _asMap(channelsArr[i]);
        if (c == null) continue;
        final n = _ifBlank(_optString(c, 'name'), _optString(c, 'kind'));
        if (!n.isBlank) channels.add(n);
      }
    }
    final crons = <String>[];
    final cronsArr = _asList(o['cron_jobs']);
    if (cronsArr != null) {
      for (var i = 0; i < cronsArr.length; i++) {
        final c = _asMap(cronsArr[i]);
        if (c == null) continue;
        final n = _ifBlank(
          _optString(c, 'name'),
          _takeFirst(_optString(c, 'prompt'), 18),
        );
        if (!n.isBlank) crons.add(n);
      }
    }
    return (state: _optString(o, 'state'), channels: channels, cronJobs: crons);
  }

  /// GET /api/agents/{id}/tool-settings → 已启用工具名
  static List<String> enabledTools(String? json) {
    final root = _asObject(json);
    if (root == null) return const [];
    final arr = _asList(root['tools']);
    if (arr == null) return const [];
    final out = <String>[];
    for (var i = 0; i < arr.length; i++) {
      final t = _asMap(arr[i]);
      if (t == null) continue;
      if (!_optBoolean(t, 'enabled')) continue;
      final name = _ifBlank(_optString(t, 'label'), _optString(t, 'name'));
      if (!name.isBlank) out.add(name);
    }
    return out;
  }

  /// GET /api/agents/{id}/memory/strong 或 /memory/user → {exists, content}
  static String docContent(String? json) {
    final o = _asObject(json);
    if (o == null) return '';
    return _optBoolean(o, 'exists') ? _optString(o, 'content') : '';
  }

  // ── 小工具 ───────────────────────────────────────────

  static Object? _decode(String? json) {
    if (json == null || json.trim().isEmpty) return null;
    try {
      return jsonDecode(json);
    } catch (_) {
      return null;
    }
  }

  static List<dynamic>? _asArray(String? json) {
    final decoded = _decode(json);
    return decoded is List ? decoded : null;
  }

  static Map<String, dynamic>? _asObject(String? json) {
    final decoded = _decode(json);
    return _asMap(decoded);
  }

  static List<dynamic>? _asList(Object? value) {
    return value is List ? value : null;
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  /// 复刻 org.json 的 optString：缺字段返回空串，JSON null / 字面 "null" 折成空串。
  static String _optString(Map<String, dynamic> o, String key) {
    if (!o.containsKey(key)) return '';
    final value = o[key];
    if (value == null) return '';
    final s = _jsonText(value);
    return s == 'null' ? '' : s;
  }

  static String _jsonText(Object value) {
    if (value is String) return value;
    if (value is Map || value is List) {
      try {
        return jsonEncode(value);
      } catch (_) {
        return value.toString();
      }
    }
    return value.toString();
  }

  /// 类似 JSONObject.opt(key)?.toString()，但 null 统一当缺失。
  static String _jsonTextValue(Object? value) {
    if (value == null) return '';
    final s = _jsonText(value);
    return s == 'null' ? '' : s;
  }

  static int _optInt(Map<String, dynamic> o, String key, [int fallback = 0]) {
    final value = o[key];
    if (value is num) return value.toInt();
    if (value is String) {
      // 只认十进制，避免 Dart int.tryParse 额外接受 0x 前缀。
      return _decimalPattern.hasMatch(value)
          ? int.tryParse(value) ?? fallback
          : fallback;
    }
    return fallback;
  }

  static int _optLong(Map<String, dynamic> o, String key, [int fallback = 0]) {
    return _optInt(o, key, fallback);
  }

  static bool _optBoolean(
    Map<String, dynamic> o,
    String key, [
    bool fallback = false,
  ]) {
    final value = o[key];
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    return fallback;
  }

  static String _ifBlank(String value, String fallback) {
    return value.trim().isEmpty ? fallback : value;
  }

  /// 空串 / 字面 "null" 返回 null，其余保留原样。
  static String? _strOrNull(Map<String, dynamic> o, String key) {
    final value = _optString(o, key);
    return value.trim().isEmpty || value == 'null' ? null : value;
  }

  static String _takeFirst(String value, int n) {
    return value.length <= n ? value : value.substring(0, n);
  }

  static int? _toLongOrNull(String raw) {
    if (!_decimalPattern.hasMatch(raw)) return null;
    final value = int.tryParse(raw);
    if (value == null) return null;
    // 超出 64 位就当作解析失败，和 Kotlin toLongOrNull 一致。
    if (value > 9223372036854775807 || value < -9223372036854775808) {
      return null;
    }
    return value;
  }

  static final RegExp _decimalPattern = RegExp(r'^[+-]?[0-9]+$');

  static List<String> _idList(Map<String, dynamic> o, String key) {
    final arr = _asList(o[key]);
    if (arr == null) return const [];
    final out = <String>[];
    for (var i = 0; i < arr.length; i++) {
      final s = _jsonTextValue(arr[i]);
      if (!s.isBlank) out.add(s);
    }
    return out;
  }

  /// last_active / created_at 可能是秒、毫秒或 ISO 串；统一成毫秒。
  static int? _epochMillis(int value) {
    if (value <= 0) return null;
    return value < 100000000000 ? value * 1000 : value;
  }

  static int _parseColor(String raw) {
    final s = raw.trim();
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      if (hex.length == 6) {
        final value = _parseHex(hex);
        return value == null ? defaultColor : 0xFF000000 | value;
      }
      if (hex.length == 8) {
        return _parseHex(hex) ?? defaultColor;
      }
      return defaultColor;
    }
    return _toLongOrNull(s) ?? defaultColor;
  }

  static int? _parseHex(String hex) {
    try {
      return int.parse(hex, radix: 16);
    } catch (_) {
      return null;
    }
  }
}

/// 字符串辅助：对齐 Kotlin 的 realText / isBlank / ifBlank / take。
extension _ApiParseString on String {
  String realText() => this == 'null' ? '' : this;

  bool get isBlank => trim().isEmpty;

  bool get isNotBlank => !isBlank;

  String? get ifBlankNull => isBlank ? null : this;
}

/// GET /api/agents/tree 的一个节点；children 递归。
class AgentTreeNode {
  const AgentTreeNode({
    required this.agentId,
    required this.name,
    this.description = '',
    this.role = 'worker',
    this.parentAgentId,
    this.domain,
    this.archivedAt,
    this.state = '',
    this.enabled = true,
    this.iconName,
    this.iconUrl,
    this.color = 0xFF7C6CFF,
    this.templateName,
    this.children = const [],
  });

  final String agentId;
  final String name;
  final String description;
  final String role;
  final String? parentAgentId;
  final String? domain;
  final int? archivedAt;
  final String state;
  final bool enabled;
  final String? iconName;
  final String? iconUrl;
  final int color;
  final String? templateName;
  final List<AgentTreeNode> children;
}

class AgentTree {
  const AgentTree({this.roots = const [], this.orphans = const []});

  final List<AgentTreeNode> roots;
  final List<AgentTreeNode> orphans;
}

/// GET /api/workers/templates 的一项。
class WorkerTemplateItem {
  const WorkerTemplateItem({
    required this.id,
    required this.labelZh,
    required this.labelEn,
    required this.domain,
    required this.descriptionZh,
    required this.descriptionEn,
    this.rolePrompt = '',
    this.defaultTools = const [],
    this.memorySchema = '',
    this.cronTemplates = const [],
    this.permissions = '',
  });

  final String id;
  final String labelZh;
  final String labelEn;
  final String domain;
  final String descriptionZh;
  final String descriptionEn;
  final String rolePrompt;
  final List<String> defaultTools;
  final String memorySchema;
  final List<String> cronTemplates;
  final String permissions;

  /// 按当前语言挑名字：中文优先，没有就退回英文。
  String get displayName {
    if (!labelZh.isBlank) return labelZh;
    if (!labelEn.isBlank) return labelEn;
    return id;
  }

  String get displayDescription {
    return descriptionZh.isBlank ? descriptionEn : descriptionZh;
  }
}

class RemoteTool {
  const RemoteTool({required this.name, this.detail});

  final String name;
  final String? detail;
}

class RemoteMessage {
  const RemoteMessage({
    required this.fromUser,
    required this.text,
    this.thinking,
    this.tools = const [],
  });

  final bool fromUser;
  final String text;
  final String? thinking;
  final List<RemoteTool> tools;
}

class RelationItem {
  const RelationItem(this.person, this.relation);

  final String person;
  final String relation;
}

class TicketItem {
  const TicketItem({
    required this.id,
    required this.title,
    required this.stage,
    required this.goal,
    this.latestReport,
    this.updatedAt = 0,
    this.threadId,
    this.assigneeId,
    this.openAttention = false,
    this.attentionReason,
    this.deliveryFailed = false,
    this.reviewStatus,
    this.endedReason,
    this.endedAt,
  });

  final String id;
  final String title;
  final String stage;
  final String goal;
  final String? latestReport;
  final int updatedAt;
  final String? threadId;
  final String? assigneeId;
  final bool openAttention;
  final String? attentionReason;
  final bool deliveryFailed;
  final String? reviewStatus;
  final String? endedReason;
  final int? endedAt;
}

class TicketEventItem {
  const TicketEventItem({
    required this.id,
    required this.kind,
    required this.summary,
    required this.actor,
    required this.at,
  });

  final int id;
  final String kind;
  final String summary;
  final String actor;
  final int at;
}

class TicketAssignmentItem {
  const TicketAssignmentItem({
    required this.id,
    required this.executorAgentId,
    required this.status,
    this.report,
    required this.sessionKey,
  });

  final String id;
  final String executorAgentId;
  final String status;
  final String? report;
  final String sessionKey;
}

class TerminalMemoryItem {
  const TerminalMemoryItem({
    required this.id,
    required this.title,
    required this.body,
    this.meta,
    this.kind = '',
  });

  final String id;
  final String title;
  final String body;
  final String? meta;
  final String kind;
}

class PortraitSegment {
  const PortraitSegment({
    required this.text,
    this.entityId,
    this.entityType = '',
  });

  final String text;
  final String? entityId;
  final String entityType;
}

class HumanPortrait {
  const HumanPortrait({
    required this.text,
    this.source = 'memory_bootstrap',
    this.exists = false,
    this.segments = const [],
  });

  final String text;
  final String source;
  final bool exists;
  final List<PortraitSegment> segments;

  HumanPortrait copyWith({
    String? text,
    String? source,
    bool? exists,
    List<PortraitSegment>? segments,
  }) => HumanPortrait(
    text: text ?? this.text,
    source: source ?? this.source,
    exists: exists ?? this.exists,
    segments: segments ?? this.segments,
  );
}

class MemoryPromotionItem {
  const MemoryPromotionItem({
    required this.id,
    required this.text,
    required this.kind,
    required this.importance,
    this.workerAgentId,
    this.ticketId,
  });

  final String id;
  final String text;
  final String kind;
  final String importance;
  final String? workerAgentId;
  final String? ticketId;
}

class EntityProfile {
  const EntityProfile({
    required this.id,
    required this.name,
    required this.type,
    this.aliases = const [],
    this.atomCount = 0,
    this.headline = '',
    this.summary = '',
  });

  final String id;
  final String name;
  final String type;
  final List<String> aliases;
  final int atomCount;
  final String headline;
  final String summary;
}

class EntityFact {
  const EntityFact({required this.text, this.kind = '', this.importance = ''});

  final String text;
  final String kind;
  final String importance;
}
