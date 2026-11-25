enum TaskStatus {
  queued('排队'),
  planning('规划中'),
  running('执行中'),
  waitingApproval('等你确认'),
  done('已完成'),
  failed('失败'),
  paused('已暂停');

  const TaskStatus(this.label);
  final String label;
}

enum StepStatus {
  pending('待执行'),
  running('进行中'),
  done('完成'),
  failed('失败'),
  skipped('跳过');

  const StepStatus(this.label);
  final String label;
}

enum RiskLevel {
  low('低'),
  medium('中'),
  high('高');

  const RiskLevel(this.label);
  final String label;
}

enum LibraryKind {
  memory('记忆'),
  note('笔记'),
  knowledge('知识'),
  person('人物');

  const LibraryKind(this.label);
  final String label;
}

enum ScheduleKind {
  cron('周期'),
  once('一次'),
  trigger('触发');

  const ScheduleKind(this.label);
  final String label;
}

enum ChannelState {
  notGranted('未授权'),
  ready('已就绪'),
  degraded('受限'),
  error('异常');

  const ChannelState(this.label);
  final String label;
}

class TaskStep {
  const TaskStep({
    required this.title,
    this.status = StepStatus.pending,
    this.detail,
  });

  final String title;
  final StepStatus status;
  final String? detail;
}

class Approval {
  const Approval({
    required this.id,
    required this.action,
    required this.reason,
    this.risk = RiskLevel.medium,
    this.allowed = const ['approve', 'reject'],
    this.actionCount = 1,
  });

  final String id;
  final String action;
  final String reason;
  final RiskLevel risk;
  final List<String> allowed;
  final int actionCount;
}

class Receipt {
  const Receipt({
    required this.tool,
    required this.summary,
    required this.atMillis,
  });

  final String tool;
  final String summary;
  final int atMillis;
}

class OctopTask {
  const OctopTask({
    required this.id,
    required this.title,
    required this.summary,
    required this.status,
    this.progress = 0,
    required this.expertId,
    this.steps = const [],
    this.approval,
    this.receipts = const [],
    this.updatedAtMillis = 0,
  });

  final String id;
  final String title;
  final String summary;
  final TaskStatus status;
  final double progress;
  final String expertId;
  final List<TaskStep> steps;
  final Approval? approval;
  final List<Receipt> receipts;
  final int updatedAtMillis;

  OctopTask copyWith({
    String? id,
    String? title,
    String? summary,
    TaskStatus? status,
    double? progress,
    String? expertId,
    List<TaskStep>? steps,
    Approval? approval,
    List<Receipt>? receipts,
    int? updatedAtMillis,
  }) =>
      OctopTask(
        id: id ?? this.id,
        title: title ?? this.title,
        summary: summary ?? this.summary,
        status: status ?? this.status,
        progress: progress ?? this.progress,
        expertId: expertId ?? this.expertId,
        steps: steps ?? this.steps,
        approval: approval ?? this.approval,
        receipts: receipts ?? this.receipts,
        updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
      );
}

class Expert {
  const Expert({
    required this.id,
    required this.name,
    required this.role,
    required this.description,
    this.enabledTools = const [],
    this.online = true,
    this.color = 0xFF7C6CFF,
    this.iconName,
    this.iconUrl,
    this.createdByAgentId = '',
    this.isRoot = false,
    this.hierarchyRole = 'worker',
    this.parentAgentId,
    this.domain,
    this.archivedAt,
  });

  final String id;
  final String name;
  final String role;
  final String description;
  final List<String> enabledTools;
  final bool online;
  final int color;
  final String? iconName;
  final String? iconUrl;
  final String createdByAgentId;
  final bool isRoot;
  final String hierarchyRole;
  final String? parentAgentId;
  final String? domain;
  final int? archivedAt;

  bool get isRootAgent => isRoot || hierarchyRole == 'root';
  bool get isArchived => archivedAt != null;
}

