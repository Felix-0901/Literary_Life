import '../../core/api/api_exception.dart';
import '../../core/loadable.dart';
import '../../data/record_repositories.dart';
import '../../models/records.dart';

class CycleController extends SafeNotifier {
  CycleController(this._repository);

  final CycleRepository _repository;
  List<WritingCycle> _cycles = const [];
  bool _loaded = false;
  String? _error;

  List<WritingCycle> get cycles => _cycles;
  bool get hasLoaded => _loaded;
  String? get error => _error;

  WritingCycle? get active => _cycles.where((cycle) => cycle.isActive).firstOrNull;
  List<WritingCycle> get completed => _cycles.where((cycle) => !cycle.isActive).toList();

  Future<void> load() async {
    try {
      _cycles = await _repository.list();
      _loaded = true;
      _error = null;
    } on ApiException catch (error) {
      _error = error.message;
    }
    notifyListeners();
  }

  Future<void> start(int days) async {
    await _repository.start(days);
    await load();
  }

  Future<void> end(WritingCycle cycle) async {
    await _repository.end(cycle.id);
    await load();
  }
}
