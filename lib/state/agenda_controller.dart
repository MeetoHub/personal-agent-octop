import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api/octop_api.dart';
import '../core/model/api_parse.dart';
import '../core/model/models.dart';
import '../core/sync/sync_repository.dart';
import '../core/system/native_notify.dart';
import 'session_controller.dart';
import 'workspace_controller.dart';

class AgendaState {
  const AgendaState({
    this.items = const [],
    this.loading = true,
    this.error,
    this.showDone = false,
  });

  final List<AgendaItem> items;
  final bool loading;
  final String? error;
  final bool showDone;

  AgendaState copyWith({
    List<AgendaItem>? items,
    bool? loading,
    String? error,
    bool clearError = false,
    bool? showDone,
  }) =>
      AgendaState(
        items: items ?? this.items,
        loading: loading ?? this.loading,
        error: clearError ? null : (error ?? this.error),
        showDone: showDone ?? this.showDone,
      );
}

final agendaProvider = NotifierProvider<AgendaController, AgendaState>(
  AgendaController.new,
);

class AgendaController extends Notifier<AgendaState> {
  final SyncRepository _repo = SyncRepository();
  late final OctopApi _api = OctopApi(ref.read(octopClientProvider));

  @override
  AgendaState build() {
    Future.microtask(load);
    return const AgendaState();
  }

  Future<void> load() async {
    if (ref.read(sessionProvider).status != SessionStatus.loggedIn) return;
    state = state.copyWith(loading: true, clearError: true);
    final raw = await _repo.agendaJson();
    if (raw == null) {
      state = state.copyWith(loading: false, error: '日程没取到：接口没有返回 200。');
      return;
    }
    final items = ApiParse.agenda(raw);
    state = state.copyWith(
      loading: false,
      items: items,
      clearError: true,
    );
    await NativeAgenda.sync(items);
  }

  Future<void> toggle(AgendaItem item) async {
    final next = !item.done;
    state = state.copyWith(
      items: state.items
          .map((e) => e.id == item.id ? e.copyWith(done: next) : e)
          .toList(growable: false),
    );
    // 完成/取消完成后要重排本地闹钟，否则已完成的事还会响
    await NativeAgenda.sync(state.items);
    final ok = await _repo.setAgendaDone(item.id, next);
    if (!ok) {
      // 失败回滚，别让界面显示成功
      state = state.copyWith(
        items: state.items
            .map((e) => e.id == item.id ? e.copyWith(done: item.done) : e)
            .toList(growable: false),
      );
      await NativeAgenda.sync(state.items);
    }
  }

  Future<bool> add(String title) async {
    final clean = title.trim();
    if (clean.isEmpty) return false;
    final ok = await _repo.addAgenda(clean);
    if (ok) await load();
    return ok;
  }

  void setShowDone(bool value) => state = state.copyWith(showDone: value);

  Future<void> setScheduleEnabled(ScheduleItem item, bool enabled) async {
    final agentId = item.agentId.isEmpty
        ? ref.read(workspaceProvider).activeAgentId
        : item.agentId;
    final res = await _api.patchCron(agentId, item.id, {'enabled': enabled});
    if (res.ok) {
      await ref.read(workspaceProvider.notifier).refresh();
    }
  }

  Future<void> runScheduleNow(ScheduleItem item) async {
    final agentId = item.agentId.isEmpty
        ? ref.read(workspaceProvider).activeAgentId
        : item.agentId;
    await _api.runNow(agentId, item.id);
  }

  Future<void> deleteSchedule(ScheduleItem item) async {
    final agentId = item.agentId.isEmpty
        ? ref.read(workspaceProvider).activeAgentId
        : item.agentId;
    final res = await _api.deleteCron(agentId, item.id);
    if (res.ok) {
      await ref.read(workspaceProvider.notifier).refresh();
    }
  }
}