/// 领域 code → 中文标签；未知领域原样返回，空值不显示。
String? domainLabel(String? domain) {
  final raw = (domain ?? '').trim();
  if (raw.isEmpty) return null;
  return switch (raw.toLowerCase()) {
    'health' => '健康',
    'finance' => '财务',
    'research' => '研究',
    'project' => '项目',
    'general' => '通用',
    _ => raw,
  };
}

class LibraryItem {
  const LibraryItem({
    required this.id,
    required this.title,
    required this.snippet,
    required this.kind,
    this.tags = const [],
    this.updatedAtMillis = 0,
  });

  final String id;
  final String title;
  final String snippet;
  final LibraryKind kind;
  final List<String> tags;
  final int updatedAtMillis;
}

class ScheduleItem {
  const ScheduleItem({
    required this.id,
    required this.name,
    required this.cron,
    required this.kind,
    this.enabled = true,
    this.nextRunLabel = '',
    this.taskPrompt = '',
    this.agentId = '',
    this.createdAt = 0,
  });

  final String id;
  final String name;
  final String cron;
  final ScheduleKind kind;
  final bool enabled;
  final String nextRunLabel;
  final String taskPrompt;
  final String agentId;
  final int createdAt;

  ScheduleItem copyWith({bool? enabled}) => ScheduleItem(
        id: id,
        name: name,
        cron: cron,
        kind: kind,
        enabled: enabled ?? this.enabled,
        nextRunLabel: nextRunLabel,
        taskPrompt: taskPrompt,
        agentId: agentId,
        createdAt: createdAt,
      );
}

class MemoryStat {
  const MemoryStat({
    this.rawEvents = 0,
    this.atoms = 0,
    this.entities = 0,
    this.episodes = 0,
    this.pending = 0,
    this.atomsDelta7d = 0,
  });

  final int rawEvents;
  final int atoms;
  final int entities;
  final int episodes;
  final int pending;
  final int atomsDelta7d;

  int get total => atoms + entities + episodes;
}

class ExpertDetail {
  const ExpertDetail({
    required this.id,
    required this.name,
    required this.description,
    this.persona = '',
    this.model = '',
    this.state = '',
    this.visibility = '',
    this.welcome = '',
    this.iconUrl = '',
    this.knowledgeBaseIds = const [],
    this.skillPackageIds = const [],
    this.mcpServers = const [],
    this.memory = const MemoryStat(),
    this.channels = const [],
    this.cronJobs = const [],
    this.tools = const [],
    this.memoryDoc = '',
    this.userDoc = '',
  });

  final String id;
  final String name;
  final String description;
  final String persona;
  final String model;
  final String state;
  final String visibility;
  final String welcome;
  final String iconUrl;
  final List<String> knowledgeBaseIds;
  final List<String> skillPackageIds;
  final List<String> mcpServers;
  final MemoryStat memory;
  final List<String> channels;
  final List<String> cronJobs;
  final List<String> tools;
  final String memoryDoc;
  final String userDoc;
}

class ChannelStatus {
  const ChannelStatus({
    required this.name,
    required this.state,
    required this.detail,
    required this.granted,
  });

  final String name;
  final ChannelState state;
  final String detail;
  final bool granted;
}

class AgendaItem {
  const AgendaItem({
    required this.id,
    required this.title,
    this.note = '',
    this.dueAt = 0,
    this.remindAt = 0,
    this.done = false,
    this.assignedBy = '',
    this.createdAt = 0,
  });

  final String id;
  final String title;
  final String note;
  final int dueAt;
  final int remindAt;
  final bool done;
  final String assignedBy;
  final int createdAt;

  AgendaItem copyWith({bool? done}) => AgendaItem(
        id: id,
        title: title,
        note: note,
        dueAt: dueAt,
        remindAt: remindAt,
        done: done ?? this.done,
        assignedBy: assignedBy,
        createdAt: createdAt,
      );
}
