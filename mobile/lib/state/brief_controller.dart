import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/markdown/octop_markdown.dart';

final briefProvider = NotifierProvider<BriefController, BriefRef?>(
  BriefController.new,
);

class BriefController extends Notifier<BriefRef?> {
  @override
  BriefRef? build() => null;

  void open(BriefRef ref) => state = ref;

  void close() => state = null;
}
