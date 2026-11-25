import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api/octop_api.dart';
import '../core/model/api_parse.dart';
import '../core/model/models.dart';
import '../core/sync/sync_repository.dart';
import 'session_controller.dart';

class WorkspaceState {
  const WorkspaceState({
    this.experts = const [],
    this.activeAgentId = '',
    this.threads = const [],
    this.schedules = const [],
    this.library = const [],
    this.refreshing = false,
  });

  final List<Expert> experts;
  final String activeAgentId;
  final List<OctopTask> threads;
  final List<ScheduleItem> schedules;
  final List<LibraryItem> library;
  final bool refreshing;

  Expert? get activeAgent {
    for (final e in experts) {
      if (e.id == activeAgentId) return e;
    }
    return null;
  }

  WorkspaceState copyWith({
    List<Expert>? experts,
    String? activeAgentId,
    List<OctopTask>? threads,
    List<ScheduleItem>? schedules,
    List<LibraryItem>? library,
    bool? refreshing,
  }) =>
      WorkspaceState(
        experts: experts ?? this.experts,
        activeAgentId: activeAgentId ?? this.activeAgentId,
        threads: threads ?? this.threads,
        schedules: schedules ?? this.schedules,
        library: library ?? this.library,
        refreshing: refreshing ?? this.refreshing,
      );
}

final workspaceProvider =
    NotifierProvider<WorkspaceController, WorkspaceState>(
  WorkspaceController.new,
);

class WorkspaceController extends Notifier<WorkspaceState> {
  final SyncRepository _repo = SyncRepository();
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));
  bool _loading = false;

  @override
  WorkspaceState build() {
    Future.microtask(load);
    return const WorkspaceState();
  }

  Future<void> load() async {
    if (_loading) return;
    if (ref.read(sessionProvider).status != SessionStatus.loggedIn) return;
    _loading = true;
    state = state.copyWith(refreshing: true);
    try {
      var agents = ApiParse.agents(await _repo.agentsJson());
      if (agents.isEmpty) {
        // 新账号：/home 第一次调用会创建可见的根 agent
        final res = await _api.homeAgent();
        if (res.ok) {
          agents = ApiParse.agents(await _repo.agentsJson());
        }
      }

      var active = state.activeAgentId;
      if (agents.isNotEmpty) {
        final current = _firstWhere(agents, (e) => e.id == active);
        if (current?.isRootAgent != true) {
          final root = _firstWhere(agents, (e) => e.isRootAgent);
          var homeId = '';
          if (root == null) {
            final res = await _api.homeAgent();
            if (res.ok) {
              try {
                final value = jsonDecode(res.body);
                if (value is Map) homeId = '${value['agent_id'] ?? ''}';
              } catch (_) {
                // 解析失败就退回第一个 agent
              }
            }
          }
          active = root?.id ??
              _firstWhere(agents, (e) => e.id == homeId)?.id ??
              agents.first.id;
        }
      }

      final threads = ApiParse.threads(
        await _repo.threadsJson(active),
        active,
      );
      final library = ApiParse.library(await _repo.knowledgeJson());

      final ids = agents.isNotEmpty
          ? agents.map((e) => e.id).toList(growable: false)
          : <String>[active];
      final merged = <ScheduleItem>[];
      for (final id in ids) {
        merged.addAll(
          ApiParse.schedules(await _repo.cronJson(id), fallbackAgentId: id),
        );
      }
      final seen = <String>{};
      final schedules = merged
          .where((s) => seen.add(s.id))
          .toList(growable: false)
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

      state = state.copyWith(
        experts: agents,
        activeAgentId: active,
        threads: threads,
        schedules: schedules,
        library: library,
        refreshing: false,
      );
    } finally {
      _loading = false;
      state = state.copyWith(refreshing: false);
    }
  }

  Future<void> selectAgent(String id) async {
    final target = _firstWhere(state.experts, (e) => e.id == id);
    if (target == null || !target.isRootAgent) return;
    if (id == state.activeAgentId) return;
    state = state.copyWith(activeAgentId: id);
    await load();
  }

  Future<void> refresh() => load();

  T? _firstWhere<T>(List<T> list, bool Function(T) test) {
    for (final item in list) {
      if (test(item)) return item;
    }
    return null;
  }
}
