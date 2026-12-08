/// Tracks the latest record request so an older response can never replace it.
class MemberRecordRequest {
  int _generation = 0;

  int begin() => ++_generation;

  bool isCurrent(int generation) => generation == _generation;
}
