import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/stage_data.dart';

/// Journey stages currently rendered by the app.
/// Starts with the bundled design data, then gets replaced by live backend content.
class StagesNotifier extends StateNotifier<List<StageModel>> {
  StagesNotifier() : super(allStagesData);

  void replace(List<StageModel> stages) {
    if (stages.isNotEmpty) state = stages;
  }

  void resetToLocal() => state = allStagesData;
}

final stagesProvider =
    StateNotifierProvider<StagesNotifier, List<StageModel>>((ref) {
  return StagesNotifier();
});
